import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pinput/pinput.dart';
import 'package:smart_auth/smart_auth.dart';
import 'package:delegate_app/config/theme/app_motion.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/features/auth/data/datasources/smart_auth_sms_retriever.dart';
import 'package:delegate_app/features/auth/domain/delegate_otp_config.dart';
import 'package:delegate_app/features/auth/domain/phone_otp.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:delegate_app/features/auth/presentation/otp_messages.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/injection_container.dart';

/// Phone confirmation step shown after a delegate (or HR) custom-token
/// sign-in. Follows the app language; the code row is always LTR (TAS-746).
class DelegatePhoneOtpView extends StatefulWidget {
  final String phoneE164;
  final DelegatePhoneOtpClient? client;

  /// Android SMS Retriever used by [Pinput]. Tests pass a fake. Production
  /// uses [SmartAuthSmsRetriever], which Pinput disposes with the field.
  final SmsRetriever? smsRetriever;

  const DelegatePhoneOtpView({
    super.key,
    required this.phoneE164,
    this.client,
    this.smsRetriever,
  });

  @override
  State<DelegatePhoneOtpView> createState() => _DelegatePhoneOtpViewState();
}

class _DelegatePhoneOtpViewState extends State<DelegatePhoneOtpView>
    with SingleTickerProviderStateMixin {
  final _codeController = TextEditingController();
  late final AnimationController _enter;
  late final Animation<double> _fade;

  static const int _codeLength = 6;

  DelegatePhoneOtpClient? _client;
  late final SmsRetriever _smsRetriever;
  String? _verificationId;
  int? _resendToken;

  /// Errors as functions of the current locale, so a language switch while
  /// the message is visible re-renders it (TAS-746).
  ///
  /// TAS-897: a send error stays until a later send succeeds (typing does
  /// not clear it), so the screen never looks normal while no code was
  /// sent. A confirm error clears as soon as the user edits the code.
  String Function(AppLocalizations l10n)? _sendError;
  String Function(AppLocalizations l10n)? _confirmError;
  String? _pendingAutoCode;
  bool _sending = true;
  bool _confirming = false;
  bool _finished = false;
  int _secondsLeft = 0;
  int _inputGeneration = 0;
  // TAS-920: callbacks of an older send (e.g. its auto-retrieval timeout)
  // must not end the send that is running now.
  int _sendGeneration = 0;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _enter = AnimationController(
      vsync: this,
      duration: AppMotionDurations.medium2,
    );
    _fade = CurvedAnimation(
      parent: _enter,
      curve: AppMotionCurves.standardDecelerate,
    );
    _enter.forward();
    _client = widget.client ?? sl<DelegatePhoneOtpClient>();
    _smsRetriever =
        widget.smsRetriever ?? SmartAuthSmsRetriever(SmartAuth.instance);
    WidgetsBinding.instance.addPostFrameCallback((_) => _send());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _codeController.dispose();
    _enter.dispose();
    super.dispose();
  }

  void _armCooldownTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _secondsLeft = (_secondsLeft - 1).clamp(0, 9999);
        if (_secondsLeft == 0) {
          _ticker?.cancel();
        }
      });
    });
  }

  /// TAS-897: after a failed send, "resend" opens after a short cooldown.
  void _onSendFailed(String Function(AppLocalizations l10n) message) {
    setState(() {
      _sending = false;
      _sendError = message;
      _secondsLeft = DelegateOtpConfig.sendFailureCooldown.inSeconds;
    });
    _armCooldownTicker();
  }

  Future<void> _send({bool resend = false}) async {
    final client = _client;
    if (client == null || _finished) return;
    // A failure before this attempt's codeSent is a send failure; after it,
    // the auto-link of that code failed (TAS-897).
    var codeSent = false;
    final generation = ++_sendGeneration;
    bool stale() => generation != _sendGeneration;
    setState(() {
      _sending = true;
      // The old send error stays next to the spinner until codeSent.
      _confirmError = null;
      if (resend) {
        _pendingAutoCode = null;
        _codeController.clear();
        // A new Pinput starts a new SMS Retriever listen for the next SMS.
        _inputGeneration++;
      }
    });
    try {
      await client.sendCode(
        e164Phone: widget.phoneE164,
        forceResendingToken: resend ? _resendToken : null,
        onCodeSent: (sent) {
          if (!mounted || _finished || stale()) return;
          codeSent = true;
          setState(() {
            _verificationId = sent.verificationId;
            _resendToken = sent.resendToken ?? _resendToken;
            _sending = false;
            _sendError = null;
            _secondsLeft = DelegateOtpConfig.resendCooldown.inSeconds;
          });
          _armCooldownTicker();
          final pending = _pendingAutoCode;
          if (pending != null && pending.length == _codeLength) {
            _pendingAutoCode = null;
            _codeController.text = pending;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && !_finished) _confirm();
            });
          }
        },
        onAutoVerified: _complete,
        onAutoRetrievalTimeout: () {
          // Automatic retrieval stopped. Keep the field for typing, paste,
          // or the iOS QuickType one-time-code suggestion.
          if (!mounted || _finished || stale()) return;
          setState(() => _sending = false);
        },
        onFailed: (error) {
          if (!mounted || _finished || stale()) return;
          final failure = error.failure;
          if (!codeSent) {
            // No code reached the phone (also an instant verification whose
            // link failed before codeSent): resend is the only way on.
            _onSendFailed(
              (l10n) => localizedPhoneOtpFailure(l10n, failure, sending: true),
            );
          } else {
            // The code was sent; its auto-link failed. The sent code is
            // still valid, so the cooldown is left as it is.
            setState(() {
              _sending = false;
              _confirmError = (l10n) => localizedPhoneOtpFailure(l10n, failure);
            });
          }
          if (failure == PhoneOtpLinkFailure.expired) {
            _ticker?.cancel();
            setState(() => _secondsLeft = 0);
          }
        },
      );
    } catch (_) {
      if (!mounted || _finished || stale()) return;
      _onSendFailed((l10n) => l10n.phoneOtpSendFailed);
    }
  }

  void _onPinCompleted(String pin) {
    if (pin.length != _codeLength || _finished) return;
    if (_verificationId == null) {
      // While a send is running, keep the code for codeSent (SMS Retriever
      // may fill it first). After a failed send there is nothing to confirm
      // yet: the send error stays visible instead (TAS-897).
      if (_sending) _pendingAutoCode = pin;
      return;
    }
    _confirm();
  }

  Future<void> _confirm() async {
    final client = _client;
    final verificationId = _verificationId;
    final code = _codeController.text.trim();
    if (client == null || verificationId == null || _finished || _confirming) {
      return;
    }
    if (code.length != _codeLength) {
      setState(() => _confirmError = (l10n) => l10n.phoneOtpEnterCode);
      return;
    }
    // TAS-920: while a resend waits for its codeSent, the old verificationId
    // is still set. A code typed, pasted or filled now is most likely from
    // the new SMS (the field was cleared for the resend), so it is kept and
    // confirmed on the new id after codeSent instead of on the old one. If
    // the resend fails, the code stays in the field for «تأكيد» on the old id.
    if (_sending) {
      _pendingAutoCode = code;
      return;
    }
    setState(() {
      _confirming = true;
      _confirmError = null;
    });
    try {
      await client.confirmCode(verificationId: verificationId, smsCode: code);
      _complete();
    } on PhoneOtpLinkException catch (error) {
      if (!mounted || _finished) return;
      setState(() {
        _confirming = false;
        final failure = error.failure;
        _confirmError = (l10n) => localizedPhoneOtpFailure(l10n, failure);
        if (error.failure == PhoneOtpLinkFailure.expired) {
          _secondsLeft = 0;
        }
      });
      if (error.failure == PhoneOtpLinkFailure.expired) {
        _ticker?.cancel();
      }
    } catch (_) {
      if (!mounted || _finished) return;
      setState(() {
        _confirming = false;
        _confirmError = (l10n) => l10n.phoneOtpGeneric;
      });
    }
  }

  void _complete() {
    if (!mounted || _finished) return;
    _finished = true;
    context.read<AuthBloc>().add(const PhoneOtpVerified());
  }

  PinTheme _pinTheme(
    ColorScheme colorScheme,
    TextTheme textTheme, {
    Color? borderColor,
  }) {
    return PinTheme(
      width: 44,
      height: 48,
      textStyle: textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w600,
        color: colorScheme.onSurface,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor ?? colorScheme.outlineVariant),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final l10n = AppLocalizations.of(context)!;
    // The confirm error wins while it is set: after a failed resend the
    // earlier code can still be confirmed, and its result must show. It
    // clears on typing, and the send error shows again.
    final error = (_confirmError ?? _sendError)?.call(l10n);
    // TAS-897: no `_verificationId` condition, so a failed first send can be
    // retried. `_secondsLeft` only goes up on codeSent (60 s) or a failed
    // send (10 s), so a normal send still waits the full cooldown.
    final canResend = !_sending && !_confirming && _secondsLeft == 0;

    // TAS-746: no forced direction; the screen follows the app language.
    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: FadeTransition(
          opacity: _fade,
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(TashilSpacing.xl),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: colorScheme.outlineVariant),
                  ),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      TashilSpacing.lg,
                      TashilSpacing.xl,
                      TashilSpacing.lg,
                      TashilSpacing.lg,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.sms_rounded,
                          color: colorScheme.primary,
                          size: 36,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          l10n.phoneOtpTitle,
                          textAlign: TextAlign.center,
                          style: textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          l10n.phoneOtpSentTo,
                          textAlign: TextAlign.center,
                          style: textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            widget.phoneE164,
                            textAlign: TextAlign.center,
                            textDirection: TextDirection.ltr,
                            style: textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        if (_sending)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 12),
                            child: Center(child: CircularProgressIndicator()),
                          ),
                        // iOS maps AutofillHints.oneTimeCode to
                        // textContentType = oneTimeCode, so the code appears
                        // on the QuickType bar. One tap fills every box and
                        // onCompleted submits it. Android uses smsRetriever,
                        // which is Pinput's replacement for
                        // androidSmsAutofillMethod: smsRetrieverApi.
                        // Pinput disposes that listener with the field.
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: AutofillGroup(
                            child: Pinput(
                              key: ValueKey(_inputGeneration),
                              length: _codeLength,
                              controller: _codeController,
                              smsRetriever: _smsRetriever,
                              autofillHints: const [AutofillHints.oneTimeCode],
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.done,
                              autofocus: true,
                              enabled: !_confirming,
                              closeKeyboardWhenCompleted: true,
                              pinAnimationType: PinAnimationType.none,
                              isCursorAnimationEnabled: false,
                              animationDuration: AppMotionDurations.short4,
                              animationCurve:
                                  AppMotionCurves.standardDecelerate,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              defaultPinTheme: _pinTheme(
                                colorScheme,
                                textTheme,
                              ),
                              focusedPinTheme: _pinTheme(
                                colorScheme,
                                textTheme,
                                borderColor: colorScheme.primary,
                              ),
                              submittedPinTheme: _pinTheme(
                                colorScheme,
                                textTheme,
                              ),
                              errorPinTheme: _pinTheme(
                                colorScheme,
                                textTheme,
                                borderColor: colorScheme.error,
                              ),
                              forceErrorState: error != null,
                              separatorBuilder: (_) => const SizedBox(width: 8),
                              onChanged: (value) {
                                // TAS-920: an edited code is no longer the
                                // one held for codeSent.
                                if (value.length < _codeLength) {
                                  _pendingAutoCode = null;
                                }
                                // Only a confirm error clears on edit; a
                                // send error stays (TAS-897).
                                if (_confirmError != null &&
                                    value.length < _codeLength) {
                                  setState(() => _confirmError = null);
                                }
                              },
                              onCompleted: _onPinCompleted,
                              onSubmitted: (_) => _confirm(),
                            ),
                          ),
                        ),
                        if (error != null) ...[
                          const SizedBox(height: 12),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.error_outline_rounded,
                                size: 18,
                                color: colorScheme.error,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  error,
                                  key: const ValueKey('phone_otp_error'),
                                  style: textTheme.bodySmall?.copyWith(
                                    color: colorScheme.error,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 16),
                        Align(
                          alignment: Alignment.center,
                          child: TextButton.icon(
                            onPressed: canResend
                                ? () => _send(resend: true)
                                : null,
                            icon: const Icon(Icons.refresh_rounded),
                            label: Text(
                              _secondsLeft > 0
                                  ? l10n.phoneOtpResendIn(_secondsLeft)
                                  : l10n.phoneOtpResend,
                              style: textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: colorScheme.outlineVariant,
                            ),
                          ),
                          child: SizedBox(
                            height: 48,
                            child: Row(
                              children: [
                                Expanded(
                                  child: TextButton(
                                    onPressed: _confirming
                                        ? null
                                        : () => context.read<AuthBloc>().add(
                                            const PhoneOtpCancelled(),
                                          ),
                                    // Colour on the button, not the Text, so
                                    // the disabled state shows (TAS-897).
                                    style: TextButton.styleFrom(
                                      foregroundColor:
                                          colorScheme.onSurfaceVariant,
                                      textStyle: textTheme.labelLarge?.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    child: Text(l10n.cancel),
                                  ),
                                ),
                                VerticalDivider(
                                  width: 1,
                                  color: colorScheme.outlineVariant,
                                ),
                                Expanded(
                                  child: TextButton(
                                    onPressed:
                                        (_sending ||
                                            _confirming ||
                                            _verificationId == null)
                                        ? null
                                        : _confirm,
                                    style: TextButton.styleFrom(
                                      foregroundColor: colorScheme.primary,
                                      textStyle: textTheme.labelLarge?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    child: _confirming
                                        ? SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: colorScheme.primary,
                                            ),
                                          )
                                        : Text(l10n.otpConfirm),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
