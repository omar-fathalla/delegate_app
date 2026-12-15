import 'package:material_ui/material_ui.dart';

import 'package:delegate_app/core/deferred/deferred_library_loader.dart';
import 'package:delegate_app/core/deferred/reload_flag_store.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/widgets/loading_indicator.dart';
import 'package:delegate_app/core/services/page_reload_stub.dart'
    if (dart.library.js_interop) 'package:delegate_app/core/services/page_reload_web.dart'
    as reloader;
import 'package:delegate_app/l10n/app_localizations.dart';

/// The one failure policy of the app: sessionStorage mark + page reload.
final DeferredLoadFailurePolicy defaultDeferredLoadFailurePolicy =
    DeferredLoadFailurePolicy(
      store: createSessionReloadFlagStore(),
      reload: reloader.reloadPage,
    );

/// Builds [builder] once [loader] finished. Shows a delayed indicator while
/// loading; on failure reloads the page once, then shows the update message.
class DeferredView extends StatefulWidget {
  const DeferredView({
    super.key,
    required this.loader,
    required this.builder,
    this.policy,
  });

  final DeferredLibraryLoader loader;
  final WidgetBuilder builder;

  /// Test hook; defaults to [defaultDeferredLoadFailurePolicy].
  final DeferredLoadFailurePolicy? policy;

  @override
  State<DeferredView> createState() => _DeferredViewState();
}

enum _Phase { loading, ready, reloading, failed, offline }

class _DeferredViewState extends State<DeferredView> {
  late _Phase _phase = widget.loader.isLoaded ? _Phase.ready : _Phase.loading;

  DeferredLoadFailurePolicy get _policy =>
      widget.policy ?? defaultDeferredLoadFailurePolicy;

  @override
  void initState() {
    super.initState();
    if (_phase == _Phase.loading) _load();
  }

  Future<void> _load() async {
    try {
      await widget.loader.ensureLoaded();
      _policy.onSuccess();
      if (mounted) setState(() => _phase = _Phase.ready);
    } catch (_) {
      final action = _policy.onFailure();
      if (mounted) {
        setState(
          () => _phase = switch (action) {
            DeferredFailureAction.reload => _Phase.reloading,
            DeferredFailureAction.showUpdate => _Phase.failed,
            DeferredFailureAction.offline => _Phase.offline,
          },
        );
      }
    }
  }

  void _retry() {
    setState(() => _phase = _Phase.loading);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    switch (_phase) {
      case _Phase.ready:
        return widget.builder(context);
      case _Phase.loading:
      case _Phase.reloading:
        return const Scaffold(body: Center(child: DelayedLoadingIndicator()));
      case _Phase.offline:
        final l10n = AppLocalizations.of(context)!;
        return Scaffold(
          body: Center(
            child: EmptyState(
              icon: Icons.wifi_off_rounded,
              title: l10n.offlineBannerTitle,
              message: l10n.deferredOfflineMessage,
              action: FilledButton(onPressed: _retry, child: Text(l10n.retry)),
            ),
          ),
        );
      case _Phase.failed:
        final l10n = AppLocalizations.of(context)!;
        return Scaffold(
          body: Center(
            child: EmptyState(
              icon: Icons.system_update_alt_rounded,
              title: l10n.deferredUpdateTitle,
              message: l10n.deferredUpdateMessage,
              action: FilledButton(
                onPressed: reloader.reloadPage,
                child: Text(l10n.firestoreReloadButton),
              ),
            ),
          ),
        );
    }
  }
}
