import 'dart:async';

import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/button_group.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/widgets/skeleton.dart';
import 'package:delegate_app/features/help_videos/domain/help_video.dart';
import 'package:delegate_app/features/help_videos/presentation/help_videos_cubit.dart';
import 'package:delegate_app/features/help_videos/presentation/pages/help_video_page.dart';
import 'package:delegate_app/features/help_videos/presentation/widgets/help_video_cards.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// `/help-videos`, with `?video=<id>` when a notification opens one video.
String helpVideosLocation({String? videoId}) => Uri(
  path: '/help-videos',
  queryParameters: videoId == null ? null : {'video': videoId},
).toString();

/// «شرح التطبيق» (TAS-1106): what is new first, then the videos by topic. A
/// company supervisor also has the delegates' videos.
class HelpVideosPage extends StatefulWidget {
  const HelpVideosPage({
    super.key,
    required this.viewer,
    required this.cubit,
    this.initialVideoId,
  });

  final Delegate viewer;
  final HelpVideosCubit cubit;

  /// Opened on top of the list once it is known, so «back» lands on the list.
  final String? initialVideoId;

  @override
  State<HelpVideosPage> createState() => _HelpVideosPageState();
}

class _HelpVideosPageState extends State<HelpVideosPage> {
  late HelpAudience _audience =
      HelpAudience.of(widget.viewer.role) ?? HelpAudience.delegate;
  String? _topic;
  late String? _pendingVideo = widget.initialVideoId;
  StreamSubscription<HelpVideosState>? _sub;

  @override
  void initState() {
    super.initState();
    widget.cubit.start(widget.viewer);
    if (_pendingVideo != null) {
      _sub = widget.cubit.stream.listen((_) => _openPending());
      WidgetsBinding.instance.addPostFrameCallback((_) => _openPending());
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _openPending() {
    final id = _pendingVideo;
    if (id == null || !mounted) return;
    for (final v in widget.cubit.state.videos) {
      if (v.id != id) continue;
      _pendingVideo = null;
      _sub?.cancel();
      _open(v);
      return;
    }
  }

  void _open(HelpVideo video) {
    Navigator.of(context).push(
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
    return Scaffold(
      appBar: AppBar(title: Text(l10n.helpVideosTitle)),
      body: BlocBuilder<HelpVideosCubit, HelpVideosState>(
        bloc: widget.cubit,
        builder: (context, state) => ListView(
          padding: const EdgeInsets.all(TashilSpacing.page),
          children: [
            if (widget.viewer.role == UserRole.admin) ...[
              ButtonGroup<HelpAudience>(
                variant: ButtonGroupVariant.connected,
                expand: true,
                selected: {_audience},
                onSelectionChanged: (s) => setState(() {
                  _audience = s.first;
                  _topic = null;
                }),
                items: [
                  ButtonGroupItem(
                    value: HelpAudience.supervisor,
                    label: l10n.helpVideosForSupervisor,
                    badge: state.newCountFor(
                      HelpAudience.supervisor,
                      DateTime.now(),
                    ),
                  ),
                  ButtonGroupItem(
                    value: HelpAudience.delegate,
                    label: l10n.helpVideosForDelegate,
                    badge: state.newCountFor(
                      HelpAudience.delegate,
                      DateTime.now(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: TashilSpacing.lg),
            ],
            SkeletonSwitcher(
              loading:
                  state.status == HelpVideosStatus.loading &&
                  state.forAudience(_audience).isEmpty,
              skeleton: const Column(
                children: [
                  HelpVideoTileSkeleton(),
                  HelpVideoTileSkeleton(),
                  HelpVideoTileSkeleton(),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _content(context, l10n, state),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(
    BuildContext context,
    AppLocalizations l10n,
    HelpVideosState state,
  ) {
    final videos = state.forAudience(_audience);
    if (videos.isEmpty) {
      return switch (state.status) {
        // The skeleton covers it.
        HelpVideosStatus.loading => const [],
        HelpVideosStatus.failed => [
          EmptyState(
            icon: Icons.wifi_off_rounded,
            title: l10n.helpVideosLoadFailed,
            message: l10n.helpVideosCheckConnection,
            action: FilledButton.tonal(
              onPressed: widget.cubit.retry,
              child: Text(l10n.retry),
            ),
          ),
        ],
        HelpVideosStatus.ready => [
          EmptyState(
            icon: Icons.smart_display_outlined,
            title: l10n.helpVideosEmpty,
            message: l10n.helpVideosEmptyBody,
          ),
        ],
      };
    }

    String topicOf(HelpVideo v) =>
        v.topic.isEmpty ? l10n.helpVideosOther : v.topic;
    final topics = <String, List<HelpVideo>>{};
    for (final v in videos) {
      topics.putIfAbsent(topicOf(v), () => []).add(v);
    }
    // A topic that is gone after a refresh falls back to «الكل».
    final topic = topics.containsKey(_topic) ? _topic : null;
    final now = DateTime.now();
    final recent = topic == null
        ? (videos.where((v) => v.isNew(now, const {})).toList()..sort(
            (a, b) => (b.publishedAt ?? now).compareTo(a.publishedAt ?? now),
          ))
        : const <HelpVideo>[];

    return [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          spacing: TashilSpacing.sm,
          children: [
            FilterChip(
              label: Text(l10n.all),
              selected: topic == null,
              onSelected: (_) => setState(() => _topic = null),
            ),
            for (final t in topics.keys)
              FilterChip(
                label: Text(t),
                selected: topic == t,
                onSelected: (on) => setState(() => _topic = on ? t : null),
              ),
          ],
        ),
      ),
      if (recent.isNotEmpty) ...[
        _SectionTitle(l10n.helpVideosNewSection),
        for (final v in recent)
          HelpVideoFeatureCard(
            key: ValueKey('help_video_${v.id}'),
            video: v,
            isNew: v.isNew(now, state.seen),
            onTap: () => _open(v),
          ),
      ],
      for (final MapEntry(key: name, value: list) in topics.entries)
        if (topic == null || topic == name)
          if (list.where((v) => !recent.contains(v)).toList() case final rest
              when rest.isNotEmpty) ...[
            _SectionTitle(name),
            for (final v in rest)
              HelpVideoTile(
                key: ValueKey('help_video_${v.id}'),
                video: v,
                isNew: v.isNew(now, state.seen),
                onTap: () => _open(v),
              ),
          ],
    ];
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(
      top: TashilSpacing.lg,
      bottom: TashilSpacing.sm,
    ),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}
