import 'dart:convert';

import 'package:delegate_app/features/help_videos/domain/help_video.dart';

/// Origin of the player page. YouTube checks the embedding app's identity in
/// the `Referer` (`https://` + application id / bundle id) and refuses to play
/// without it.
String helpPlayerOrigin(String packageName) =>
    'https://${packageName.toLowerCase()}';

/// The page inside the player's WebView. Only a checked YouTube id or a
/// Firebase Storage link gets here ([HelpVideo.listFrom]); values are escaped
/// anyway.
String helpPlayerHtml(HelpVideo video, String origin) {
  const attr = HtmlEscape(HtmlEscapeMode.attribute);
  final youtubeId = video.youtubeId;
  final String player;
  if (youtubeId != null) {
    final src = Uri.https('www.youtube.com', '/embed/$youtubeId', {
      'playsinline': '1',
      'rel': '0',
      'enablejsapi': '1',
      'origin': origin,
    });
    player =
        '<iframe src="${attr.convert('$src')}" '
        'referrerpolicy="strict-origin-when-cross-origin" '
        'allow="autoplay; encrypted-media; fullscreen; picture-in-picture" '
        'allowfullscreen></iframe>';
  } else {
    player =
        '<video src="${attr.convert('${video.videoUrl}')}" controls autoplay '
        'playsinline preload="auto" controlslist="nodownload" '
        'onerror="TashilPlayer.postMessage(\'error\')"></video>';
  }
  return '<!DOCTYPE html><html><head><meta charset="utf-8">'
      '<meta name="viewport" content="width=device-width,initial-scale=1">'
      '<meta name="referrer" content="strict-origin-when-cross-origin">'
      '<style>html,body{margin:0;height:100%;background:black;overflow:hidden}'
      'iframe,video{border:0;width:100%;height:100%;display:block}</style>'
      '</head><body>$player</body></html>';
}

/// Pauses either player: used when another screen covers it.
const helpPlayerPauseJs =
    "document.querySelectorAll('video').forEach(v=>v.pause());"
    "document.querySelectorAll('iframe').forEach(f=>f.contentWindow"
    ".postMessage('{\"event\":\"command\",\"func\":\"pauseVideo\","
    "\"args\":\"\"}','*'));";
