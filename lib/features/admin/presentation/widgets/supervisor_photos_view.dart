import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/chips.dart';
import 'package:delegate_app/core/widgets/app_photo_image.dart';
import 'package:delegate_app/features/admin/presentation/widgets/supervisor_list_parts.dart';
import 'package:delegate_app/features/hr/presentation/pages/tabs/hr_photos_tab.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/captured_photo.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';

/// TAS-1130: the «الصور» tab of the company supervisor's «نظام الصور»: the
/// branch and delegate filters, then the photos grouped by day.
/// [HRPhotosTab] keeps the loading, the filters and the photo dialog.
class SupervisorPhotosView extends StatelessWidget {
  const SupervisorPhotosView({super.key, required this.data});

  final HrPhotosViewData data;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final photos = data.photos;
    final days = <DateTime, List<CapturedPhoto>>{};
    for (final p in [
      ...photos,
    ]..sort((a, b) => b.capturedAt.compareTo(a.capturedAt))) {
      days.putIfAbsent(DateUtils.dateOnly(p.capturedAt), () => []).add(p);
    }
    return SupervisorListView(
      onRefresh: data.onRefresh,
      // The FAB never covers the last row.
      bottomPadding: TashilSpacing.xxl * 3,
      header: [
        Wrap(
          spacing: TashilSpacing.sm,
          runSpacing: TashilSpacing.sm,
          children: [
            MenuFilterChip<String>(
              key: const Key('supervisor_photos_branch'),
              icon: Icons.storefront_outlined,
              label: l10n.hrTabsAllBranches,
              allLabel: l10n.hrTabsAllBranches,
              options: {
                for (final b in data.branches) b: supervisorBranchText(l10n, b),
              },
              value: data.branch,
              onChanged: data.onBranchChanged,
            ),
            MenuFilterChip<String>(
              key: const Key('supervisor_photos_delegate'),
              icon: Icons.person_outline_rounded,
              label: l10n.supervisorAllDelegates,
              allLabel: l10n.supervisorAllDelegates,
              options: {for (final d in data.delegates) d: d},
              value: data.delegate,
              onChanged: data.onDelegateChanged,
            ),
          ],
        ),
      ],
      slivers: [
        if (data.isLoading)
          const SupervisorStateSliver.loading(cards: false)
        else if (data.errorMessage != null)
          SupervisorStateSliver(
            icon: Icons.error_outline_rounded,
            title: data.errorMessage!,
            onRetry: data.onRefresh,
          )
        else if (photos.isEmpty)
          SupervisorStateSliver(
            icon: Icons.photo_library_outlined,
            title: data.isFiltered
                ? l10n.hrTabsNoFieldPhotosMatchFilter
                : l10n.hrTabsNoFieldPhotosYet,
            actionLabel: l10n.hrTabsClearFiltersShowAll,
            onRetry: data.isFiltered
                ? () {
                    data.onBranchChanged(null);
                    data.onDelegateChanged(null);
                  }
                : null,
          )
        else
          for (final e in days.entries) ...[
            SliverToBoxAdapter(
              child: _DayHeader(day: e.key, count: e.value.length),
            ),
            SliverPadding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                TashilSpacing.lg,
                0,
                TashilSpacing.lg,
                TashilSpacing.lg,
              ),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 260,
                  childAspectRatio: 0.85,
                  crossAxisSpacing: TashilSpacing.md,
                  mainAxisSpacing: TashilSpacing.md,
                ),
                itemCount: e.value.length,
                itemBuilder: (context, i) => _PhotoTile(
                  key: ValueKey('supervisor_photo_${e.value[i].uid}'),
                  photo: e.value[i],
                  onTap: () => data.onOpen(e.value[i]),
                ),
              ),
            ),
          ],
      ],
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.day, required this.count});

  final DateTime day;
  final int count;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        TashilSpacing.lg,
        0,
        TashilSpacing.lg,
        TashilSpacing.md,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              DateFormat(
                day.year == DateTime.now().year ? 'EEEE d MMMM' : 'd MMMM yyyy',
                l10n.localeName,
              ).format(day),
              style: theme.textTheme.titleSmall,
            ),
          ),
          const SizedBox(width: TashilSpacing.sm),
          Text(
            l10n.photosCount(count),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({super.key, required this.photo, required this.onTap});

  final CapturedPhoto photo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;
    // Same colours over a photo in light and dark mode.
    final over = hrOverPhotoScheme(context);
    return Material(
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(TashilRadius.large),
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AppPhotoImage(
            photoUrl: photo.photoUrl,
            isThumbnail: true,
            fit: BoxFit.cover,
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              color: over.scrim.withValues(alpha: 0.7),
              padding: const EdgeInsets.all(TashilSpacing.sm),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    photo.delegateName,
                    style: text.titleSmall?.copyWith(color: over.onSurface),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  // The time never wraps; a long branch name is cut instead.
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          supervisorBranchText(l10n, photo.branchName),
                          style: text.bodySmall?.copyWith(
                            color: over.onSurface,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        ' · ${DateFormat('hh:mm a', l10n.localeName).format(photo.capturedAt)}',
                        style: text.bodySmall?.copyWith(color: over.onSurface),
                        maxLines: 1,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: InkWell(onTap: onTap),
          ),
        ],
      ),
    );
  }
}
