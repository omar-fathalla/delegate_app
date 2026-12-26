import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/skeleton.dart';
import 'package:delegate_app/features/help_videos/domain/help_video.dart';
import 'package:delegate_app/features/help_videos/presentation/widgets/help_video_icons.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

String helpVideoDuration(Duration d) =>
    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

/// «0:42 · 8 خطوات»: whatever of the two the video has.
String helpVideoMeta(HelpVideo video, AppLocalizations l10n) => [
  if (video.duration case final d?) Bidi.ltr(helpVideoDuration(d)),
  if (video.steps.isNotEmpty) l10n.helpVideosStepsCount(video.steps.length),
].join(' · ');

/// «جديد», until the video is opened.
class HelpNewLabel extends StatelessWidget {
  const HelpNewLabel({super.key});

  @override
  Widget build(BuildContext context) =>
      Badge(label: Text(AppLocalizations.of(context)!.helpVideosNewLabel));
}

/// One video in a list: topic icon, title, length and steps.
class HelpVideoTile extends StatelessWidget {
  const HelpVideoTile({
    super.key,
    required this.video,
    required this.onTap,
    this.isNew = false,
  });

  final HelpVideo video;
  final bool isNew;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final meta = helpVideoMeta(video, AppLocalizations.of(context)!);
    return Card.filled(
      margin: const EdgeInsetsDirectional.only(bottom: TashilSpacing.sm),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(TashilSpacing.md),
          child: Row(
            children: [
              Container(
                width: TashilSizes.thumbnail,
                height: TashilSizes.thumbnail,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(TashilRadius.medium),
                ),
                child: Icon(helpVideoIcon(video.icon), color: scheme.onPrimary),
              ),
              const SizedBox(width: TashilSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(video.title, style: text.titleSmall),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: TashilSpacing.xs),
                      Text(
                        meta,
                        style: text.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: TashilSpacing.sm),
              if (isNew)
                const HelpNewLabel()
              else
                Icon(
                  Icons.play_circle_outline_rounded,
                  color: scheme.onSurfaceVariant,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A [HelpVideoTile] while the list loads.
class HelpVideoTileSkeleton extends StatelessWidget {
  const HelpVideoTileSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const Card.outlined(
    margin: EdgeInsetsDirectional.only(bottom: TashilSpacing.sm),
    child: Padding(
      padding: EdgeInsets.all(TashilSpacing.md),
      child: Row(
        children: [
          Skeleton(
            width: TashilSizes.thumbnail,
            height: TashilSizes.thumbnail,
            radius: TashilRadius.medium,
          ),
          SizedBox(width: TashilSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Skeleton(width: 160, height: 14),
                SizedBox(height: TashilSpacing.sm),
                Skeleton(width: 90, height: 12),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// The larger card of «الجديد في التطبيق».
class HelpVideoFeatureCard extends StatelessWidget {
  const HelpVideoFeatureCard({
    super.key,
    required this.video,
    required this.onTap,
    this.isNew = false,
  });

  final HelpVideo video;
  final bool isNew;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final meta = helpVideoMeta(video, AppLocalizations.of(context)!);
    return Card.filled(
      margin: const EdgeInsetsDirectional.only(bottom: TashilSpacing.md),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: scheme.primary,
              padding: const EdgeInsets.symmetric(vertical: TashilSpacing.xl),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    helpVideoIcon(video.icon),
                    size: 40,
                    color: scheme.onPrimary,
                  ),
                  const SizedBox(width: TashilSpacing.lg),
                  Icon(
                    Icons.play_circle_rounded,
                    size: 56,
                    color: scheme.onPrimary,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(TashilSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(video.title, style: text.titleMedium),
                      ),
                      if (isNew) ...[
                        const SizedBox(width: TashilSpacing.sm),
                        const HelpNewLabel(),
                      ],
                    ],
                  ),
                  if (video.summary.isNotEmpty) ...[
                    const SizedBox(height: TashilSpacing.xs),
                    Text(
                      video.summary,
                      style: text.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (meta.isNotEmpty) ...[
                    const SizedBox(height: TashilSpacing.sm),
                    Text(
                      meta,
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
