import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/features/admin/domain/entities/branch.dart';
import 'package:delegate_app/features/attendance/data/chain_branches_loader.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Loads one chain's branches (`organizations/{org}/branches` merged with
/// the root `branches` of that chain).
typedef PhotoRequestBranchesLoad = Future<ChainBranches> Function(String orgId);

/// What a photo permission request sheet knows about the chain's branches.
@immutable
class PhotoRequestBranchesState {
  const PhotoRequestBranchesState._({
    required this.loading,
    required this.failed,
    required this.branches,
  });

  const PhotoRequestBranchesState.loading()
    : this._(loading: true, failed: false, branches: const []);

  const PhotoRequestBranchesState.failed()
    : this._(loading: false, failed: true, branches: const []);

  const PhotoRequestBranchesState.loaded(List<Branch> branches)
    : this._(loading: false, failed: false, branches: branches);

  final bool loading;
  final bool failed;
  final List<Branch> branches;

  /// A request is sent only for a loaded, non-empty branch list: never for
  /// «all branches» when the load failed (TAS-758).
  bool get canSubmit => !loading && !failed && branches.isNotEmpty;
}

/// Loads the branches a photo permission request covers: the branches of
/// the requester's own chain, by chain id only (TAS-758).
///
/// The old sheets read the whole root `branches` collection and kept a
/// branch when its chain *name* looked like the requester's, so a branch
/// with an empty chain name matched every chain ('x'.contains('') is true)
/// and other chains' branches were saved on the permission, while the
/// chain's nested branches (`organizations/{org}/branches`) were missing.
/// This uses the same [ChainBranchesLoader] as attendance (TAS-416).
///
/// Isolation here is client-side only: `firestore.rules` do not check that
/// a permission's `branchIds` belong to its chain.
class PhotoRequestBranches extends StatefulWidget {
  const PhotoRequestBranches({
    super.key,
    required this.organizationUID,
    required this.builder,
    this.load,
  });

  final String organizationUID;
  final Widget Function(
    BuildContext context,
    PhotoRequestBranchesState state,
    VoidCallback retry,
  )
  builder;

  /// Defaults to [debugLoadOverride], then [ChainBranchesLoader.load].
  final PhotoRequestBranchesLoad? load;

  /// Lets widget tests that open a request sheet deep inside a screen
  /// supply the branches without Firestore.
  @visibleForTesting
  static PhotoRequestBranchesLoad? debugLoadOverride;

  @override
  State<PhotoRequestBranches> createState() => _PhotoRequestBranchesState();
}

class _PhotoRequestBranchesState extends State<PhotoRequestBranches> {
  PhotoRequestBranchesState _state = const PhotoRequestBranchesState.loading();
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load(initial: true);
  }

  @override
  void didUpdateWidget(covariant PhotoRequestBranches oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.organizationUID != widget.organizationUID) {
      // A build follows didUpdateWidget, so no setState here.
      _load(initial: true);
    }
  }

  void _set(PhotoRequestBranchesState next, {required bool initial}) {
    if (initial) {
      _state = next;
    } else {
      setState(() => _state = next);
    }
  }

  Future<void> _load({bool initial = false}) async {
    final generation = ++_generation;
    final orgId = widget.organizationUID.trim();
    if (orgId.isEmpty) {
      // No chain: never fall back to «all branches».
      _set(const PhotoRequestBranchesState.failed(), initial: initial);
      return;
    }
    if (!_state.loading) {
      _set(const PhotoRequestBranchesState.loading(), initial: initial);
    }
    final load =
        widget.load ??
        PhotoRequestBranches.debugLoadOverride ??
        ChainBranchesLoader().load;
    PhotoRequestBranchesState next;
    try {
      final result = await load(orgId);
      final branches =
          result.branches.where((b) => b.id.trim().isNotEmpty).toList()..sort(
            (a, b) => a.branchName.toLowerCase().compareTo(
              b.branchName.toLowerCase(),
            ),
          );
      // A partial read (one of the two places failed) may miss some of
      // the chain's branches: treat it as failed, so a request is never
      // saved for part of the chain without the requester knowing, and
      // the retry button shows (TAS-758).
      next = result.failed || result.partial
          ? const PhotoRequestBranchesState.failed()
          : PhotoRequestBranchesState.loaded(branches);
    } catch (e) {
      debugPrint('PhotoRequestBranches: load failed: $e');
      next = const PhotoRequestBranchesState.failed();
    }
    if (!mounted || generation != _generation) return;
    setState(() => _state = next);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _state, _load);
}

/// The note under the branch scope when no request can be sent, with a
/// retry button after a failed load.
class PhotoRequestBranchesProblem extends StatelessWidget {
  const PhotoRequestBranchesProblem({
    super.key,
    required this.state,
    required this.retry,
    required this.failedText,
    required this.emptyText,
    required this.retryLabel,
  });

  final PhotoRequestBranchesState state;
  final VoidCallback retry;
  final String failedText;
  final String emptyText;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    if (state.loading || state.canSubmit) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            state.failed
                ? Icons.error_outline_rounded
                : Icons.info_outline_rounded,
            size: 18,
            color: state.failed
                ? theme.colorScheme.error
                : theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              state.failed ? failedText : emptyText,
              key: const ValueKey('photo_request_branches_problem'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: state.failed
                    ? theme.colorScheme.error
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (state.failed)
            TextButton(
              key: const ValueKey('photo_request_branches_retry'),
              onPressed: retry,
              child: Text(retryLabel),
            ),
        ],
      ),
    );
  }
}

/// The branch count chip on the scope card of a photo permission request
/// sheet (supervisor and HR, TAS-856). The count only: the chain name is in
/// the line under it, so a long chain name never hides the count.
class PhotoRequestBranchCountChip extends StatelessWidget {
  const PhotoRequestBranchCountChip({
    super.key,
    required this.count,
    required this.borderRadius,
  });

  final int count;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: TashilSpacing.md,
        vertical: TashilSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: cs.secondary,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: Text(
        AppLocalizations.of(context)!.photoReqBranchesCount(count),
        key: const ValueKey('photo_request_branch_count'),
        maxLines: 1,
        softWrap: false,
        style: theme.textTheme.labelLarge?.copyWith(
          color: cs.onSecondary,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

/// The submit button of a photo permission request sheet (supervisor and
/// HR, TAS-856): a short label on one line, centred, with side padding, in
/// the button's own `onPrimary` colour (no text-theme colour on top of it).
class PhotoRequestSubmitButton extends StatelessWidget {
  const PhotoRequestSubmitButton({
    super.key,
    required this.onPressed,
    required this.borderRadius,
    this.icon,
  });

  final VoidCallback? onPressed;
  final double borderRadius;
  final Widget? icon;

  @override
  Widget build(BuildContext context) {
    // The weight goes in the button's textStyle: its colour is ignored
    // there, so the label keeps the button's onPrimary foreground.
    final style = FilledButton.styleFrom(
      textStyle: Theme.of(
        context,
      ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.bold),
      padding: const EdgeInsets.symmetric(
        horizontal: TashilSpacing.xl,
        vertical: TashilSpacing.lg,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(borderRadius),
      ),
    );
    final label = Text(
      AppLocalizations.of(context)!.photoReqSubmitForApproval,
      textAlign: TextAlign.center,
    );
    const key = ValueKey('photo_request_submit');
    final icon = this.icon;
    if (icon == null) {
      return FilledButton(
        key: key,
        onPressed: onPressed,
        style: style,
        child: label,
      );
    }
    return FilledButton.icon(
      key: key,
      onPressed: onPressed,
      style: style,
      icon: icon,
      label: label,
    );
  }
}
