import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/features/notifications/presentation/bloc/notification_bloc.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-661: shows the result of a notification delete once, after the bloc
/// knows it (server answer, or the write queued offline), instead of
/// "تم حذف الإشعار" at the moment of the tap.
///
/// * Success: [AppLocalizations.notificationDeleted] /
///   [AppLocalizations.allNotificationsDeleted], unless [showSuccess] is
///   false (the HR web side sheet already showed it with «تراجع»).
/// * Failure: [AppLocalizations.notificationDeleteFailed] /
///   [AppLocalizations.allNotificationsDeleteFailed]; the bloc has already
///   put the card back.
///
/// TAS-825: it also shows a «تعليم الكل كمقروء» failure once
/// ([AppLocalizations.markAllReadFailed]); the bloc has already put the
/// unread list back. Both the page and the HR web side sheet use it.
///
/// The snackbar goes to the nearest [ScaffoldMessenger] above this widget.
class NotificationDeleteResultListener extends StatelessWidget {
  final Widget child;
  final bool showSuccess;

  const NotificationDeleteResultListener({
    super.key,
    required this.child,
    this.showSuccess = true,
  });

  @override
  Widget build(BuildContext context) {
    return BlocListener<NotificationBloc, NotificationState>(
      listenWhen: (previous, current) {
        if (current is! NotificationLoaded ||
            current.markAllReadFailureId == null) {
          return false;
        }
        return previous is! NotificationLoaded ||
            previous.markAllReadFailureId != current.markAllReadFailureId;
      },
      listener: (context, state) {
        final id = (state as NotificationLoaded).markAllReadFailureId!;
        context.read<NotificationBloc>().add(
          NotificationMarkAllReadFailureShown(id),
        );
        showTashilSnackBar(context, AppLocalizations.of(context)!.markAllReadFailed);
      },
      child: _deleteListener(),
    );
  }

  Widget _deleteListener() {
    return BlocListener<NotificationBloc, NotificationState>(
      listenWhen: (previous, current) {
        if (current is! NotificationLoaded || current.deleteResult == null) {
          return false;
        }
        return previous is! NotificationLoaded ||
            previous.deleteResult != current.deleteResult;
      },
      listener: (context, state) {
        final result = (state as NotificationLoaded).deleteResult!;
        context.read<NotificationBloc>().add(
          NotificationDeleteResultShown(result.id),
        );
        if (result.succeeded && !showSuccess) return;
        final l10n = AppLocalizations.of(context)!;
        final single = result.kind == NotificationDeleteKind.single;
        final message = result.succeeded
            ? (single ? l10n.notificationDeleted : l10n.allNotificationsDeleted)
            : (single
                  ? l10n.notificationDeleteFailed
                  : l10n.allNotificationsDeleteFailed);
        showTashilSnackBar(context, message);
      },
      child: child,
    );
  }
}
