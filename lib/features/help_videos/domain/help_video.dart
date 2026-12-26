import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:equatable/equatable.dart';

/// Who a guide video of «شرح التطبيق» is for (TAS-1106).
enum HelpAudience {
  delegate,
  supervisor;

  static HelpAudience? parse(Object? raw) => switch (raw) {
    'delegate' => HelpAudience.delegate,
    'supervisor' => HelpAudience.supervisor,
    _ => null,
  };

  /// The signed-in user's own audience; null for roles without the page.
  static HelpAudience? of(UserRole role) => switch (role) {
    UserRole.delegate => HelpAudience.delegate,
    UserRole.admin => HelpAudience.supervisor,
    _ => null,
  };

  /// FCM topic for «new guide video». Only app versions that have the page
  /// subscribe, so an older version never gets a push it cannot open.
  String get topic => 'help_videos_$name';
}

/// One guide video, an entry of `system_config/help_videos`.
///
/// The file is never in the app: [youtubeId] or [videoUrl] says where it is.
class HelpVideo extends Equatable {
  const HelpVideo({
    required this.id,
    required this.title,
    required this.topic,
    required this.audience,
    this.youtubeId,
    this.videoUrl,
    this.summary = '',
    this.icon = '',
    this.steps = const [],
    this.duration,
    this.aspectRatio = 9 / 16,
    this.targetScreen,
    this.publishedAt,
    this.newUntil,
    this.order = 0,
  });

  final String id;
  final String title;
  final String topic;
  final HelpAudience audience;
  final String? youtubeId;
  final Uri? videoUrl;
  final String summary;

  /// Key of the topic's icon (`help_video_icons.dart`).
  final String icon;
  final List<String> steps;
  final Duration? duration;

  /// Width / height.
  final double aspectRatio;

  /// Key of the screen the video explains (`help_target.dart`).
  final String? targetScreen;
  final DateTime? publishedAt;
  final DateTime? newUntil;
  final int order;

  /// How long a video counts as new when `newUntil` is not set.
  static const newFor = Duration(days: 14);

  bool isNew(DateTime now, Set<String> seen) {
    final until = newUntil ?? publishedAt?.add(newFor);
    return until != null && now.isBefore(until) && !seen.contains(id);
  }

  /// The published, playable videos of the document, in display order. An
  /// entry that is a draft or is malformed is skipped, never thrown.
  static List<HelpVideo> listFrom(Map<String, dynamic>? data) {
    final raw = data?['videos'];
    if (raw is! List) return const [];
    final ids = <String>{};
    final videos = [
      for (final e in raw)
        if (e is Map)
          if (_parse(e) case final v? when ids.add(v.id)) v,
    ];
    final indexed = videos.indexed.toList()
      ..sort((a, b) {
        final byOrder = a.$2.order.compareTo(b.$2.order);
        return byOrder != 0 ? byOrder : a.$1.compareTo(b.$1);
      });
    return [for (final e in indexed) e.$2];
  }

  static HelpVideo? _parse(Map<dynamic, dynamic> m) {
    if (m['status'] != 'published') return null;
    final id = _text(m['id']);
    final title = _text(m['title']);
    final audience = HelpAudience.parse(m['audience']);
    final youtubeId = youtubeIdFrom(_text(m['youtubeId']));
    final videoUrl = hostedVideoUrl(_text(m['videoUrl']));
    if (id.isEmpty || title.isEmpty || audience == null) return null;
    if (youtubeId == null && videoUrl == null) return null;
    final seconds = m['durationSec'];
    final ratio = m['ratio'];
    final order = m['order'];
    final steps = m['steps'];
    final target = _text(m['targetScreen']);
    return HelpVideo(
      id: id,
      title: title,
      topic: _text(m['topic']),
      audience: audience,
      youtubeId: youtubeId,
      videoUrl: videoUrl,
      summary: _text(m['summary']),
      icon: _text(m['icon']),
      steps: steps is List
          ? [
              for (final s in steps)
                if (_text(s).isNotEmpty) _text(s),
            ]
          : const [],
      duration: seconds is num && seconds > 0
          ? Duration(seconds: seconds.round())
          : null,
      aspectRatio: ratio is num && ratio >= 0.4 && ratio <= 2.5
          ? ratio.toDouble()
          : 9 / 16,
      targetScreen: target.isEmpty ? null : target,
      publishedAt: _date(m['publishedAt']),
      newUntil: _date(m['newUntil']),
      order: order is num ? order.toInt() : 0,
    );
  }

  static String _text(Object? v) => v is String ? v.trim() : '';
  static DateTime? _date(Object? v) => v is Timestamp ? v.toDate() : null;

  @override
  List<Object?> get props => [
    id,
    title,
    topic,
    audience,
    youtubeId,
    videoUrl,
    summary,
    icon,
    steps,
    duration,
    aspectRatio,
    targetScreen,
    publishedAt,
    newUntil,
    order,
  ];
}

final _youtubeId = RegExp(r'^[A-Za-z0-9_-]{11}$');

/// The YouTube id in [raw]: the id itself, or a `watch?v=`, `youtu.be/`,
/// `shorts/` or `embed/` link. Null for anything else: only a checked id ever
/// reaches the player page.
String? youtubeIdFrom(String raw) {
  if (_youtubeId.hasMatch(raw)) return raw;
  final uri = Uri.tryParse(raw);
  if (uri == null || uri.scheme != 'https') return null;
  final host = uri.host.replaceFirst(RegExp(r'^(www|m)\.'), '');
  final path = uri.pathSegments;
  final id = switch (host) {
    'youtu.be' => path.firstOrNull,
    'youtube.com' || 'youtube-nocookie.com' => switch (path.firstOrNull) {
      'watch' => uri.queryParameters['v'],
      'shorts' || 'embed' => path.length > 1 ? path[1] : null,
      _ => null,
    },
    _ => null,
  };
  return id != null && _youtubeId.hasMatch(id) ? id : null;
}

/// A direct video file, from our own Firebase Storage only.
Uri? hostedVideoUrl(String raw) {
  final uri = Uri.tryParse(raw);
  if (uri == null || uri.scheme != 'https' || uri.hasPort) return null;
  const hosts = {'firebasestorage.googleapis.com', 'storage.googleapis.com'};
  return hosts.contains(uri.host) ? uri : null;
}
