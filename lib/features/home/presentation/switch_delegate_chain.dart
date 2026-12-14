import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/services/push_route.dart';
import 'package:delegate_app/features/auth/domain/role_home.dart';
import 'package:delegate_app/features/auth/domain/usecases/refresh_cached_delegate.dart';
import 'package:delegate_app/features/home/presentation/chain_auto_switch_session.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// «Chain - company» label of [copy], as the switcher shows it.
String delegateChainLabel(Delegate copy) => copy.companyName.isNotEmpty
    ? '${copy.organizationName} - ${copy.companyName}'
    : copy.organizationName;

/// Switches the app to [copy] (another chain of the same phone) by hand.
///
/// Shared by the chain switcher in `MainScreen` and the task loader
/// (TAS-532). It pauses the automatic chain switch for [copy] (TAS-245: a
/// chain picked by hand wins over location), saves [copy] as the current
/// delegate (which also fills `CurrentSession`), then goes to [copy]'s home.
/// With [openTaskId] it opens that task on top of the new home, with [copy]
/// in `extra`, so «back» lands on the new chain's home.
///
/// The router is taken from [context] before the `await`: `MainScreen` is
/// keyed by chain and is disposed by the switch. When [context] is gone by
/// the time the copy is saved (the page was left), nothing navigates and no
/// snackbar shows, like the switcher did before. [persist] replaces the save
/// (tests); the default is the app's `RefreshCachedDelegate`
/// (TAS-831: a switch never remembers a user who skipped «تذكرني»).
Future<void> switchDelegateChain(
  BuildContext context,
  Delegate copy, {
  String? openTaskId,
  Future<void> Function(Delegate copy)? persist,
}) async {
  final router = GoRouter.of(context);
  final l10n = AppLocalizations.of(context)!;
  ChainAutoSwitchSession.pause(copy.uid);
  if (persist != null) {
    await persist(copy);
  } else {
    await di.sl<RefreshCachedDelegate>()(copy);
  }
  if (!context.mounted) return;
  showTashilSnackBar(context, l10n.switchedToOrg(delegateChainLabel(copy)));
  router.go(homePathForRole(copy.role), extra: copy);
  if (openTaskId != null && openTaskId.isNotEmpty) {
    router.push(
      taskLocation(openTaskId, org: copy.organizationUID),
      extra: copy,
    );
  }
}
