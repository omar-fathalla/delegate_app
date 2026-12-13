import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:pinput/pinput.dart';
import 'package:delegate_app/config/theme/app_motion.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/auth/presentation/otp_messages.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// TOTP two-step verification step (TAS-207): a 6-digit code from the
/// user's authenticator app. Texts follow the app language (TAS-746);
/// the code row is always LTR.

const int totpCodeLength = 6;

/// True when [code] is exactly six digits.
bool isValidTotpCode(String code) => RegExp(r'^\d{6}$').hasMatch(code.trim());

/// The code field with a connected Cancel / Confirm button group.
///
/// [onSubmit] checks the code. It throws an [AuthFailure]; its code is
/// shown under the field in the app language ([localizedTotpError]), so the
/// user can retry. When it completes, [onVerified] runs.
class TotpCodeForm extends StatefulWidget {
  const TotpCodeForm({
    super.key,
    required this.onSubmit,
    required this.onVerified,
    required this.onCancel,
    this.confirmLabel,
    this.autofocus = true,
  });

  final Future<void> Function(String code) onSubmit;
  final VoidCallback onVerified;
  final VoidCallback onCancel;

  /// Null shows the localized «Confirm».
  final String? confirmLabel;
  final bool autofocus;

  @override
  State<TotpCodeForm> createState() => _TotpCodeFormState();
}

class _TotpCodeFormState extends State<TotpCodeForm> {
  final _controller = TextEditingController();

  /// Built per locale, so a language switch re-renders the message.
  String Function(AppLocalizations l10n)? _error;
  bool _busy = false;
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_busy || _done) return;
    final code = _controller.text.trim();
    if (!isValidTotpCode(code)) {
      setState(() => _error = (l10n) => l10n.totpCodeLengthError);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit(code);
      if (!mounted) return;
      _done = true;
      setState(() => _busy = false);
      widget.onVerified();
    } on Failure catch (failure) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = (l10n) => localizedTotpError(l10n, failure);
        _controller.clear();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = (l10n) => l10n.totpGenericError;
        _controller.clear();
      });
    }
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
    final error = _error?.call(l10n);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Directionality(
          textDirection: TextDirection.ltr,
          child: AutofillGroup(
            child: Pinput(
              key: const ValueKey('totp_code_input'),
              length: totpCodeLength,
              controller: _controller,
              autofillHints: const [AutofillHints.oneTimeCode],
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              autofocus: widget.autofocus,
              enabled: !_busy,
              closeKeyboardWhenCompleted: true,
              pinAnimationType: PinAnimationType.none,
              isCursorAnimationEnabled: false,
              animationDuration: AppMotionDurations.short4,
              animationCurve: AppMotionCurves.standardDecelerate,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              defaultPinTheme: _pinTheme(colorScheme, textTheme),
              focusedPinTheme: _pinTheme(
                colorScheme,
                textTheme,
                borderColor: colorScheme.primary,
              ),
              submittedPinTheme: _pinTheme(colorScheme, textTheme),
              errorPinTheme: _pinTheme(
                colorScheme,
                textTheme,
                borderColor: colorScheme.error,
              ),
              forceErrorState: error != null,
              separatorBuilder: (_) => const SizedBox(width: 8),
              onChanged: (value) {
                if (_error != null && value.isNotEmpty) {
                  setState(() => _error = null);
                }
              },
              onCompleted: (_) => _confirm(),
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
                  key: const ValueKey('totp_code_error'),
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.error,
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        DecoratedBox(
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
                    key: const ValueKey('totp_cancel'),
                    onPressed: _busy ? null : widget.onCancel,
                    child: Text(
                      l10n.cancel,
                      style: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                VerticalDivider(width: 1, color: colorScheme.outlineVariant),
                Expanded(
                  child: TextButton(
                    key: const ValueKey('totp_confirm'),
                    onPressed: _busy ? null : _confirm,
                    child: _busy
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: colorScheme.primary,
                            ),
                          )
                        : Text(
                            widget.confirmLabel ?? l10n.otpConfirm,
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
        ),
      ],
    );
  }
}

/// Heading used by the login step and the re-auth sheet.
class TotpCodeHeader extends StatelessWidget {
  const TotpCodeHeader({super.key, this.subtitle});

  /// Null shows the localized code hint.
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.verified_user_rounded, color: colorScheme.primary, size: 36),
        const SizedBox(height: 12),
        Text(
          l10n.twoStepTitle,
          textAlign: TextAlign.center,
          style: textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          subtitle ?? l10n.totpCodeHint,
          textAlign: TextAlign.center,
          style: textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }
}

/// Full-screen login step after a right staff password on an account with
/// two-step verification (TAS-207). Same frame as the delegate phone step.
class TotpLoginView extends StatelessWidget {
  const TotpLoginView({
    super.key,
    required this.onSubmit,
    required this.onVerified,
    required this.onCancel,
  });

  final Future<void> Function(String code) onSubmit;
  final VoidCallback onVerified;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    // TAS-746: follows the app language.
    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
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
                      const TotpCodeHeader(),
                      TotpCodeForm(
                        onSubmit: onSubmit,
                        onVerified: onVerified,
                        onCancel: onCancel,
                      ),
                    ],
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

/// Opens [child] as a Material 3 bottom sheet on mobile and a centered
/// dialog on wide web windows (AGENTS.md sheet rules).
Future<T?> showTotpAdaptiveSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  final wide = WebRuntimePolicy.isWeb && MediaQuery.sizeOf(context).width > 768;
  if (wide) {
    return showDialog<T>(
      context: context,
      builder: (dialogContext) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(TashilSpacing.xl),
            child: builder(dialogContext),
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) {
      final colorScheme = Theme.of(sheetContext).colorScheme;
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsetsDirectional.fromSTEB(
            TashilSpacing.xl,
            TashilSpacing.md,
            TashilSpacing.xl,
            TashilSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              builder(sheetContext),
            ],
          ),
        ),
      );
    },
  );
}

/// Asks for a TOTP code in a sheet and checks it with [onSubmit]. True once
/// the code is accepted, false when the user cancels.
Future<bool> showTotpCodeSheet(
  BuildContext context, {
  required Future<void> Function(String code) onSubmit,
  String? subtitle,
}) async {
  final verified = await showTotpAdaptiveSheet<bool>(
    context,
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TotpCodeHeader(subtitle: subtitle),
        TotpCodeForm(
          onSubmit: onSubmit,
          onVerified: () => Navigator.of(sheetContext).pop(true),
          onCancel: () => Navigator.of(sheetContext).pop(false),
        ),
      ],
    ),
  );
  return verified ?? false;
}
