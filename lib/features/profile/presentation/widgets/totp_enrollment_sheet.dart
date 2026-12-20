import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/auth/data/datasources/totp_mfa.dart';
import 'package:delegate_app/features/auth/presentation/otp_messages.dart';
import 'package:delegate_app/features/auth/presentation/widgets/totp_code_form.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/core/design/widgets/copy_icon_button.dart';

/// TOTP two-step verification enrollment from the profile (TAS-207).
/// Texts follow the app language (TAS-746).

/// Only super admins enroll from the app (user decision on TAS-207: not
/// technical support, not organization admins).
bool canEnrollTwoStep(UserRole? role, String? rawRole) {
  if (role == UserRole.superAdmin) return true;
  final norm = (rawRole ?? '').trim().toLowerCase().replaceAll('-', '_');
  return norm == 'super_admin' || norm == 'superadmin';
}

/// Profile security entry next to «تغيير كلمة المرور». Renders nothing for
/// roles that cannot enroll.
class TwoStepVerificationButton extends StatelessWidget {
  const TwoStepVerificationButton({
    super.key,
    required this.role,
    this.rawRole,
    this.clientFactory,
  });

  final UserRole? role;
  final String? rawRole;

  /// Test seam. Production uses Firebase Auth.
  final TotpEnrollmentClient Function()? clientFactory;

  @override
  Widget build(BuildContext context) {
    if (!canEnrollTwoStep(role, rawRole)) return const SizedBox.shrink();
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton.tonalIcon(
          key: const ValueKey('two_step_verification_button'),
          onPressed: () => showTotpEnrollmentSheet(
            context,
            client:
                clientFactory?.call() ??
                FirebaseTotpEnrollmentClient(FirebaseAuth.instance),
          ),
          icon: const Icon(Icons.verified_user_rounded),
          label: Text(
            AppLocalizations.of(context)!.twoStepTitle,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: colorScheme.onSecondaryContainer,
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showTotpEnrollmentSheet(
  BuildContext context, {
  required TotpEnrollmentClient client,
}) {
  return showTotpAdaptiveSheet<void>(
    context,
    builder: (sheetContext) => TotpEnrollmentPanel(
      client: client,
      onClose: () => Navigator.of(sheetContext).pop(),
    ),
  );
}

enum _Step { loading, enrolled, emailUnverified, setup, failed, done }

/// Body of the enrollment sheet: already-enrolled state, or QR + secret +
/// code confirmation.
class TotpEnrollmentPanel extends StatefulWidget {
  const TotpEnrollmentPanel({
    super.key,
    required this.client,
    required this.onClose,
  });

  final TotpEnrollmentClient client;
  final VoidCallback onClose;

  @override
  State<TotpEnrollmentPanel> createState() => _TotpEnrollmentPanelState();
}

class _TotpEnrollmentPanelState extends State<TotpEnrollmentPanel> {
  _Step _step = _Step.loading;
  TotpEnrollmentStart? _start;
  Failure? _failure;

  // TAS-1054: state of the «send verification link» action.
  bool _sending = false;
  bool _linkSent = false;
  Failure? _sendFailure;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _step = _Step.loading;
      _failure = null;
    });
    try {
      if (await widget.client.isEnrolled()) {
        if (mounted) setState(() => _step = _Step.enrolled);
        return;
      }
      // TAS-1054: Firebase refuses TOTP while the email is unverified, so
      // check first instead of failing with the generic error.
      if (!await widget.client.isEmailVerified()) {
        if (mounted) setState(() => _step = _Step.emailUnverified);
        return;
      }
      final start = await widget.client.start();
      if (!mounted) return;
      setState(() {
        _start = start;
        _step = _Step.setup;
      });
    } on Failure catch (failure) {
      if (!mounted) return;
      if (failure is AuthFailure && failure.code == totpUnverifiedEmailCode) {
        setState(() => _step = _Step.emailUnverified);
        return;
      }
      setState(() {
        _step = _Step.failed;
        _failure = failure;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _step = _Step.failed;
        _failure = null;
      });
    }
  }

  Future<void> _sendVerification() async {
    setState(() {
      _sending = true;
      _sendFailure = null;
    });
    try {
      await widget.client.sendEmailVerification();
      if (!mounted) return;
      setState(() => _linkSent = true);
    } on Failure catch (failure) {
      if (mounted) setState(() => _sendFailure = failure);
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _sendFailure = const AuthFailure('', 'verification_email_failed'),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final l10n = AppLocalizations.of(context)!;
    final textStyle = textTheme.bodyMedium?.copyWith(
      color: colorScheme.onSurfaceVariant,
    );
    final children = <Widget>[
      Icon(Icons.verified_user_rounded, color: colorScheme.primary, size: 36),
      const SizedBox(height: 12),
      Text(
        l10n.twoStepTitle,
        textAlign: TextAlign.center,
        style: textTheme.titleLarge?.copyWith(color: colorScheme.onSurface),
      ),
      const SizedBox(height: 16),
    ];

    switch (_step) {
      case _Step.loading:
        children.add(
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
        );
      case _Step.enrolled:
      case _Step.done:
        children.addAll([
          Icon(
            Icons.check_circle_rounded,
            color: colorScheme.primary,
            size: 32,
          ),
          const SizedBox(height: 8),
          Text(
            _step == _Step.done
                ? l10n.totpEnrollDone
                : l10n.totpEnrollAlreadyOn,
            key: const ValueKey('totp_enrolled_message'),
            textAlign: TextAlign.center,
            style: textStyle,
          ),
          const SizedBox(height: 20),
          _closeButton(colorScheme, l10n),
        ]);
      case _Step.emailUnverified:
        final sendFailure = _sendFailure;
        children.addAll([
          Text(
            l10n.totpEmailUnverified,
            key: const ValueKey('totp_email_unverified'),
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(color: colorScheme.onSurface),
          ),
          const SizedBox(height: 16),
          FilledButton.tonalIcon(
            key: const ValueKey('totp_send_verification'),
            onPressed: _sending ? null : _sendVerification,
            icon: const Icon(Icons.mark_email_read_rounded),
            label: Text(l10n.totpSendVerificationEmail),
          ),
          if (_linkSent && sendFailure == null) ...[
            const SizedBox(height: 12),
            Text(
              l10n.totpVerificationEmailSent,
              key: const ValueKey('totp_verification_sent'),
              textAlign: TextAlign.center,
              style: textStyle,
            ),
          ],
          if (sendFailure != null) ...[
            const SizedBox(height: 12),
            Text(
              localizedTotpError(l10n, sendFailure),
              key: const ValueKey('totp_verification_error'),
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(color: colorScheme.error),
            ),
          ],
          const SizedBox(height: 20),
          _connectedButtons(
            colorScheme,
            leftLabel: l10n.totpEnrollClose,
            onLeft: widget.onClose,
            rightLabel: l10n.totpEmailVerifiedRetry,
            onRight: _load,
          ),
        ]);
      case _Step.failed:
        children.addAll([
          Text(
            localizedTotpError(l10n, _failure),
            key: const ValueKey('totp_enroll_error'),
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(color: colorScheme.error),
          ),
          const SizedBox(height: 20),
          _connectedButtons(
            colorScheme,
            leftLabel: l10n.totpEnrollClose,
            onLeft: widget.onClose,
            rightLabel: l10n.retry,
            onRight: _load,
          ),
        ]);
      case _Step.setup:
        final start = _start!;
        children.addAll([
          Text(l10n.totpEnrollScanStep, style: textStyle),
          const SizedBox(height: 16),
          Center(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: TashilColors.qrBackground,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colorScheme.outlineVariant),
              ),
              child: QrImageView(
                key: const ValueKey('totp_qr'),
                data: start.qrCodeUrl,
                size: 184,
                backgroundColor: TashilColors.qrBackground,
              ),
            ),
          ),
          const SizedBox(height: 12),
          DecoratedBox(
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colorScheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 4, 4),
              child: Row(
                children: [
                  Expanded(
                    // TAS-829: plain Text, not SelectableText: the system
                    // «Copy» would skip the sensitive clipboard below.
                    child: Text(
                      start.secretKey,
                      key: const ValueKey('totp_secret'),
                      textDirection: TextDirection.ltr,
                      style: textTheme.bodyMedium?.copyWith(
                        fontFamily: 'monospace',
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ),
                  TashilCopyIconButton(
                    key: const ValueKey('totp_copy_secret'),
                    text: start.secretKey,
                    tooltip: l10n.totpCopySecret,
                    // Fixed text: never announce the TOTP secret (TAS-637).
                    announcement: l10n.totpSecretCopied,
                    sensitive: true,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(l10n.totpEnrollCodeStep(l10n.totpCodeHint), style: textStyle),
          const SizedBox(height: 12),
          TotpCodeForm(
            autofocus: false,
            confirmLabel: l10n.totpEnable,
            onSubmit: widget.client.finish,
            onVerified: () => setState(() => _step = _Step.done),
            onCancel: widget.onClose,
          ),
        ]);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  Widget _closeButton(ColorScheme colorScheme, AppLocalizations l10n) {
    return Center(
      child: OutlinedButton(
        key: const ValueKey('totp_enroll_close'),
        onPressed: widget.onClose,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(120, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
        child: Text(l10n.totpEnrollClose),
      ),
    );
  }

  Widget _connectedButtons(
    ColorScheme colorScheme, {
    required String leftLabel,
    required VoidCallback onLeft,
    required String rightLabel,
    required VoidCallback onRight,
  }) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            Expanded(
              child: TextButton(
                onPressed: onLeft,
                child: Text(
                  leftLabel,
                  style: TextStyle(color: colorScheme.onSurfaceVariant),
                ),
              ),
            ),
            VerticalDivider(width: 1, color: colorScheme.outlineVariant),
            Expanded(
              child: TextButton(
                key: const ValueKey('totp_enroll_retry'),
                onPressed: onRight,
                child: Text(
                  rightLabel,
                  style: TextStyle(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
