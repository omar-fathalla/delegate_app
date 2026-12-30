import 'package:delegate_app/core/widgets/tashil_maestro_dev_semantics.dart';
import 'package:delegate_app/features/notifications/presentation/bloc/notification_bloc.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

/// The notifications bell of the app header (TAS-657): one widget for the
/// delegate and the company supervisor, so the key and the Maestro id are
/// the same on both. M3: the badge sits on the icon, not on the 48dp button
/// corner. TAS-410: a fixed id for Maestro; with unread items the button's
/// text is the badge count, not «الإشعارات».
class HeaderNotificationsButton extends StatelessWidget {
  const HeaderNotificationsButton({
    super.key,
    required this.delegate,
    this.onOpen,
  });

  final Delegate delegate;

  /// Opens the page inside a desktop shell instead of pushing the route
  /// (TAS-1167); completes when it closes. The bell stays beside the open
  /// page, so it gets the bloc to pass a new count to.
  final Future<void> Function(NotificationBloc bloc)? onOpen;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => di.sl<NotificationBloc>()
        ..add(
          SubscribeToUnreadCount(
            delegateUid: delegate.uid,
            organizationId: delegate.organizationUID,
            phoneNumber: delegate.phoneNumber,
            userRole: delegate.role.name,
            accountCreatedAt: delegate.createdAt,
          ),
        ),
      child: BlocBuilder<NotificationBloc, NotificationState>(
        builder: (context, state) {
          final unreadCount = state is NotificationLoaded
              ? state.unreadCount
              : 0;
          return tashilMaestroDevSemantics(
            identifier: 'tashil_notifications_button',
            child: IconButton(
              key: const Key('header_notifications_button'),
              icon: Badge(
                key: const Key('header_notifications_badge'),
                label: Text(unreadCount > 99 ? '99+' : '$unreadCount'),
                isLabelVisible: unreadCount > 0,
                child: const Icon(Symbols.notifications_rounded),
              ),
              tooltip: AppLocalizations.of(context)?.notifications,
              // TAS-825: the count is read once, so read it again when the
              // notifications page closes («تعليم الكل», a read, a delete).
              onPressed: () async {
                final bloc = context.read<NotificationBloc>();
                if (onOpen case final open?) {
                  await open(bloc);
                } else {
                  await context.push('/notifications', extra: delegate);
                }
                if (bloc.isClosed) return;
                bloc.add(
                  SubscribeToUnreadCount(
                    delegateUid: delegate.uid,
                    organizationId: delegate.organizationUID,
                    phoneNumber: delegate.phoneNumber,
                    userRole: delegate.role.name,
                    accountCreatedAt: delegate.createdAt,
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
