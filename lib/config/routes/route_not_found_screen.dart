import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Page for a location no route matches (TAS-359): an old deep link, a
/// mistyped path. Replaces GoRouter's default English error page.
///
/// «Back to home» goes to `/` (the splash), not `/home`: `/home` without a
/// `Delegate` in `extra` falls back to the splash anyway, and the splash
/// decides where a signed-in or signed-out person lands.
class RouteNotFoundScreen extends StatelessWidget {
  const RouteNotFoundScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.routeNotFoundTitle)),
      body: Center(
        child: Padding(
          padding: const EdgeInsetsDirectional.all(TashilSpacing.page),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.link_off_rounded,
                size: 48,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: TashilSpacing.md),
              Text(
                l10n.routeNotFoundBody,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: TashilSpacing.lg),
              FilledButton.icon(
                key: const Key('route_not_found_home'),
                onPressed: () => context.go('/'),
                icon: const Icon(Icons.home_rounded),
                label: Text(l10n.backToHome),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
