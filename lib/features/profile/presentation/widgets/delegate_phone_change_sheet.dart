// TAS-112: the delegate changes its own phone number. Step 1: new number +
// national ID (server checks both). Step 2: the code sent to the new number.
// The server then updates every copy of the delegate.
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/security/delegate_identity.dart';
import 'package:delegate_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:delegate_app/features/auth/domain/current_session.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/profile/data/phone_change/phone_change_applied.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/core/widgets/phone_country_picker.dart';
import 'package:delegate_app/features/auth/domain/phone_country.dart';
import 'package:delegate_app/features/profile/data/phone_change/delegate_phone_change_api.dart';
import 'package:delegate_app/features/profile/data/phone_change/phone_change_otp_client.dart';
import 'package:delegate_app/features/profile/data/phone_change/phone_change_probe_auth.dart';
import 'package:delegate_app/features/profile/data/phone_change/phone_change_resume.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Abstracts the OTP step so widget tests do not need Firebase Auth.
abstract class PhoneChangeOtp {
  Future<PhoneChangeSendResult> sendCode({
    required String e164Phone,
    bool resend,
    required void Function() onAutoVerified,
    required void Function(String code) onFailed,
  });
  Future<void> confirmCode(String smsCode);

  /// TAS-929: the sheet is gone; later callbacks must do nothing.
  void cancel();

  /// TAS-928: the number of the last send is already on Auth, so only the
  /// server confirm is left.
  bool get isApplied;
}

/// TAS-1005: an OTP that proves the number on the server's probe user.
abstract class PhoneChangeProbe {
  bool get usesProbe;
  String? get probeIdToken;
}

class FirebasePhoneChangeOtp implements PhoneChangeOtp, PhoneChangeProbe {
  FirebasePhoneChangeOtp([PhoneChangeOtpClient? client])
    : _client =
          client ??
          PhoneChangeOtpClient(
            FirebaseAuth.instance,
            probeAuth: phoneChangeProbeAuth,
          );
  final PhoneChangeOtpClient _client;

  @override
  bool get usesProbe => _client.usesProbe;

  @override
  String? get probeIdToken => _client.probeIdToken;

  @override
  Future<PhoneChangeSendResult> sendCode({
    required String e164Phone,
    bool resend = false,
    required void Function() onAutoVerified,
    required void Function(String code) onFailed,
  }) => _client.sendCode(
    e164Phone: e164Phone,
    resend: resend,
    onAutoVerified: onAutoVerified,
    onFailed: onFailed,
  );

  @override
  Future<void> confirmCode(String smsCode) => _client.confirmCode(smsCode);

  @override
  void cancel() => _client.cancel();

  @override
  bool get isApplied => _client.isApplied;
}

Future<String?> showDelegatePhoneChangeSheet(
  BuildContext context, {
  DelegatePhoneChangeApi? api,
  PhoneChangeOtp? otp,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => DelegatePhoneChangeSheet(api: api, otp: otp),
  );
}

class DelegatePhoneChangeSheet extends StatefulWidget {
  const DelegatePhoneChangeSheet({
    super.key,
    this.api,
    this.otp,
    this.refreshToken,
    this.renewSession,
    this.localData,
  });

  final DelegatePhoneChangeApi? api;
  final PhoneChangeOtp? otp;

  /// Refreshes the ID token so the new phones claim is used. Tests stub it.
  final Future<void> Function()? refreshToken;

  /// TAS-1024: signs in with the custom token the server returns after the
  /// change, so the session's phones claim is the new number (a refresh keeps
  /// the claims of the custom token the session started with). Tests stub it.
  final Future<void> Function(String sessionToken)? renewSession;

  /// Saved delegate copies (TAS-1024). Tests stub it.
  final AuthLocalDataSource Function()? localData;

  @override
  State<DelegatePhoneChangeSheet> createState() =>
      _DelegatePhoneChangeSheetState();
}

enum _Step { form, code }

/// TAS-928: below the server's 15 min TTL (PHONE_CHANGE_TTL_MS), so a reused
/// request is still pending when the code is confirmed.
const _requestReuseWindow = Duration(minutes: 10);

class _DelegatePhoneChangeSheetState extends State<DelegatePhoneChangeSheet> {
  late final DelegatePhoneChangeApi _api =
      widget.api ?? DelegatePhoneChangeApi();
  late final PhoneChangeOtp _otp = widget.otp ?? FirebasePhoneChangeOtp();
  PhoneChangeProbe? get _probeOtp {
    final otp = _otp;
    return otp is PhoneChangeProbe ? otp as PhoneChangeProbe : null;
  }

  final _phone = TextEditingController();
  final _nationalId = TextEditingController();
  final _code = TextEditingController();

  _Step _step = _Step.form;
  PhoneCountry _country = PhoneCountry.egypt;
  String _e164 = '';
  // TAS-928: the number + ID the server accepted for [_e164]. A send that
  // failed on the Firebase side retries with the same values without a new
  // server request (each one counts toward the daily limit).
  String? _requestedFor;
  DateTime? _requestedAt;
  bool _busy = false;
  String? _error;
  // TAS-929: one server confirm at a time (instant verification and a typed
  // code can both finish).
  Future<void>? _finishing;

  @override
  void dispose() {
    _otp.cancel();
    _phone.dispose();
    _nationalId.dispose();
    _code.dispose();
    super.dispose();
  }

  String _failureText(AppLocalizations l10n, PhoneChangeFailure f) {
    switch (f) {
      case PhoneChangeFailure.badPhone:
        return l10n.phoneChangeErrBadPhone;
      case PhoneChangeFailure.nationalIdMismatch:
        return l10n.phoneChangeErrNationalId;
      case PhoneChangeFailure.samePhone:
        return l10n.phoneChangeErrSamePhone;
      case PhoneChangeFailure.phoneTaken:
        return l10n.phoneChangeErrTaken;
      case PhoneChangeFailure.tooMany:
        return l10n.phoneChangeErrTooMany;
      case PhoneChangeFailure.expired:
        return l10n.phoneChangeErrExpired;
      case PhoneChangeFailure.notVerified:
        return l10n.phoneChangeErrWrongCode;
      case PhoneChangeFailure.noProfile:
        return l10n.phoneChangeErrNoProfile;
      case PhoneChangeFailure.other:
        return l10n.phoneChangeErrGeneric;
    }
  }

  String _authErrorText(AppLocalizations l10n, String code) {
    switch (code) {
      case 'invalid-verification-code':
      case 'invalid-verification-id':
      case 'session-expired':
        return l10n.phoneChangeErrWrongCode;
      case 'credential-already-in-use':
      case 'account-exists-with-different-credential':
        return l10n.phoneChangeErrTaken;
      case 'too-many-requests':
        return l10n.phoneChangeErrTooMany;
      case 'invalid-phone-number':
        return l10n.phoneChangeErrBadPhone;
      default:
        return l10n.phoneChangeErrGeneric;
    }
  }

  Future<void> _send({bool resend = false}) async {
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!resend) {
        final newPhone = composePhone(_country, _phone.text);
        final key = '$newPhone|${_nationalId.text}';
        final requestedAt = _requestedAt;
        final fresh =
            requestedAt != null &&
            DateTime.now().difference(requestedAt) < _requestReuseWindow;
        if (_e164.isEmpty || _requestedFor != key || !fresh) {
          _requestedFor = null;
          _e164 = await _api.request(
            newPhone: newPhone,
            nationalId: _nationalId.text,
            probe: _probeOtp?.usesProbe ?? false,
          );
          _requestedFor = key;
          _requestedAt = DateTime.now();
        }
      }
      final result = await _otp.sendCode(
        e164Phone: _e164,
        resend: resend,
        onAutoVerified: _finish,
        onFailed: (code) {
          if (mounted) setState(() => _error = _authErrorText(l10n, code));
        },
      );
      // TAS-928: a failed first send stays on the form, so the number can be
      // fixed. A sent code (or an instant verification, whose confirm can be
      // retried with «تأكيد») moves to the code step.
      if (mounted && result != PhoneChangeSendResult.failed) {
        setState(() {
          _step = _Step.code;
          // TAS-1025: a new SMS (a new number after `expired`, or a resend)
          // never takes the code typed for the last one.
          _code.clear();
        });
      }
    } on PhoneChangeException catch (e) {
      if (mounted) setState(() => _error = _failureText(l10n, e.failure));
    } catch (_) {
      if (mounted) setState(() => _error = l10n.phoneChangeErrGeneric);
    } finally {
      // TAS-929: an instant verification may still be confirming.
      if (mounted) setState(() => _busy = _finishing != null);
    }
  }

  Future<void> _confirmCode() async {
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _otp.confirmCode(_code.text);
      await _finish();
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _error = _authErrorText(l10n, e.code));
    } catch (_) {
      if (mounted) setState(() => _error = l10n.phoneChangeErrGeneric);
    } finally {
      if (mounted) setState(() => _busy = _finishing != null);
    }
  }

  /// TAS-929: single flight. Instant verification and «تأكيد» share one
  /// server confirm; after a failure the next call tries again. If the
  /// sheet is already closed, the phone is on Auth anyway, so the confirm
  /// still runs (no UI) to keep Auth and the profile on the same number.
  Future<void> _finish() {
    if (!mounted) return _finishing ??= _confirmWithoutUi();
    return _finishing ??= _doFinish();
  }

  // Read in initState so it also works after dispose.
  late final Future<void> Function() _refreshToken;
  late final Future<void> Function(String sessionToken) _renewSession;
  late final AuthLocalDataSource Function() _local;

  @override
  void initState() {
    super.initState();
    _refreshToken =
        widget.refreshToken ??
        () async => FirebaseAuth.instance.currentUser?.getIdToken(true);
    _local = widget.localData ?? () => di.sl<AuthLocalDataSource>();
    _renewSession =
        widget.renewSession ??
        (token) async {
          final auth = FirebaseAuth.instance;
          await auth.signInWithCustomToken(token);
          await DelegateIdentity.refresh(auth);
        };
  }

  /// TAS-1036: the server revoked the old sessions and signing in with the
  /// new one failed, so this session ends within the hour.
  bool _mustSignInAgain = false;

  Future<String> _confirmAndRenew() async {
    final done = await _api.confirmChange(
      probeIdToken: _probeOtp?.probeIdToken,
      renewSession: true,
    );
    final token = done.sessionToken;
    var renewed = false;
    if (token != null) {
      try {
        await _renewSession(token);
        renewed = true;
      } catch (e) {
        // The change is applied. Without a revoke the old session keeps
        // working until the next sign-in (the server finds the profile by
        // stored claims); after one it ends at its first refresh.
        debugPrint('phone change session renew failed: $e');
      }
    }
    _mustSignInAgain = done.revoked && !renewed;
    // TAS-1036 (Grok): after a revoke a refresh only signs the user out.
    if (!renewed && !_mustSignInAgain) {
      try {
        await _refreshToken();
      } catch (_) {}
    }
    return done.phoneNumber;
  }

  Future<void> _confirmWithoutUi() async {
    try {
      // TAS-967: the number may already be on Auth; one retry on a network
      // error. A later profile open retries again (resumePendingPhoneChange).
      final phone = await retryPhoneChangeConfirm(_confirmAndRenew);
      // TAS-1024: the sheet already returned null, so the profile did not
      // apply the number; the session and saved copies take it here. The
      // AuthBloc follows on the next profile update or sign-in.
      final current = CurrentSession.delegate;
      if (current is DelegateModel) {
        await applyChangedPhone(_local(), current, phone);
      }
    } catch (e) {
      debugPrint('phone change confirm after the sheet closed failed: $e');
    }
  }

  Future<void> _doFinish() async {
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final phone = await _confirmAndRenew();
      if (!mounted) return;
      if (_mustSignInAgain) {
        // TAS-1036: say it now rather than sign the delegate out by surprise.
        final messenger = ScaffoldMessenger.maybeOf(context);
        if (messenger != null)
          showTashilSnackBarOn(messenger, l10n.phoneChangeSignInAgain);
      }
      Navigator.of(context).pop(phone);
    } on PhoneChangeException catch (e) {
      _finishing = null;
      if (mounted) {
        setState(() {
          _error = _failureText(l10n, e.failure);
          // TAS-928: the server request is gone; start again from the form.
          if (e.failure == PhoneChangeFailure.expired) {
            _requestedFor = null;
            _requestedAt = null;
            _e164 = '';
            _step = _Step.form;
          }
        });
      }
    } catch (_) {
      _finishing = null;
      if (mounted) setState(() => _error = l10n.phoneChangeErrGeneric);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    // TAS-928: once the number is on Auth only «تأكيد» (the server confirm)
    // is left. A new SMS would never be used, so «إعادة الإرسال» gives way to
    // «إلغاء» (the delegate is never stuck on the code step).
    final resendOff = _step == _Step.code && _otp.isApplied;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // TAS-355 (C-28): the drag handle comes from the theme.
            Text(
              l10n.phoneChangeTitle,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _step == _Step.form
                  ? l10n.phoneChangeIntro
                  : l10n.phoneChangeCodeSent(_e164),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            if (_step == _Step.form) ...[
              TextField(
                key: const Key('phone_change_new_phone'),
                controller: _phone,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.left,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(11),
                ],
                decoration: InputDecoration(
                  labelText: l10n.phoneChangeNewPhone,
                  prefixIcon: const Icon(Icons.phone_iphone_rounded),
                  // TAS-112: country picked, not typed (left side in RTL).
                  suffixIcon: PhoneCountryPicker(
                    value: _country,
                    enabled: !_busy,
                    onChanged: (c) => setState(() => _country = c),
                  ),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('phone_change_national_id'),
                controller: _nationalId,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.left,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: l10n.phoneChangeNationalId,
                  prefixIcon: const Icon(Icons.badge_outlined),
                  border: const OutlineInputBorder(),
                ),
              ),
            ] else
              TextField(
                key: const Key('phone_change_code'),
                controller: _code,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.left,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                decoration: InputDecoration(
                  labelText: l10n.phoneChangeCodeLabel,
                  prefixIcon: const Icon(Icons.sms_rounded),
                  border: const OutlineInputBorder(),
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                key: const Key('phone_change_error'),
                style: theme.textTheme.bodyMedium?.copyWith(color: cs.error),
              ),
            ],
            const SizedBox(height: 20),
            _ActionPair(
              secondaryLabel: _step == _Step.form || resendOff
                  // TAS-355: «إلغاء» like the rest of the app, not «الإلغاء».
                  ? l10n.cancel
                  : l10n.phoneChangeResend,
              onSecondary: _busy
                  ? null
                  : (_step == _Step.form || resendOff
                        ? () => Navigator.of(context).pop()
                        : () => _send(resend: true)),
              primaryLabel: _step == _Step.form
                  ? l10n.phoneChangeSendCode
                  : l10n.phoneChangeConfirm,
              primaryKey: const Key('phone_change_primary'),
              busy: _busy,
              onPrimary: _busy
                  ? null
                  : (_step == _Step.form ? _send : _confirmCode),
            ),
          ],
        ),
      ),
    );
  }
}

/// Connected two-button group (AGENTS.md: height 48, radius 24, divider).
class _ActionPair extends StatelessWidget {
  const _ActionPair({
    required this.secondaryLabel,
    required this.onSecondary,
    required this.primaryLabel,
    required this.onPrimary,
    required this.busy,
    this.primaryKey,
  });

  final String secondaryLabel;
  final VoidCallback? onSecondary;
  final String primaryLabel;
  final VoidCallback? onPrimary;
  final bool busy;
  final Key? primaryKey;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      height: 48,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: cs.outline),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onSecondary,
              child: Center(child: Text(secondaryLabel)),
            ),
          ),
          VerticalDivider(width: 1, thickness: 1, color: cs.outline),
          Expanded(
            child: Material(
              color: onPrimary == null
                  ? cs.surfaceContainerHighest
                  : cs.primary,
              child: InkWell(
                key: primaryKey,
                onTap: onPrimary,
                child: Center(
                  child: busy
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: cs.onPrimary,
                          ),
                        )
                      : Text(
                          primaryLabel,
                          style: TextStyle(
                            color: onPrimary == null
                                ? cs.onSurfaceVariant
                                : cs.onPrimary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
