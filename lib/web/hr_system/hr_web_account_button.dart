import 'package:delegate_app/features/auth/domain/invite_signup.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:delegate_app/core/cubit/theme_cubit.dart';

import 'package:delegate_app/core/widgets/app_avatar.dart';
import 'package:delegate_app/core/widgets/app_logout_modal.dart';
import 'package:delegate_app/core/widgets/universal_app_header.dart';
import 'package:delegate_app/features/hr/presentation/hr_account_pages.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/profile/presentation/pages/user_profile_screen.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/web/hr_system/hr_western_digits.dart';
import 'package:delegate_app/features/hr/presentation/hr_design_tokens.dart';

/// Header account control for the web HR shell.
///
/// Wide bars show the name with the role chip under it, beside the avatar.
/// Narrow bars keep the avatar and put the name on the tooltip. The tap
/// opens a compact profile panel instead of the sidebar's navigation menu.
class HrWebAccountButton extends StatelessWidget {
  final Delegate delegate;
  final bool showName;

  /// Opens «الملف الشخصي». The HR shell passes its own handler so the page
  /// opens inside the content area (TAS-157). When null, the page opens as
  /// an inner page if a shell host is above, else full screen as before.
  final VoidCallback? onOpenProfile;

  const HrWebAccountButton({
    super.key,
    required this.delegate,
    required this.showName,
    this.onOpenProfile,
  });

  /// The person's name, or '' when the profile has none.
  String get _name {
    final full = delegate.fullName.trim();
    if (full.isNotEmpty) return full;
    return delegate.firstName.trim();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isLight = cs.brightness == Brightness.light;
    final l10n = AppLocalizations.of(context)!;
    final hasName = _name.isNotEmpty;
    final name = hasName ? _name : l10n.defaultUserName;
    final role = UniversalAppHeader.roleLabelFor(
      delegate.role,
      position: delegate.position,
    );
    final email = shownEmail(delegate.email);
    final phone = delegate.phoneNumber.trim();

    final isSupervisor = delegate.role == UserRole.admin;
    final textTheme = Theme.of(context).textTheme;
    final chip = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showName) ...[
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 148),
                child: Text(
                  name,
                  key: const ValueKey('hr_web_header_name'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Container(
                key: const ValueKey('hr_web_header_role_chip'),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: cs.secondaryContainer,
                  borderRadius: BorderRadius.circular(HrRadius.chip),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isSupervisor
                          ? Icons.supervisor_account_rounded
                          : Icons.badge_rounded,
                      size: 14,
                      color: cs.onSecondaryContainer,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isSupervisor ? l10n.companySupervisor : l10n.roleHr,
                      style: textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: cs.onSecondaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: 8),
        ],
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: cs.primary.withValues(alpha: 0.4),
              width: 1.5,
            ),
          ),
          child: AppAvatar(
            imageUrl: delegate.personalPhotoUrl,
            fallbackText: hasName ? name : 'H',
            radius: 16,
          ),
        ),
      ],
    );

    return MenuAnchor(
      // The overlay clamps flush to the window, so the anchor shell is
      // transparent and the visible surface sits 8dp inside it.
      reservedPadding: const EdgeInsets.all(8),
      style: const MenuStyle(
        backgroundColor: WidgetStatePropertyAll(Colors.transparent),
        surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
        shadowColor: WidgetStatePropertyAll(Colors.transparent),
        elevation: WidgetStatePropertyAll(0),
        side: WidgetStatePropertyAll(BorderSide.none),
        padding: WidgetStatePropertyAll(EdgeInsets.zero),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(side: BorderSide.none),
        ),
      ),
      alignmentOffset: const Offset(0, 8),
      menuChildren: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Container(
            key: const ValueKey('hr_web_profile_panel'),
            width: 300,
            decoration: BoxDecoration(
              color: cs.surfaceContainer,
              borderRadius: BorderRadius.circular(HrRadius.card),
              // In light mode the panel sits on a near-white page, so it gets
              // a hairline outline and the M3 level-3 key + ambient shadows
              // (TAS-141). Dark mode keeps the soft level-2 lift.
              border: isLight ? Border.all(color: cs.outlineVariant) : null,
              boxShadow: isLight
                  ? [
                      BoxShadow(
                        color: cs.shadow.withValues(alpha: 0.30),
                        blurRadius: 3,
                        offset: const Offset(0, 1),
                      ),
                      BoxShadow(
                        color: cs.shadow.withValues(alpha: 0.15),
                        blurRadius: 16,
                        spreadRadius: 2,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : [
                      BoxShadow(
                        color: cs.shadow.withValues(alpha: 0.16),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(HrRadius.card),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            AppAvatar(
                              imageUrl: delegate.personalPhotoUrl,
                              fallbackText: hasName ? name : 'H',
                              radius: 22,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: HrFont.titleMedium,
                                      fontWeight: FontWeight.w700,
                                      color: cs.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: cs.secondaryContainer,
                                      borderRadius: BorderRadius.circular(
                                        HrRadius.chip,
                                      ),
                                    ),
                                    child: Text(
                                      role,
                                      style: TextStyle(
                                        fontSize: HrFont.labelMedium,
                                        fontWeight: FontWeight.w700,
                                        color: cs.onSecondaryContainer,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _ContactRow(
                          icon: Icons.mail_outline_rounded,
                          text: email.isEmpty ? '—' : email,
                        ),
                        if (phone.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          _ContactRow(
                            key: const ValueKey('hr_web_profile_phone'),
                            icon: Icons.smartphone_rounded,
                            text: hrWesternDigits(phone),
                            textDirection: TextDirection.ltr,
                          ),
                        ],
                      ],
                    ),
                  ),
                  Divider(
                    height: 1,
                    color: cs.outlineVariant.withValues(alpha: 0.5),
                  ),
                  MenuItemButton(
                    key: const ValueKey('hr_web_profile_open'),
                    leadingIcon: Icon(Icons.person_rounded, color: cs.primary),
                    onPressed:
                        onOpenProfile ??
                        () => HrAccountPages.openProfile(context, delegate),
                    child: Text(l10n.profile),
                  ),
                  MenuItemButton(
                    key: const ValueKey('hr_web_profile_password'),
                    leadingIcon: Icon(
                      Icons.lock_reset_rounded,
                      color: cs.primary,
                    ),
                    onPressed: () {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (context.mounted) {
                          showUserChangePasswordSheet(
                            context,
                            delegate: delegate,
                          );
                        }
                      });
                    },
                    child: Text(l10n.changePassword),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: HrThemeModeChooser(),
                  ),
                  Divider(
                    height: 1,
                    color: cs.outlineVariant.withValues(alpha: 0.5),
                  ),
                  MenuItemButton(
                    key: const ValueKey('hr_web_profile_logout'),
                    leadingIcon: Icon(
                      Icons.logout_rounded,
                      color: cs.onSurfaceVariant,
                    ),
                    style: ButtonStyle(
                      foregroundColor: WidgetStatePropertyAll(cs.onSurface),
                      iconColor: WidgetStatePropertyAll(cs.onSurfaceVariant),
                    ),
                    onPressed: () {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (context.mounted) {
                          AppLogoutModal.show(context, delegate: delegate);
                        }
                      });
                    },
                    child: Text(l10n.logout),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
      builder: (context, controller, child) {
        return Tooltip(
          message: showName ? l10n.profile : name,
          child: Semantics(
            button: true,
            label: name,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                key: const ValueKey('hr_web_header_account'),
                focusColor: cs.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(HrRadius.pill),
                onTap: () {
                  if (controller.isOpen) {
                    controller.close();
                  } else {
                    controller.open();
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  child: child,
                ),
              ),
            ),
          ),
        );
      },
      child: chip,
    );
  }
}

class _ContactRow extends StatelessWidget {
  final IconData icon;
  final String text;
  final TextDirection? textDirection;

  const _ContactRow({
    super.key,
    required this.icon,
    required this.text,
    this.textDirection,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ltr = textDirection == TextDirection.ltr;
    return Row(
      children: [
        Icon(icon, size: 18, color: cs.onSurfaceVariant),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textDirection: textDirection,
            locale: ltr ? const Locale('en') : null,
            style: TextStyle(fontSize: HrFont.body, color: cs.onSurface),
          ),
        ),
      ],
    );
  }
}

/// «المظهر» in the web account menu: system / light / dark (TAS-174).
///
/// Replaces the light/dark toggle the web top bar used to show. Settings
/// keeps its own «المظهر» entry.
class HrThemeModeChooser extends StatelessWidget {
  const HrThemeModeChooser({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Nullable: also pumped without app localizations (tests).
    final l10n = AppLocalizations.of(context);
    return Column(
      key: const ValueKey('hr_web_profile_theme'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l10n?.themeModeTitle ?? 'المظهر',
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        BlocBuilder<ThemeCubit, ThemeState>(
          builder: (context, state) => SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: ThemeMode.system,
                label: Text(l10n?.settingsAuto ?? 'تلقائي'),
                icon: const Icon(Icons.brightness_auto_outlined),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                label: Text(l10n?.themeModeLight ?? 'فاتح'),
                icon: const Icon(Icons.light_mode_outlined),
              ),
              ButtonSegment(
                value: ThemeMode.dark,
                label: Text(l10n?.themeModeDark ?? 'داكن'),
                icon: const Icon(Icons.dark_mode_outlined),
              ),
            ],
            selected: {state.themeMode},
            onSelectionChanged: (modes) =>
                context.read<ThemeCubit>().setThemeMode(modes.first),
          ),
        ),
      ],
    );
  }
}
