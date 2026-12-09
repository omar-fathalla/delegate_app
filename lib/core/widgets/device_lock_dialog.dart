import 'package:delegate_app/core/messages/problem_report.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/design/widgets/loading_indicator.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/services/device_binding_service.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// نافذة أمان مخصصة عند محاولة الدخول من جهاز غير مطابق لجهاز المندوب المعتمد
class DeviceLockDialog extends StatefulWidget {
  final String? boundDeviceModel;
  final String? currentDeviceModel;
  final String? delegateName;
  final Delegate? delegate;
  final bool requestAlreadyFiled;

  /// TAS-457: who to call and since when, from delegateLoginV2.
  final DeviceMismatchFailure? mismatch;

  /// Opens the dialer (replaced in tests).
  final Future<void> Function(Uri uri)? launch;

  /// Clock for "waiting for X hours" (replaced in tests).
  final DateTime Function()? now;

  /// TAS-736: sends the same login again once the supervisor approved the
  /// request. The dialog closes first; a request still pending opens it
  /// again from the server's answer. Null hides the button.
  final VoidCallback? onRetry;

  /// TAS-736 review: opened while signed out (the saved session was cleared
  /// on the splash). The client cannot file or read a request then, so the
  /// dialog only sends the delegate to the login form, whose server login
  /// files the request.
  final bool signedOut;

  const DeviceLockDialog({
    super.key,
    this.boundDeviceModel,
    this.currentDeviceModel,
    this.delegateName,
    this.delegate,
    this.requestAlreadyFiled = false,
    this.mismatch,
    this.launch,
    this.now,
    this.onRetry,
    this.signedOut = false,
  });

  static Future<void> show(
    BuildContext context, {
    String? boundDeviceModel,
    String? currentDeviceModel,
    String? delegateName,
    Delegate? delegate,
    bool requestAlreadyFiled = false,
    DeviceMismatchFailure? mismatch,
    VoidCallback? onRetry,
    bool signedOut = false,
  }) {
    // TAS-349 (C-27): kit dialog transition.
    return showTashilDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => DeviceLockDialog(
        boundDeviceModel: boundDeviceModel,
        currentDeviceModel: currentDeviceModel,
        delegateName: delegateName,
        delegate: delegate,
        requestAlreadyFiled: requestAlreadyFiled,
        mismatch: mismatch,
        onRetry: onRetry,
        signedOut: signedOut,
      ),
    );
  }

  @override
  State<DeviceLockDialog> createState() => _DeviceLockDialogState();
}

class _DeviceLockDialogState extends State<DeviceLockDialog> {
  bool _isChecking = true;
  bool _isPending = false;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _checkExistingRequest();
  }

  Future<void> _checkExistingRequest() async {
    if (widget.signedOut) {
      if (mounted) setState(() => _isChecking = false);
      return;
    }
    if (widget.requestAlreadyFiled) {
      if (mounted) {
        setState(() {
          _isPending = true;
          _isChecking = false;
        });
      }
      return;
    }
    if (widget.delegate != null && widget.delegate!.uid.isNotEmpty) {
      final pending = await DeviceBindingService.hasPendingUnbindRequest(
        widget.delegate!.uid,
      );
      if (mounted) {
        setState(() {
          _isPending = pending;
          _isChecking = false;
        });
      }
    } else {
      if (mounted) {
        setState(() => _isChecking = false);
      }
    }
  }

  AppLocalizations get _l10n => AppLocalizations.of(context)!;

  void _closeWithSubmittedMessage() {
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    final message = _l10n.deviceLockRequestSent;
    Navigator.of(context).pop();
    // TAS-349 (C-30): text only, styled by the theme like showTashilSnackBar
    // (the dialog context is gone after pop, so the messenger is used).
    scaffoldMessenger.removeCurrentSnackBar();
    showTashilSnackBarOn(scaffoldMessenger, message);
  }

  /// TAS-736: close, then log in again with the same details.
  void _retryLogin() {
    final retry = widget.onRetry;
    Navigator.of(context).pop();
    retry?.call();
  }

  Future<void> _handleSendUnbindRequest() async {
    // TAS-736 review 4: a pending request is never filed twice.
    if (_isPending) {
      _closeWithSubmittedMessage();
      return;
    }
    // Idempotent with delegateLoginV2, which already upserts a pending
    // unbind request on a device mismatch. If a request is already filed
    // (or the dialog was opened from AuthError(device_mismatch) without a
    // Delegate), just close and confirm — do not create a second doc.
    if (widget.delegate == null) {
      if (widget.requestAlreadyFiled || _isPending) {
        _closeWithSubmittedMessage();
        return;
      }
      showTashilSnackBar(context, _l10n.deviceLockCannotIdentifyDelegate);
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final created = await DeviceBindingService.submitUnbindRequest(
        delegate: widget.delegate!,
        currentDeviceModel: widget.currentDeviceModel,
      );
      // TAS-736 review: false is also «the lookup failed», so «sent» is
      // said only for a new request or one that is really pending.
      final sent = created ||
          await DeviceBindingService.hasPendingUnbindRequest(
            widget.delegate!.uid,
          );
      if (!mounted) return;
      if (sent) {
        _closeWithSubmittedMessage();
      } else {
        setState(() => _isSubmitting = false);
        showTashilSnackBar(context, _l10n.deviceLockNotSent);
      }
    } catch (e, st) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      // TAS-467 review: a problem number for support, never the exception.
      showTashilSnackBar(
        context,
        _l10n.deviceLockSendError(reportProblemCode(e, st, 'deviceUnbind')),
      );
    }
  }

  /// TAS-457: the supervisor's phone, or technical support when the server
  /// sent none.
  Future<void> _callSupervisor() async {
    final phone = widget.mismatch?.supervisorPhone ?? '';
    final number = phone.isNotEmpty
        ? phone
        : DeviceBindingService.technicalSupportPhone;
    final uri = Uri.parse('tel:${number.replaceAll(RegExp(r'[^\d+]'), '')}');
    final open =
        widget.launch ??
        (Uri u) async {
          try {
            await launchUrl(u);
          } catch (_) {}
        };
    await open(uri);
  }

  /// Who to call and how long the request has waited (TAS-457).
  Widget? _contactBlock(TextTheme tt, ColorScheme colorScheme) {
    final m = widget.mismatch;
    if (m == null) return null;
    final lines = <String>[];
    if (m.supervisorName.isNotEmpty) {
      lines.add(_l10n.deviceLockSupervisorName(Bidi.auto(m.supervisorName)));
    }
    if (m.supervisorPhone.isNotEmpty) {
      lines.add(_l10n.deviceLockSupervisorPhone(Bidi.ltr(m.supervisorPhone)));
    }
    final at = m.requestCreatedAtMs;
    if (at != null) {
      final hours = (widget.now?.call() ?? DateTime.now())
          .difference(DateTime.fromMillisecondsSinceEpoch(at))
          .inHours;
      if (hours >= 1) lines.add(_l10n.deviceLockWaitingHours(hours));
    }
    final hasPhone = m.supervisorPhone.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final line in lines)
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: TashilSpacing.xs),
            child: Text(
              line,
              textAlign: TextAlign.center,
              style: tt.bodyMedium?.copyWith(color: colorScheme.onSurface),
            ),
          ),
        const SizedBox(height: TashilSpacing.sm),
        OutlinedButton.icon(
          key: const Key('device_lock_call'),
          onPressed: _callSupervisor,
          icon: const Icon(Icons.call_rounded),
          label: Text(
            hasPhone
                ? _l10n.deviceLockCallSupervisor
                : _l10n.deviceLockCallSupport,
          ),
        ),
      ],
    );
  }

  /// The unbind-request button: the main action alone, a secondary one
  /// beside «حاول مرة أخرى» (one FilledButton per screen, C-01).
  Widget _unbindButton() {
    final icon = _isSubmitting
        ? const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Icon(
            _isPending
                ? Icons.hourglass_top_rounded
                : Icons.phonelink_erase_rounded,
          );
    final label = Text(
      _isSubmitting
          ? _l10n.deviceLockSubmitting
          : (_isPending
                ? _l10n.deviceLockPendingUnbindButton
                : _l10n.deviceLockSendUnbindButton),
    );
    final onPressed = _isSubmitting ? null : _handleSendUnbindRequest;
    if (widget.onRetry != null) {
      return OutlinedButton.icon(
        onPressed: onPressed,
        icon: icon,
        label: label,
      );
    }
    return FilledButton.icon(onPressed: onPressed, icon: icon, label: label);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    // TAS-736 review 5: the server sends no model, so the row is left out
    // rather than always reading «جهاز معتمد سابق».
    final boundModel = widget.boundDeviceModel?.trim() ?? '';
    final currentModel = widget.currentDeviceModel?.trim() ?? '';

    final tt = theme.textTheme;
    final sem = theme.extension<TashilSemanticColors>();
    // TAS-349: kit dialog shape and colours from the theme; the lock is a
    // warning (not an error); text from the textTheme; theme buttons.
    Widget deviceRow(
      IconData icon,
      Color iconColor,
      String label,
      String value,
    ) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: iconColor, size: 18),
            const SizedBox(width: TashilSpacing.sm),
            Text(label, style: tt.labelLarge),
          ],
        ),
        const SizedBox(height: TashilSpacing.xs),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 26),
          child: Text(
            value,
            style: tt.bodyMedium?.copyWith(color: colorScheme.onSurface),
          ),
        ),
      ],
    );

    return PopScope(
      canPop: false,
      child: Dialog(
        // TAS-457: the supervisor block makes it taller; scroll on short screens.
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(TashilSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(TashilSpacing.lg),
                decoration: BoxDecoration(
                  color: sem?.warningContainer ?? colorScheme.tertiaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.phonelink_lock_rounded,
                  color:
                      sem?.onWarningContainer ??
                      colorScheme.onTertiaryContainer,
                  size: 36,
                ),
              ),
              const SizedBox(height: TashilSpacing.lg),
              Text(
                _l10n.deviceLockTitle,
                textAlign: TextAlign.center,
                style: tt.headlineSmall?.copyWith(color: colorScheme.onSurface),
              ),
              const SizedBox(height: TashilSpacing.sm),
              Text(
                'عزيزي المندوب، هذا الحساب مصرح له بالعمل فقط من خلال جهازك المعتمد المسجل مسبقاً لدى النظام.',
                textAlign: TextAlign.center,
                style: tt.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              if (boundModel.isNotEmpty || currentModel.isNotEmpty) ...[
                const SizedBox(height: TashilSpacing.md),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(TashilSpacing.md),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(TashilRadius.medium),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (boundModel.isNotEmpty)
                        deviceRow(
                          Icons.check_circle_rounded,
                          colorScheme.primary,
                          'الجهاز المعتمد للحساب:',
                          boundModel,
                        ),
                      if (boundModel.isNotEmpty && currentModel.isNotEmpty)
                        const Divider(height: TashilSpacing.lg),
                      if (currentModel.isNotEmpty)
                        deviceRow(
                          Icons.cancel_rounded,
                          colorScheme.onSurfaceVariant,
                          'الجهاز الحالي المستخدم:',
                          currentModel,
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: TashilSpacing.md),
              Text(
                'إذا قمت بتغيير هاتفك أو استبداله، يمكنك إرسال طلب لفك ارتباط جهازك القديم ليتم اعتماده من قِبل الإدارة.',
                textAlign: TextAlign.center,
                style: tt.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              if (_contactBlock(tt, colorScheme) case final block?) ...[
                const SizedBox(height: TashilSpacing.md),
                block,
              ],
              const SizedBox(height: TashilSpacing.lg),
              if (widget.signedOut) ...[
                Text(
                  _l10n.deviceLockSignInHint,
                  key: const Key('device_lock_sign_in_hint'),
                  textAlign: TextAlign.center,
                  style: tt.bodyMedium?.copyWith(color: colorScheme.onSurface),
                ),
                const SizedBox(height: TashilSpacing.md),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const Key('device_lock_go_to_login'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.login_rounded),
                    label: Text(_l10n.deviceLockGoToLoginButton),
                  ),
                ),
              ] else if (widget.onRetry != null) ...[
                Text(
                  _l10n.deviceLockRetryHint,
                  key: const Key('device_lock_retry_hint'),
                  textAlign: TextAlign.center,
                  style: tt.bodyMedium?.copyWith(color: colorScheme.onSurface),
                ),
                const SizedBox(height: TashilSpacing.md),
                // TAS-736: the main action once a request exists.
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const Key('device_lock_retry'),
                    // TAS-736 review 3: off until the pending check ends.
                    onPressed: (_isSubmitting || _isChecking)
                        ? null
                        : _retryLogin,
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(_l10n.deviceLockRetryButton),
                  ),
                ),
                const SizedBox(height: TashilSpacing.sm),
              ],
              // Mandatory unbind-request button (not dismissible). Signed
              // out, the login form files the request instead.
              if (widget.signedOut)
                const SizedBox.shrink()
              else if (_isChecking)
                const SizedBox(
                  height: 48,
                  child: Center(child: LoadingIndicator(size: 32)),
                )
              else
                SizedBox(
                  width: double.infinity,
                  child: _unbindButton(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
