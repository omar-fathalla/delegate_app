import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/messages/delegate_messages.dart';
import 'package:delegate_app/core/messages/supervisor_contact_cache.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Shows [message] the same way everywhere (TAS-449): an icon, a two or
/// three word title, two lines at most, and one or two buttons (M3 basic
/// dialog, text buttons, the main action at the end).
///
/// [onRetry] runs after «جرّب تاني» closes the dialog; without it the retry
/// button just closes. [onSignInAgain] likewise for «ادخل تاني».
Future<void> showDelegateMessage(
  BuildContext context,
  DelegateMessage message, {
  String? detail,
  String? problemCode,
  Map<String, String> args = const {},
  bool canRetry = true,
  VoidCallback? onRetry,
  VoidCallback? onSignInAgain,
  Future<void> Function(Uri uri)? launch,
}) {
  final l = AppLocalizations.of(context)!;
  final text = delegateMessageText(
    l,
    message,
    detail: detail,
    problemCode: problemCode,
    args: args,
  );
  // TAS-451 review: where nothing can retry, «جرّب تاني» becomes «تمام».
  final shown = canRetry
      ? text
      : DelegateMessageText(
          title: text.title,
          body: text.body,
          actions: [
            for (final a in text.actions)
              a == DelegateMessageAction.retry ? DelegateMessageAction.ok : a,
          ].toSet().toList(),
        );
  return showTashilDialog<void>(
    context: context,
    builder: (dialogContext) => DelegateMessageDialog(
      text: shown,
      onAction: (action) async {
        Navigator.of(dialogContext).pop();
        await runDelegateMessageAction(
          action,
          supportNumber: l.contactNumber,
          onRetry: onRetry,
          onSignInAgain: onSignInAgain,
          launch: launch,
        );
      },
    ),
  );
}

/// The button work, apart from the dialog so it can be tested.
///
/// «كلّم المشرف» calls the first supervisor number saved from the last
/// session ([SupervisorContactCache]); without one it calls support.
Future<void> runDelegateMessageAction(
  DelegateMessageAction action, {
  required String supportNumber,
  VoidCallback? onRetry,
  VoidCallback? onSignInAgain,
  Future<void> Function(Uri uri)? launch,
  Future<void> Function(DelegateMessageAction action)? openSettings,
}) async {
  final open = launch ?? _launchDialer;
  switch (action) {
    case DelegateMessageAction.retry:
      onRetry?.call();
    case DelegateMessageAction.signInAgain:
      onSignInAgain?.call();
    case DelegateMessageAction.ok:
      break;
    case DelegateMessageAction.contactSupport:
      await open(_tel(supportNumber));
    case DelegateMessageAction.contactSupervisor:
      final phone = await SupervisorContactCache.firstPhone();
      await open(_tel(phone ?? supportNumber));
    case DelegateMessageAction.openLocationSettings:
      await (openSettings ?? _openLocationSettings)(action);
    case DelegateMessageAction.openAppSettings:
      await (openSettings ?? _openAppSettings)(action);
  }
}

Future<void> _openLocationSettings(DelegateMessageAction _) async {
  try {
    await Geolocator.openLocationSettings();
  } catch (_) {}
}

Future<void> _openAppSettings(DelegateMessageAction _) async {
  try {
    await Geolocator.openAppSettings();
  } catch (_) {}
}

Uri _tel(String phone) =>
    Uri.parse('tel:${phone.replaceAll(RegExp(r'[^\d+]'), '')}');

Future<void> _launchDialer(Uri uri) async {
  try {
    await launchUrl(uri);
  } catch (_) {}
}

class DelegateMessageDialog extends StatelessWidget {
  const DelegateMessageDialog({
    super.key,
    required this.text,
    required this.onAction,
  });

  final DelegateMessageText text;
  final ValueChanged<DelegateMessageAction> onAction;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    String label(DelegateMessageAction a) => switch (a) {
      DelegateMessageAction.retry => l.delegateMsgActionRetry,
      DelegateMessageAction.contactSupervisor =>
        l.delegateMsgActionContactSupervisor,
      DelegateMessageAction.contactSupport => l.delegateMsgActionContactSupport,
      DelegateMessageAction.signInAgain => l.delegateMsgActionSignInAgain,
      DelegateMessageAction.ok => l.delegateMsgActionOk,
      DelegateMessageAction.openLocationSettings =>
        l.delegateMsgActionOpenSettings,
      DelegateMessageAction.openAppSettings => l.delegateMsgActionOpenSettings,
    };
    return AlertDialog(
      key: const Key('delegate_message'),
      icon: Icon(Icons.info_outline_rounded, color: scheme.secondary),
      title: Text(text.title),
      content: Text(text.body),
      actions: [
        for (final a in text.actions)
          TextButton(
            key: Key('delegate_message_${a.name}'),
            onPressed: () => onAction(a),
            child: Text(label(a)),
          ),
      ],
    );
  }
}
