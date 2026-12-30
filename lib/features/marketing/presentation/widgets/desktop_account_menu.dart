import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/widgets/app_avatar.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// The account menu at the end of a marketing desktop app bar (TAS-1161):
/// profile, log out, and the settings always last.
class DesktopAccountMenu extends StatelessWidget {
  const DesktopAccountMenu({
    super.key,
    required this.delegate,
    required this.fallbackName,
    required this.onProfile,
    required this.onLogout,
    required this.onSettings,
  });

  final Delegate delegate;

  /// Shown when the account has no name (the role).
  final String fallbackName;
  final VoidCallback onProfile;
  final VoidCallback onLogout;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final fullName = delegate.fullName.trim();
    final name = fullName.isEmpty ? fallbackName : fullName;
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: TashilSpacing.sm,
        end: TashilSpacing.lg,
      ),
      child: MenuAnchor(
        menuChildren: [
          MenuItemButton(
            key: const Key('marketing_account_profile'),
            leadingIcon: const Icon(Icons.person_rounded),
            onPressed: onProfile,
            child: Text(l10n.profile),
          ),
          MenuItemButton(
            key: const Key('marketing_account_logout'),
            leadingIcon: Icon(Icons.logout_rounded, color: scheme.error),
            style: MenuItemButton.styleFrom(foregroundColor: scheme.error),
            onPressed: onLogout,
            child: Text(l10n.logout),
          ),
          const Divider(height: 1),
          MenuItemButton(
            key: const Key('marketing_account_settings'),
            leadingIcon: const Icon(Icons.settings_rounded),
            onPressed: onSettings,
            child: Text(l10n.settings),
          ),
        ],
        builder: (context, controller, _) => IconButton(
          key: const Key('marketing_account_menu'),
          tooltip: name,
          onPressed: () =>
              controller.isOpen ? controller.close() : controller.open(),
          icon: AppAvatar(
            imageUrl: delegate.personalPhotoUrl,
            fallbackText: name,
            radius: 18,
            backgroundColor: scheme.primaryContainer,
            foregroundColor: scheme.onPrimaryContainer,
          ),
        ),
      ),
    );
  }
}
