import 'dart:async';
import 'dart:ui' show SemanticsRole;

import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// M3 Expressive **loading indicator**
/// (m3.material.io/components/loading-indicator/guidelines).
///
/// A thin wrapper over the official `LoadingIndicator` /
/// `LoadingIndicator.contained` from material_ui 1.14 (TAS-1089). The shapes,
/// morph, spin, colours and container come from Flutter; this wrapper only
/// adds what the official widget leaves to the app:
/// * a size in dp (24 to 240, M3), passed as tight constraints;
/// * reduced motion: the system "remove animations" setting stops the
///   animation (a still shape), which the official widget does not check;
/// * a translated screen-reader label, announced as a live region.
///
/// When to use (from the guidelines):
/// * under 200ms: show nothing (see [DelayedLoadingIndicator]);
/// * 200ms to 5s: this;
/// * longer, or when progress is known: a progress indicator.
///
/// [contained] puts it on a `primaryContainer` shape, for use on top of
/// content (pull to refresh, over images).
class TashilLoadingIndicator extends StatelessWidget {
  const TashilLoadingIndicator({
    super.key,
    this.size = 48,
    this.contained = false,
    this.semanticsLabel,
  }) : assert(size >= 24 && size <= 240);

  /// Container size, 24 to 240dp (M3). The shape is 38/48 of it.
  final double size;
  final bool contained;

  /// Screen-reader label; defaults to the app's translated "loading".
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final label =
        semanticsLabel ??
        AppLocalizations.of(context)?.loading ??
        'جاري التحميل...';
    final constraints = BoxConstraints.tightFor(width: size, height: size);
    final indicator = contained
        ? LoadingIndicator.contained(
            constraints: constraints,
            semanticsLabel: label,
          )
        : LoadingIndicator(constraints: constraints, semanticsLabel: label);
    // One node that carries the label, the spinner role and the live
    // region, so TalkBack / VoiceOver announce it when it appears (the
    // official widget's own node has no live region).
    return Semantics(
      container: true,
      liveRegion: true,
      label: label,
      role: SemanticsRole.loadingSpinner,
      child: ExcludeSemantics(
        child: TickerMode(enabled: !reduceMotion, child: indicator),
      ),
    );
  }
}

/// Shows nothing for the first [delay] (200ms, M3: "under 200ms, no
/// indicator"), then a [TashilLoadingIndicator]. Use it for any wait whose length
/// is unknown, so quick loads don't flash an indicator.
class DelayedLoadingIndicator extends StatefulWidget {
  const DelayedLoadingIndicator({
    super.key,
    this.delay = const Duration(milliseconds: 200),
    this.size = 48,
    this.contained = false,
  });

  final Duration delay;
  final double size;
  final bool contained;

  @override
  State<DelayedLoadingIndicator> createState() =>
      _DelayedLoadingIndicatorState();
}

class _DelayedLoadingIndicatorState extends State<DelayedLoadingIndicator> {
  late final Timer _timer = Timer(
    widget.delay,
    () => setState(() => _visible = true),
  );
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _visible
      ? TashilLoadingIndicator(size: widget.size, contained: widget.contained)
      : SizedBox.square(dimension: widget.size);
}
