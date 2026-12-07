import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/features/auth/presentation/go_role_home.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Page for a location no route matches (TAS-359): an old deep link, a
/// mistyped path. Replaces GoRouter's default English error page.
///
/// «Back to home» goes to the signed-in person's role home with the
/// `Delegate` in `extra` ([goRoleHome], TAS-564). Going to `/` re-ran
/// auto-login and sent a session without «remember me» to the login screen.
/// When nobody is signed in it still goes to `/` and the splash decides.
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
                onPressed: () => goRoleHome(context),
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
