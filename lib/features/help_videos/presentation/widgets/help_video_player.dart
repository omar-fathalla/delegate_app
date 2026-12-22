import 'dart:async';

import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/widgets/loading_indicator.dart';
import 'package:delegate_app/features/help_videos/domain/help_video.dart';
import 'package:delegate_app/features/help_videos/presentation/widgets/help_video_html.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
// The two platform halves of webview_flutter (already in the lockfile through
// it): inline playback on iOS and fullscreen on Android are only there.
// ignore: depend_on_referenced_packages
import 'package:webview_flutter_android/webview_flutter_android.dart';
// ignore: depend_on_referenced_packages
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

/// Lets the page around the player pause it.
class HelpVideoPlayerController {
  VoidCallback? _pause;
  void pause() => _pause?.call();
}

/// Plays a [HelpVideo] inside the app, in a WebView: YouTube's own player, or
/// the phone's player for a file on Firebase Storage. Nothing is drawn over
/// the player (YouTube's terms).
class HelpVideoPlayer extends StatefulWidget {
  const HelpVideoPlayer({super.key, required this.video, this.controller});

  final HelpVideo video;
  final HelpVideoPlayerController? controller;

  /// Tests: replaces the WebView (there is no platform view in them).
  @visibleForTesting
  static WidgetBuilder? debugBuilder;

  @override
  State<HelpVideoPlayer> createState() => _HelpVideoPlayerState();
}

class _HelpVideoPlayerState extends State<HelpVideoPlayer>
    with WidgetsBindingObserver {
  WebViewController? _web;
  bool _failed = false;

  bool get _usesWebView => !kIsWeb && HelpVideoPlayer.debugBuilder == null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller?._pause = _pause;
    if (_usesWebView) _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _pause();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Another screen over this one (a tapped notification) stops the video;
    // its own fullscreen route does not.
    final current = ModalRoute.isCurrentOf(context) ?? true;
    if (!current && _fullscreen == null) _pause();
  }

  @override
  void dispose() {
    // The WebView outlives the widget until it is collected.
    _pause();
    WidgetsBinding.instance.removeObserver(this);
    widget.controller?._pause = null;
    super.dispose();
  }

  void _pause() => _web?.runJavaScript(helpPlayerPauseJs).ignore();

  void _fail() {
    if (mounted) setState(() => _failed = true);
  }

  Future<void> _load() async {
    try {
      final info = await PackageInfo.fromPlatform();
      final origin = helpPlayerOrigin(info.packageName);
      final web = WebViewController.fromPlatformCreationParams(
        WebViewPlatform.instance is WebKitWebViewPlatform
            ? WebKitWebViewControllerCreationParams(
                allowsInlineMediaPlayback: true,
                mediaTypesRequiringUserAction: const {},
              )
            : const PlatformWebViewControllerCreationParams(),
      );
      await web.setJavaScriptMode(JavaScriptMode.unrestricted);
      await web.addJavaScriptChannel(
        'TashilPlayer',
        onMessageReceived: (_) => _fail(),
      );
      await web.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (!request.isMainFrame ||
                uri != null &&
                    (uri.scheme == 'about' ||
                        uri.scheme == 'data' ||
                        uri.host == Uri.parse(origin).host)) {
              return NavigationDecision.navigate;
            }
            // A link inside YouTube's player leaves the app, it never takes
            // over the player.
            if (uri != null && uri.scheme == 'https') {
              launchUrl(uri, mode: LaunchMode.externalApplication).ignore();
            }
            return NavigationDecision.prevent;
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame ?? false) return _fail();
            if ((error.url ?? '').contains('youtube.com/embed/')) _fail();
          },
        ),
      );
      final platform = web.platform;
      if (platform is AndroidWebViewController) {
        await platform.setMediaPlaybackRequiresUserGesture(false);
        await platform.setCustomWidgetCallbacks(
          onShowCustomWidget: _enterFullscreen,
          onHideCustomWidget: _exitFullscreen,
        );
      }
      if (!mounted) return;
      await web.loadHtmlString(
        helpPlayerHtml(widget.video, origin),
        baseUrl: origin,
      );
      if (!mounted) {
        web.runJavaScript(helpPlayerPauseJs).ignore();
        return;
      }
      setState(() => _web = web);
    } catch (e) {
      debugPrint('help video player: ${e.runtimeType}');
      _fail();
    }
  }

  // Android hands the fullscreen video over as a widget; iOS does its own.
  Route<void>? _fullscreen;

  void _enterFullscreen(Widget child, void Function() onHidden) {
    if (!mounted) return onHidden();
    final route = PageRouteBuilder<void>(
      pageBuilder: (context, _, _) => ColoredBox(
        color: Theme.of(context).colorScheme.scrim,
        child: SizedBox.expand(child: child),
      ),
    );
    _fullscreen = route;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky).ignore();
    Navigator.of(context, rootNavigator: true).push(route).then((_) {
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: SystemUiOverlay.values,
      ).ignore();
      // Closed with the back button: tell the page.
      if (_fullscreen == route) {
        _fullscreen = null;
        onHidden();
      }
    });
  }

  void _exitFullscreen() {
    final route = _fullscreen;
    _fullscreen = null;
    if (route != null && route.isActive) route.navigator?.removeRoute(route);
  }

  void _retry() {
    setState(() {
      _failed = false;
      _web = null;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    if (HelpVideoPlayer.debugBuilder case final builder?) {
      return builder(context);
    }
    if (_failed || kIsWeb) {
      return ColoredBox(
        color: scheme.surfaceContainer,
        child: Center(
          child: SingleChildScrollView(
            child: EmptyState(
              icon: Icons.videocam_off_rounded,
              title: kIsWeb
                  ? l10n.helpVideosNotOnWeb
                  : l10n.helpVideosPlaybackFailed,
              message: kIsWeb ? null : l10n.helpVideosCheckConnection,
              action: kIsWeb
                  ? null
                  : FilledButton.tonal(
                      onPressed: _retry,
                      child: Text(l10n.retry),
                    ),
            ),
          ),
        ),
      );
    }
    final web = _web;
    return ColoredBox(
      color: scheme.scrim,
      child: web == null
          ? const Center(child: DelayedLoadingIndicator())
          : WebViewWidget(controller: web),
    );
  }
}
