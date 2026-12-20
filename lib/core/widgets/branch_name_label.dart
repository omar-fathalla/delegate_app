import 'package:material_ui/material_ui.dart';

import 'package:delegate_app/core/services/branch_display_cache.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// Arabic placeholder some screens store or pass as the branch name when it
/// is unknown (e.g. the attendance detail screen compares against it). It
/// stays Arabic in code and data; [BranchNameLabel] only translates it when
/// showing it (TAS-951).
const String kUnspecifiedBranchPlaceholder = 'غير محدد';

/// Plain-text branch name for composed strings, CSV and search: an empty
/// name or the stored [kUnspecifiedBranchPlaceholder] becomes the localized
/// `unspecifiedBranch`; any other name is returned as stored (TAS-955).
String branchDisplayText(AppLocalizations l10n, String? raw) {
  final name = raw?.trim() ?? '';
  if (name.isEmpty || name == kUnspecifiedBranchPlaceholder) {
    return l10n.unspecifiedBranch;
  }
  return raw!;
}

/// Shows a branch's Arabic display name (falls back to [branchName]) with
/// the short address underneath in small grey text (hidden when empty).
class BranchNameLabel extends StatelessWidget {
  final String? branchName;

  /// Text for an empty branch name. Null (the default) shows the
  /// localized `unspecifiedBranch` ("Unspecified" / «غير محدد»).
  final String? fallback;
  final TextStyle? style;
  final bool showAddress;
  final String prefix;
  final String Function(String name)? transform;
  final int maxLines;
  final TextOverflow overflow;
  final TextAlign? textAlign;

  const BranchNameLabel({
    super.key,
    required this.branchName,
    this.fallback,
    this.style,
    this.showAddress = true,
    this.prefix = '',
    this.transform,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
    this.textAlign,
  });

  @override
  Widget build(BuildContext context) {
    final cache0 = BranchDisplayCache.instance;
    if (!cache0.isLoaded) cache0.ensureLoaded();
    return ValueListenableBuilder<int>(
      valueListenable: cache0.version,
      builder: (context, v, c) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final cache = BranchDisplayCache.instance;
    final unspecified =
        fallback ??
        AppLocalizations.of(context)?.unspecifiedBranch ??
        kUnspecifiedBranchPlaceholder;
    // The stored placeholder is always shown translated (not as [fallback]).
    final raw = branchName?.trim() == kUnspecifiedBranchPlaceholder
        ? (AppLocalizations.of(context)?.unspecifiedBranch ??
              kUnspecifiedBranchPlaceholder)
        : cache.displayName(branchName, fallback: unspecified);
    final name = '$prefix${transform != null ? transform!(raw) : raw}';
    final address = showAddress ? cache.addressFor(branchName) : '';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name,
          style: style,
          maxLines: maxLines,
          overflow: overflow,
          textAlign: textAlign,
        ),
        if (address.isNotEmpty)
          Text(
            address,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
      ],
    );
  }
}
