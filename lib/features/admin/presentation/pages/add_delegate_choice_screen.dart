import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/widgets/loading_indicator.dart';
import 'package:delegate_app/features/admin/data/add_delegate_chains.dart';
import 'package:delegate_app/features/admin/presentation/pages/add_delegate_form_screen.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_request_form_screen.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_inner_page.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

typedef AddDelegateChainsLoader = Future<AddDelegateChains> Function();

/// The one way into «إضافة مندوب» (TAS-1189): company supervisor, HR tab and
/// HR web. Returns true when a request was sent.
///
/// Inside the web HR shell it opens as an inner page (TAS-140), elsewhere as
/// a full-screen page.
Future<bool?> openAddDelegateChoice(
  BuildContext context,
  Delegate supervisor, {
  AddDelegateChainsLoader? debugChainsLoader,
}) => pushHrInnerPage<bool>(
  context,
  title: AppLocalizations.of(context)!.addDelegate,
  builder: (_, inShell) => AddDelegateChoiceScreen(
    supervisor: supervisor,
    inShell: inShell,
    debugChainsLoader: debugChainsLoader,
  ),
);

/// «المندوب هيشتغل فين؟»: «فتح الله ماركت» or «الشركات العامة». A choice the
/// company cannot use stays visible, disabled, with the reason.
class AddDelegateChoiceScreen extends StatefulWidget {
  const AddDelegateChoiceScreen({
    super.key,
    required this.supervisor,
    this.inShell = false,
    this.debugChainsLoader,
  });

  final Delegate supervisor;

  /// Inside the web HR shell: the breadcrumb already carries the title.
  final bool inShell;

  /// Tests only: replaces the Firestore reads.
  final AddDelegateChainsLoader? debugChainsLoader;

  @override
  State<AddDelegateChoiceScreen> createState() =>
      _AddDelegateChoiceScreenState();
}

class _AddDelegateChoiceScreenState extends State<AddDelegateChoiceScreen> {
  late Future<AddDelegateChains> _chains = _load();

  Future<AddDelegateChains> _load() =>
      widget.debugChainsLoader?.call() ??
      loadAddDelegateChains(
        firestore: FirebaseFirestore.instance,
        companyUID: widget.supervisor.companyUID,
      );

  void _retry() {
    final next = _load();
    // Block body: setState refuses a callback that returns a Future.
    setState(() {
      _chains = next;
    });
  }

  Future<void> _openGeneral(AddDelegateChains chains) async {
    final sent = await pushHrInnerPage<bool>(
      context,
      title: AppLocalizations.of(context)!.addChoiceGeneralTitle,
      maxWidth: HrInnerPageWidth.wide,
      builder: (_, inShell) => AddDelegateFormScreen(
        supervisor: widget.supervisor,
        inShell: inShell,
        registrationChain: chains.registrationChain(
          widget.supervisor.organizationUID,
        ),
      ),
    );
    if (sent == true && mounted) Navigator.of(context).pop(true);
  }

  /// TAS-1190: the base chain's papers, the same steps as its website.
  Future<void> _openFathalla(AddDelegateChains chains) async {
    final sent = await pushHrInnerPage<bool>(
      context,
      title: AppLocalizations.of(context)!.fatTitle,
      builder: (_, inShell) => FathallaRequestFormScreen(
        supervisor: widget.supervisor,
        chain: chains.base,
        inShell: inShell,
      ),
    );
    if (sent == true && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final body = SafeArea(
      child: FutureBuilder<AddDelegateChains>(
        future: _chains,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: DelayedLoadingIndicator());
          }
          final chains = snap.data;
          if (chains == null) {
            return Center(
              child: SingleChildScrollView(
                child: EmptyState(
                  icon: Icons.error_outline_rounded,
                  title: l10n.addChoiceLoadFailed,
                  message: l10n.addChoiceLoadFailedHint,
                  action: FilledButton.tonalIcon(
                    onPressed: _retry,
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(l10n.retry),
                  ),
                ),
              ),
            );
          }
          return _choices(context, l10n, chains);
        },
      ),
    );
    if (widget.inShell) return body;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.addDelegate)),
      body: body,
    );
  }

  Widget _choices(
    BuildContext context,
    AppLocalizations l10n,
    AddDelegateChains chains,
  ) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: AlignmentDirectional.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: HrInnerPageWidth.form),
        child: ListView(
          padding: const EdgeInsetsDirectional.all(TashilSpacing.page),
          children: [
            Semantics(
              header: true,
              child: Text(l10n.addChoiceQuestion, style: text.titleLarge),
            ),
            const SizedBox(height: TashilSpacing.xs),
            Text(
              l10n.addChoiceHint,
              style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: TashilSpacing.lg),
            _ChoiceCard(
              key: const ValueKey('add_delegate_choice_fathalla'),
              icon: Icons.storefront_rounded,
              title: l10n.addChoiceFathallaTitle,
              subtitle: l10n.addChoiceFathallaSubtitle,
              points: [
                (Icons.description_outlined, l10n.addChoiceFathallaPapers),
                (Icons.how_to_reg_outlined, l10n.addChoiceFathallaReview),
                (Icons.qr_code_rounded, l10n.addChoiceFathallaAttendance),
              ],
              lockedReason: chains.inBase
                  ? null
                  : l10n.addChoiceFathallaNotRegistered,
              onTap: () => _openFathalla(chains),
            ),
            const SizedBox(height: TashilSpacing.md),
            _ChoiceCard(
              key: const ValueKey('add_delegate_choice_general'),
              icon: Icons.business_rounded,
              title: l10n.addChoiceGeneralTitle,
              subtitle: l10n.addChoiceGeneralSubtitle,
              points: [
                (Icons.badge_outlined, l10n.addChoiceGeneralPapers),
                (Icons.location_on_outlined, l10n.addChoiceGeneralAttendance),
              ],
              lockedReason: chains.hasGeneral
                  ? null
                  : l10n.addChoiceGeneralNoChains,
              onTap: () => _openGeneral(chains),
            ),
            const SizedBox(height: TashilSpacing.lg),
            Text(
              l10n.addChoiceNote,
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.points,
    required this.lockedReason,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final List<(IconData, String)> points;

  /// Why the choice cannot be used; null when it can.
  final String? lockedReason;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final reason = lockedReason;
    final enabled = reason == null;
    final muted = text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);
    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: enabled,
        child: Card.filled(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? onTap : null,
            child: Padding(
              padding: const EdgeInsetsDirectional.all(TashilSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: enabled
                            ? scheme.primary
                            : scheme.surfaceContainerLow,
                        foregroundColor: enabled
                            ? scheme.onPrimary
                            : scheme.onSurfaceVariant,
                        child: Icon(icon),
                      ),
                      const SizedBox(width: TashilSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: text.titleMedium),
                            Text(subtitle, style: muted),
                          ],
                        ),
                      ),
                      if (enabled)
                        Icon(
                          Icons.chevron_right_rounded,
                          color: scheme.onSurfaceVariant,
                        ),
                    ],
                  ),
                  const SizedBox(height: TashilSpacing.md),
                  for (final (pointIcon, label) in points)
                    _line(pointIcon, label, muted, scheme.onSurfaceVariant),
                  if (reason != null) ...[
                    const SizedBox(height: TashilSpacing.sm),
                    _line(
                      Icons.lock_outline_rounded,
                      reason,
                      text.bodyMedium?.copyWith(color: scheme.onSurface),
                      scheme.onSurface,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _line(IconData icon, String label, TextStyle? style, Color color) =>
      Padding(
        padding: const EdgeInsetsDirectional.only(top: TashilSpacing.xs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: TashilSpacing.sm),
            Expanded(child: Text(label, style: style)),
          ],
        ),
      );
}
