// TAS-850: «خصوصيتك في العمل» (Document 03 part b), the limited screen after
// «ليس الآن», the gate around the delegate home, and the GPS request used by
// check-in. Text comes from the ARB keys `employeeConsent*`.
import 'dart:async';

import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/widgets/loading_indicator.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/services/fcm_device_token_store.dart';
import 'package:delegate_app/core/widgets/app_logout_modal.dart';
import 'package:delegate_app/features/consent/employee_consent_service.dart';
import 'package:delegate_app/features/feedback/presentation/bloc/feedback_bloc.dart';
import 'package:delegate_app/features/feedback/presentation/pages/submit_feedback_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_engine.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

/// Who has to consent: delegates on the phone app (the web never tracks).
bool consentAppliesTo(Delegate delegate) =>
    delegate.role == UserRole.delegate && WebRuntimePolicy.liveTrackingEnabled;

/// The Auth uid the records belong to (= `request.auth.uid` in the rules).
String? currentConsentUid() {
  try {
    return FirebaseAuth.instance.currentUser?.uid;
  } catch (_) {
    return null;
  }
}

/// Sends one decision with the device, language and audit fields.
Future<void> recordConsent(
  BuildContext context, {
  required Delegate delegate,
  required ConsentRecord record,
  EmployeeConsentService? service,
}) async {
  final svc = service ?? EmployeeConsentService.instance;
  final uid = svc.uid ?? currentConsentUid();
  if (uid == null || uid.isEmpty) return;
  final language = Localizations.localeOf(context).languageCode;
  String deviceId = '';
  try {
    deviceId = await FcmInstallId.load();
  } catch (_) {}
  await svc.save(
    record,
    uid: uid,
    language: language,
    deviceId: deviceId,
    delegateId: delegate.uid,
    companyId: delegate.companyUID,
  );
}

/// The consent form. Returns through [onAccept] / [onNotNow]; the screen
/// itself never navigates.
class EmployeeConsentScreen extends StatefulWidget {
  const EmployeeConsentScreen({
    super.key,
    required this.onAccept,
    required this.onNotNow,
    this.onReadPolicy,
  });

  /// Called with box 2 (boxes 1 and 3 are always true here).
  final ValueChanged<bool> onAccept;
  final VoidCallback onNotNow;

  /// Opens the Privacy Policy on top; defaults to `/privacy-policy`.
  final VoidCallback? onReadPolicy;

  @override
  State<EmployeeConsentScreen> createState() => _EmployeeConsentScreenState();
}

class _EmployeeConsentScreenState extends State<EmployeeConsentScreen> {
  bool _box1 = false;
  bool _box2 = false;
  bool _box3 = false;

  bool get _canAccept => _box1 && _box3;

  void _readPolicy() {
    final open = widget.onReadPolicy;
    if (open != null) {
      open();
    } else {
      context.push('/privacy-policy');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(l10n.employeeConsentTitle),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsetsDirectional.all(TashilSpacing.page),
                children: [
                  Text(
                    l10n.employeeConsentBody,
                    style: theme.textTheme.bodyLarge,
                  ),
                  const SizedBox(height: TashilSpacing.lg),
                  _box(
                    key: const Key('employee_consent_box1'),
                    value: _box1,
                    title: l10n.employeeConsentBox1,
                    note: l10n.employeeConsentRequired,
                    onChanged: (v) => setState(() => _box1 = v),
                  ),
                  _box(
                    key: const Key('employee_consent_box2'),
                    value: _box2,
                    title: l10n.employeeConsentBox2,
                    note: l10n.employeeConsentRequiredGps,
                    onChanged: (v) => setState(() => _box2 = v),
                  ),
                  _box(
                    key: const Key('employee_consent_box3'),
                    value: _box3,
                    title: l10n.employeeConsentBox3,
                    note: l10n.employeeConsentRequiredApp,
                    onChanged: (v) => setState(() => _box3 = v),
                  ),
                  const SizedBox(height: TashilSpacing.sm),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      key: const Key('employee_consent_read_policy'),
                      onPressed: _readPolicy,
                      icon: const Icon(Symbols.privacy_tip_rounded),
                      label: Text(l10n.employeeConsentReadPolicy),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                TashilSpacing.page,
                TashilSpacing.sm,
                TashilSpacing.page,
                TashilSpacing.page,
              ),
              // Wraps under large text (200%) instead of overflowing.
              child: OverflowBar(
                alignment: MainAxisAlignment.spaceBetween,
                overflowAlignment: OverflowBarAlignment.end,
                overflowSpacing: TashilSpacing.sm,
                children: [
                  TextButton(
                    key: const Key('employee_consent_not_now'),
                    onPressed: widget.onNotNow,
                    child: Text(l10n.employeeConsentNotNow),
                  ),
                  FilledButton(
                    key: const Key('employee_consent_accept'),
                    onPressed: _canAccept ? () => widget.onAccept(_box2) : null,
                    child: Text(l10n.employeeConsentAccept),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _box({
    required Key key,
    required bool value,
    required String title,
    required String note,
    required ValueChanged<bool> onChanged,
  }) => CheckboxListTile(
    key: key,
    value: value,
    onChanged: (v) => onChanged(v ?? false),
    controlAffinity: ListTileControlAffinity.leading,
    contentPadding: EdgeInsetsDirectional.zero,
    title: Text(title),
    subtitle: Text(note),
  );
}

/// After «ليس الآن» (box 3 is required to use the app): review the consent,
/// read the policy or log out. Nothing is written to Firestore.
class EmployeeConsentLimitedScreen extends StatelessWidget {
  const EmployeeConsentLimitedScreen({
    super.key,
    required this.onReview,
    required this.onLogout,
    this.onReadPolicy,
  });

  final VoidCallback onReview;
  final VoidCallback onLogout;
  final VoidCallback? onReadPolicy;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(l10n.employeeConsentTitle),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsetsDirectional.all(TashilSpacing.page),
          children: [
            Icon(
              Symbols.privacy_tip_rounded,
              size: TashilSpacing.xxl * 2,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: TashilSpacing.lg),
            Text(
              l10n.employeeConsentLimitedTitle,
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: TashilSpacing.sm),
            Text(
              l10n.employeeConsentLimitedBody,
              style: theme.textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: TashilSpacing.xl),
            FilledButton(
              key: const Key('employee_consent_review'),
              onPressed: onReview,
              child: Text(l10n.employeeConsentReview),
            ),
            const SizedBox(height: TashilSpacing.sm),
            OutlinedButton(
              key: const Key('employee_consent_limited_policy'),
              onPressed: onReadPolicy ?? () => context.push('/privacy-policy'),
              child: Text(l10n.employeeConsentReadPolicy),
            ),
            const SizedBox(height: TashilSpacing.sm),
            TextButton(
              key: const Key('employee_consent_logout'),
              onPressed: onLogout,
              child: Text(l10n.logout),
            ),
          ],
        ),
      ),
    );
  }
}

/// Wraps the delegate home: the consent screen (or the limited screen) until
/// boxes 1 and 3 are given on the current version.
class EmployeeConsentGateView extends StatefulWidget {
  const EmployeeConsentGateView({
    super.key,
    required this.delegate,
    required this.child,
    this.service,
    this.uid,
  });

  final Delegate delegate;
  final Widget child;

  /// Tests only.
  final EmployeeConsentService? service;
  final String? uid;

  @override
  State<EmployeeConsentGateView> createState() =>
      _EmployeeConsentGateViewState();
}

class _EmployeeConsentGateViewState extends State<EmployeeConsentGateView> {
  EmployeeConsentService get _svc =>
      widget.service ?? EmployeeConsentService.instance;
  bool _loading = true;
  bool _notNow = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final uid = widget.uid ?? currentConsentUid();
    if (uid != null && uid.isNotEmpty) {
      await _svc.load(uid);
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!consentAppliesTo(widget.delegate)) return widget.child;
    return ValueListenableBuilder<ConsentRecord?>(
      valueListenable: _svc.state,
      builder: (context, record, _) {
        if (record?.allowsApp ?? false) return widget.child;
        if (_loading) {
          return const Scaffold(body: Center(child: TashilLoadingIndicator()));
        }
        if (_notNow) {
          return EmployeeConsentLimitedScreen(
            onReview: () => setState(() => _notNow = false),
            onLogout: () =>
                AppLogoutModal.show(context, delegate: widget.delegate),
          );
        }
        return EmployeeConsentScreen(
          onNotNow: () => setState(() => _notNow = true),
          onAccept: (box2) => recordConsent(
            context,
            delegate: widget.delegate,
            service: _svc,
            record: ConsentRecord(
              event: ConsentEvent.accept,
              version: kEmployeeConsentVersion,
              readPolicy: true,
              locationDuringWork: box2,
              storageAbroad: true,
            ),
          ),
        );
      },
    );
  }
}

/// Check-in asks for GPS without box 2: the form opens again on top.
abstract final class EmployeeConsentFlow {
  static Future<bool> requestGps(
    BuildContext context, {
    required Delegate delegate,
  }) async {
    final svc = EmployeeConsentService.instance;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (routeContext) => EmployeeConsentScreen(
          onNotNow: () => Navigator.of(routeContext).pop(),
          onAccept: (box2) async {
            await recordConsent(
              routeContext,
              delegate: delegate,
              record: ConsentRecord(
                event: ConsentEvent.accept,
                version: kEmployeeConsentVersion,
                readPolicy: true,
                locationDuringWork: box2,
                storageAbroad: true,
              ),
            );
            if (routeContext.mounted) Navigator.of(routeContext).pop();
          },
        ),
      ),
    );
    final ok = svc.allowsGps;
    if (!ok && context.mounted) {
      showTashilSnackBar(
        context,
        AppLocalizations.of(context)!.employeeConsentGpsPaused,
      );
    }
    return ok;
  }
}

/// Shown above the delegate home while GPS attendance is paused (box 2 not
/// given).
class GpsConsentPausedCard extends StatelessWidget {
  const GpsConsentPausedCard({super.key, this.service});

  final EmployeeConsentService? service;

  @override
  Widget build(BuildContext context) {
    final svc = service ?? EmployeeConsentService.instance;
    return ValueListenableBuilder<ConsentRecord?>(
      valueListenable: svc.state,
      builder: (context, record, _) {
        if (record == null || !record.allowsApp || record.allowsGps) {
          return const SizedBox.shrink();
        }
        final scheme = Theme.of(context).colorScheme;
        return Material(
          color: scheme.secondaryContainer,
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: TashilSpacing.page,
              vertical: TashilSpacing.sm,
            ),
            child: Row(
              children: [
                Icon(
                  Symbols.location_off_rounded,
                  color: scheme.onSecondaryContainer,
                ),
                const SizedBox(width: TashilSpacing.md),
                Expanded(
                  child: Text(
                    AppLocalizations.of(context)!.employeeConsentGpsPaused,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// «التتبع المباشر يعمل…» while the shift's live tracking runs.
class LiveTrackingStatusBanner extends StatelessWidget {
  const LiveTrackingStatusBanner({super.key, this.state});

  final ValueListenable<LiveTrackingUiState>? state;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<LiveTrackingUiState>(
      valueListenable: state ?? DelegateTrackingEngine.uiState,
      builder: (context, s, _) {
        if (!s.sessionActive) return const SizedBox.shrink();
        final l10n = AppLocalizations.of(context)!;
        final scheme = Theme.of(context).colorScheme;
        final on = s.liveOn;
        return Material(
          color: on ? scheme.primaryContainer : scheme.surfaceContainerHigh,
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: TashilSpacing.page,
              vertical: TashilSpacing.sm,
            ),
            child: Row(
              children: [
                Icon(
                  on
                      ? Symbols.my_location_rounded
                      : Symbols.location_disabled_rounded,
                  color: on
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: TashilSpacing.md),
                Expanded(
                  child: Text(
                    on ? l10n.liveTrackingOnBanner : l10n.liveTrackingOffBanner,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: on
                          ? scheme.onPrimaryContainer
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Settings > «الخصوصية والموافقة»: status, withdraw, request my data.
class EmployeeConsentSettingsPage extends StatelessWidget {
  const EmployeeConsentSettingsPage({super.key, required this.delegate});

  final Delegate delegate;

  static Future<void> open(BuildContext context, Delegate delegate) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => EmployeeConsentSettingsPage(delegate: delegate),
        ),
      );

  Future<void> _withdraw(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await showTashilDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l10n.employeeConsentWithdraw),
        content: Text(l10n.employeeConsentWithdrawConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            key: const Key('employee_consent_withdraw_confirm'),
            onPressed: () => Navigator.pop(c, true),
            child: Text(l10n.employeeConsentWithdraw),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    // Stop first: the withdrawal takes effect even before the write lands.
    if (DelegateTrackingEngine.sharedIsTracking) {
      DelegateTrackingEngine().stopTrackingSession();
    }
    final previous = EmployeeConsentService.instance.record;
    unawaited(
      recordConsent(
        context,
        delegate: delegate,
        record: ConsentRecord(
          event: ConsentEvent.withdraw,
          version: kEmployeeConsentVersion,
          readPolicy: previous?.readPolicy ?? false,
          locationDuringWork: false,
          storageAbroad: false,
        ),
      ),
    );
    if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  void _requestData(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BlocProvider(
          create: (_) => di.sl<FeedbackBloc>(),
          child: SubmitFeedbackScreen(
            delegate: delegate,
            initialContent: l10n.employeeConsentRequestDataMessage,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.employeeConsentSettingsTitle)),
      body: ValueListenableBuilder<ConsentRecord?>(
        valueListenable: EmployeeConsentService.instance.state,
        builder: (context, record, _) {
          final status = record?.allowsGps ?? false
              ? l10n.employeeConsentStatusGiven(Bidi.ltr(record!.version))
              : (record?.allowsApp ?? false)
              ? l10n.employeeConsentStatusNoGps
              : l10n.employeeConsentStatusNone;
          return ListView(
            padding: const EdgeInsetsDirectional.all(TashilSpacing.page),
            children: [
              Text(status, style: theme.textTheme.bodyLarge),
              const SizedBox(height: TashilSpacing.xl),
              OutlinedButton.icon(
                key: const Key('employee_consent_request_data'),
                onPressed: () => _requestData(context),
                icon: const Icon(Symbols.download_rounded),
                label: Text(l10n.employeeConsentRequestData),
              ),
              const SizedBox(height: TashilSpacing.sm),
              OutlinedButton.icon(
                key: const Key('employee_consent_policy'),
                onPressed: () => context.push('/privacy-policy'),
                icon: const Icon(Symbols.privacy_tip_rounded),
                label: Text(l10n.employeeConsentReadPolicy),
              ),
              if (record?.allowsApp ?? false) ...[
                const SizedBox(height: TashilSpacing.sm),
                TextButton.icon(
                  key: const Key('employee_consent_withdraw'),
                  onPressed: () => _withdraw(context),
                  icon: const Icon(Symbols.block_rounded),
                  label: Text(l10n.employeeConsentWithdraw),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
