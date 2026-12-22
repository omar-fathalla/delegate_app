import 'dart:math' as math;

import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/features/help_videos/domain/help_target.dart';
import 'package:delegate_app/features/help_videos/domain/help_video.dart';
import 'package:delegate_app/features/help_videos/presentation/help_videos_cubit.dart';
import 'package:delegate_app/features/help_videos/presentation/help_videos_shell.dart';
import 'package:delegate_app/features/help_videos/presentation/widgets/help_video_cards.dart';
import 'package:delegate_app/features/help_videos/presentation/widgets/help_video_player.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// One guide video: the player, the steps in writing, the screen it explains,
/// and the other videos of its topic.
class HelpVideoPage extends StatefulWidget {
  const HelpVideoPage({
    super.key,
    required this.video,
    required this.viewer,
    required this.cubit,
  });

  final HelpVideo video;
  final Delegate viewer;
  final HelpVideosCubit cubit;

  @override
  State<HelpVideoPage> createState() => _HelpVideoPageState();
}

class _HelpVideoPageState extends State<HelpVideoPage> {
  final _player = HelpVideoPlayerController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => widget.cubit.markSeen(widget.video.id),
    );
  }

  void _openScreen(HelpTarget target) {
    _player.pause();
    Navigator.of(context).popUntil((route) => route.isFirst);
    helpTargetRequest.value = target;
  }

  void _openRelated(HelpVideo video) {
    _player.pause();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => HelpVideoPage(
          video: video,
          viewer: widget.viewer,
          cubit: widget.cubit,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final video = widget.video;
    final target = helpTargetFor(video, HelpAudience.of(widget.viewer.role));
    final state = widget.cubit.state;
    final now = DateTime.now();
    final related = [
      for (final v in state.forAudience(video.audience))
        if (v.id != video.id && v.topic == video.topic) v,
    ];
    final screen = MediaQuery.sizeOf(context);
    // A portrait clip takes at most 60% of the height, so the steps under it
    // stay in sight.
    final playerHeight = math.min(
      screen.width / video.aspectRatio,
      screen.height * 0.6,
    );
    return Scaffold(
      appBar: AppBar(title: Text(l10n.helpVideosTitle)),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: playerHeight,
            child: HelpVideoPlayer(video: video, controller: _player),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(TashilSpacing.page),
              children: [
                Text(video.title, style: text.titleLarge),
                if (video.summary.isNotEmpty) ...[
                  const SizedBox(height: TashilSpacing.xs),
                  Text(
                    video.summary,
                    style: text.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
                if (target != null) ...[
                  const SizedBox(height: TashilSpacing.lg),
                  FilledButton.icon(
                    key: const ValueKey('help_video_open_screen'),
                    onPressed: () => _openScreen(target),
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: Text(l10n.helpVideosOpenScreen),
                  ),
                ],
                if (video.steps.isNotEmpty) ...[
                  const SizedBox(height: TashilSpacing.xl),
                  Text(l10n.helpVideosSteps, style: text.titleMedium),
                  const SizedBox(height: TashilSpacing.sm),
                  for (final (i, step) in video.steps.indexed)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        bottom: TashilSpacing.md,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: TashilSpacing.xxl,
                            child: Text(
                              '${i + 1}',
                              style: text.titleSmall?.copyWith(
                                color: scheme.primary,
                              ),
                            ),
                          ),
                          Expanded(child: Text(step, style: text.bodyLarge)),
                        ],
                      ),
                    ),
                ],
                if (related.isNotEmpty) ...[
                  const SizedBox(height: TashilSpacing.lg),
                  Text(l10n.helpVideosRelated, style: text.titleMedium),
                  const SizedBox(height: TashilSpacing.sm),
                  for (final v in related)
                    HelpVideoTile(
                      video: v,
                      isNew: v.isNew(now, state.seen),
                      onTap: () => _openRelated(v),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
