import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/desktop_page.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/widgets/m3/m3_expressive.dart';
import 'package:delegate_app/core/network/connectivity_status.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/notifications/domain/entities/notification_entity.dart';
import 'package:delegate_app/features/notifications/presentation/bloc/notification_bloc.dart';
import 'package:delegate_app/features/notifications/presentation/widgets/notification_delete_result_listener.dart';
import 'package:delegate_app/features/notifications/presentation/widgets/notification_list_item.dart';
import 'package:delegate_app/features/notifications/presentation/pages/send_notification_screen.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

class NotificationsPage extends StatelessWidget {
  final Delegate delegate;

  /// Inside the desktop shell (TAS-1162): no app bar of its own; the title is
  /// the shell's and the actions are on a toolbar over the list.
  final bool desktop;

  /// Desktop only: the unread count of this list whenever it changes, for the
  /// bell that stays on screen beside the page (TAS-1166).
  final ValueChanged<int>? onUnreadCount;

  const NotificationsPage({
    super.key,
    required this.delegate,
    this.desktop = false,
    this.onUnreadCount,
  });

  void _load(BuildContext context) => context.read<NotificationBloc>().add(
    LoadNotifications(
      delegateUid: delegate.uid,
      organizationId: delegate.organizationUID,
      phoneNumber: delegate.phoneNumber,
      userRole: delegate.role.name,
      accountCreatedAt: delegate.createdAt,
    ),
  );

  void _markAllRead(BuildContext context, NotificationLoaded state) =>
      context.read<NotificationBloc>().add(
        MarkAllAsRead(
          delegateUid: delegate.uid,
          organizationId: delegate.organizationUID,
          phoneNumber: delegate.phoneNumber,
          notificationIds: [
            for (final n in state.notifications)
              if (!n.isRead) n.id,
          ],
        ),
      );

  Widget _buildDesktop(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return DesktopContent(
      maxWidth: DesktopContent.readingWidth,
      builder: (context, margin, _) =>
          BlocBuilder<NotificationBloc, NotificationState>(
            builder: (context, state) {
              if (state is NotificationLoading) {
                return const Center(child: M3DelayedLoading());
              }
              Widget retry({bool offline = false}) => FilledButton.tonalIcon(
                onPressed: () async {
                  // Offline: load only once the connection is really back.
                  if (offline && !await ConnectivityStatus.instance.recheck()) {
                    return;
                  }
                  if (context.mounted) _load(context);
                },
                icon: const Icon(Icons.refresh_rounded),
                label: Text(l10n.retry),
              );
              if (state is NotificationError) {
                return Center(
                  child: EmptyState(
                    icon: Icons.error_outline_rounded,
                    title: state.message,
                    action: retry(),
                  ),
                );
              }
              if (state is! NotificationLoaded) return const SizedBox.shrink();
              if (state.notifications.isEmpty) {
                final offline = ConnectivityStatus.instance.isOffline.value;
                return Center(
                  child: EmptyState(
                    icon: offline
                        ? Icons.cloud_off_rounded
                        : Icons.notifications_none_rounded,
                    title: offline
                        ? l10n.offlineNotifications
                        : l10n.noNotifications,
                    action: offline ? retry(offline: true) : null,
                  ),
                );
              }
              // The row's card brings its own 16dp side margin.
              final side = margin - TashilSpacing.lg;
              return ListView.builder(
                key: const Key('notifications_desktop_list'),
                padding: EdgeInsetsDirectional.fromSTEB(
                  side,
                  0,
                  side,
                  TashilSpacing.xl,
                ),
                itemCount: state.notifications.length + 1,
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return Padding(
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: TashilSpacing.lg,
                      ),
                      child: DesktopToolbar(
                        leading: [
                          IconButton(
                            key: const Key('notifications_desktop_refresh'),
                            tooltip: l10n.refreshAction,
                            onPressed: () => _load(context),
                            icon: const Icon(Icons.refresh_rounded),
                          ),
                        ],
                        actions: [
                          if (state.unreadCount > 0)
                            TextButton.icon(
                              key: const Key('notifications_mark_all_read'),
                              onPressed: () => _markAllRead(context, state),
                              icon: const Icon(Icons.done_all_rounded),
                              label: Text(l10n.markAllRead),
                            ),
                          TextButton.icon(
                            onPressed: () =>
                                _confirmDeleteAll(context, state.notifications),
                            icon: const Icon(Icons.delete_sweep_rounded),
                            label: Text(l10n.deleteAllNotifications),
                          ),
                        ],
                      ),
                    );
                  }
                  final n = state.notifications[i - 1];
                  return NotificationListItem(
                    key: ValueKey(n.id),
                    notification: n,
                    delegate: delegate,
                    isFirst: i == 1,
                  );
                },
              );
            },
          ),
    );
  }

  // TAS-356 (C-27): kit dialog, text buttons, the confirm says what
  // happens; the result is a text-only snackbar.
  void _confirmDeleteAll(
    BuildContext context,
    List<NotificationEntity> notifications,
  ) {
    final bloc = context.read<NotificationBloc>();
    final l10n = AppLocalizations.of(context)!;

    showTashilDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        key: const Key('deleteAllNotificationsDialog'),
        title: Text(l10n.deleteAllNotifications),
        content: Text(l10n.deleteAllNotificationsConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              final notificationIds = notifications.map((n) => n.id).toList();
              bloc.add(
                DeleteAllNotificationsRequested(
                  delegateUid: delegate.uid,
                  organizationId: delegate.organizationUID,
                  phoneNumber: delegate.phoneNumber,
                  notificationIds: notificationIds,
                ),
              );
              // TAS-661: the result snackbar comes from
              // NotificationDeleteResultListener once the bloc knows it.
            },
            child: Text(l10n.deleteAll),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canSendNotification =
        delegate.role == UserRole.technicalSupport ||
        delegate.role == UserRole.superAdmin;
    final colorScheme = Theme.of(context).colorScheme;

    // TAS-825: no SubscribeToUnreadCount here. The count comes from the
    // list, and a second full fetch could land after «تعليم الكل» and put
    // the old number back.
    return BlocProvider(
      create: (_) => di.sl<NotificationBloc>()
        ..add(
          LoadNotifications(
            delegateUid: delegate.uid,
            organizationId: delegate.organizationUID,
            phoneNumber: delegate.phoneNumber,
            userRole: delegate.role.name,
            accountCreatedAt: delegate.createdAt,
          ),
        ),
      // TAS-661: one place shows the delete result (swipe, ⋮ and «حذف الكل»).
      child: NotificationDeleteResultListener(
        child: desktop
            ? BlocListener<NotificationBloc, NotificationState>(
                listenWhen: (before, now) =>
                    now is NotificationLoaded &&
                    (before is! NotificationLoaded ||
                        before.unreadCount != now.unreadCount),
                listener: (_, state) => onUnreadCount?.call(
                  (state as NotificationLoaded).unreadCount,
                ),
                child: Builder(builder: _buildDesktop),
              )
            : Scaffold(
                backgroundColor: colorScheme.surfaceContainerLowest,
                floatingActionButton: canSendNotification
                    ? FloatingActionButton.extended(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => SendNotificationScreen(
                                senderDelegate: delegate,
                              ),
                            ),
                          );
                        },
                        backgroundColor: colorScheme.primaryContainer,
                        foregroundColor: colorScheme.onPrimaryContainer,
                        icon: const Icon(Icons.send_rounded),
                        label: Text(
                          AppLocalizations.of(context)!.sendNewNotification,
                        ),
                      )
                    : null,
                // TAS-356 (C-21): the app bar takes its colour and scrolled state
                // from the theme, like every inner page.
                appBar: AppBar(
                  title: Text(AppLocalizations.of(context)!.notifications),
                  actions: [
                    BlocBuilder<NotificationBloc, NotificationState>(
                      builder: (context, state) {
                        if (state is NotificationLoaded &&
                            state.notifications.isNotEmpty) {
                          return Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // TAS-621: an icon with a tooltip, not a text button:
                              // the long label left the title «الإش…» on 360dp.
                              // The tooltip keeps the same label for Maestro and
                              // screen readers.
                              if (state.unreadCount > 0)
                                IconButton(
                                  key: const Key('notifications_mark_all_read'),
                                  tooltip: AppLocalizations.of(
                                    context,
                                  )!.markAllRead,
                                  onPressed: () {
                                    context.read<NotificationBloc>().add(
                                      MarkAllAsRead(
                                        delegateUid: delegate.uid,
                                        organizationId:
                                            delegate.organizationUID,
                                        phoneNumber: delegate.phoneNumber,
                                        notificationIds: [
                                          for (final n in state.notifications)
                                            if (!n.isRead) n.id,
                                        ],
                                      ),
                                    );
                                  },
                                  icon: const Icon(Icons.done_all_rounded),
                                ),
                              IconButton(
                                tooltip: AppLocalizations.of(
                                  context,
                                )!.deleteAllNotifications,
                                icon: const Icon(Icons.delete_sweep_rounded),
                                onPressed: () => _confirmDeleteAll(
                                  context,
                                  state.notifications,
                                ),
                              ),
                            ],
                          );
                        }
                        return const SizedBox.shrink();
                      },
                    ),
                  ],
                ),
                body: BlocBuilder<NotificationBloc, NotificationState>(
                  builder: (context, state) {
                    if (state is NotificationLoading) {
                      return const Center(child: M3DelayedLoading());
                    }

                    if (state is NotificationError) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              size: 64,
                              color: Theme.of(context).colorScheme.error,
                            ),
                            const SizedBox(height: TashilSpacing.lg),
                            Text(
                              state.message,
                              style: Theme.of(context).textTheme.bodyLarge,
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      );
                    }

                    if (state is NotificationLoaded) {
                      if (state.notifications.isEmpty &&
                          ConnectivityStatus.instance.isOffline.value) {
                        final cs = Theme.of(context).colorScheme;
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(TashilSpacing.xxl),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.cloud_off_rounded,
                                  size: 64,
                                  color: cs.onSurfaceVariant,
                                ),
                                const SizedBox(height: TashilSpacing.lg),
                                Text(
                                  AppLocalizations.of(
                                    context,
                                  )!.offlineNotifications,
                                  style: Theme.of(context).textTheme.bodyLarge,
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: TashilSpacing.lg),
                                FilledButton.tonal(
                                  onPressed: () async {
                                    final bloc = context
                                        .read<NotificationBloc>();
                                    if (await ConnectivityStatus.instance
                                        .recheck()) {
                                      bloc.add(
                                        LoadNotifications(
                                          delegateUid: delegate.uid,
                                          organizationId:
                                              delegate.organizationUID,
                                          phoneNumber: delegate.phoneNumber,
                                          userRole: delegate.role.name,
                                          accountCreatedAt: delegate.createdAt,
                                        ),
                                      );
                                    }
                                  },
                                  child: Text(
                                    AppLocalizations.of(context)!.retry,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }
                      if (state.notifications.isEmpty) {
                        return Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.notifications_none_rounded,
                                size: 64,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(height: TashilSpacing.lg),
                              Text(
                                AppLocalizations.of(context)!.noNotifications,
                                style: Theme.of(context).textTheme.bodyLarge,
                              ),
                            ],
                          ),
                        );
                      }

                      return RefreshIndicator(
                        onRefresh: () async {
                          context.read<NotificationBloc>().add(
                            LoadNotifications(
                              delegateUid: delegate.uid,
                              organizationId: delegate.organizationUID,
                              phoneNumber: delegate.phoneNumber,
                              userRole: delegate.role.name,
                              accountCreatedAt: delegate.createdAt,
                            ),
                          );
                        },
                        child: ListView.builder(
                          itemCount: state.notifications.length,
                          itemBuilder: (context, index) {
                            final notification = state.notifications[index];
                            return NotificationListItem(
                              notification: notification,
                              delegate: delegate,
                              isFirst: index == 0, // فقط الأول يكون مفتوح
                            );
                          },
                        ),
                      );
                    }

                    return const SizedBox.shrink();
                  },
                ),
              ),
      ),
    );
  }
}
