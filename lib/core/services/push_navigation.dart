import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/services/crashlytics_service.dart';
import 'package:delegate_app/core/services/push_route.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:delegate_app/features/photo_permission/data/models/photo_permission_model.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// The signed-in user from the AuthBloc in the widget tree (TAS-584).
///
/// AuthBloc is a `registerFactory` in the service locator, so `sl<AuthBloc>()`
/// would build a new bloc in its initial state; the live one is the
/// `BlocProvider` above the router, reachable from the navigator's context.
Delegate? viewerFromContext(BuildContext? context) {
  if (context == null || !context.mounted) return null;
  try {
    final state = context.read<AuthBloc>().state;
    return state is AuthAuthenticated ? state.delegate : null;
  } catch (_) {
    return null;
  }
}

/// Encodes a push's data for a local (foreground) notification payload.
String encodePushPayload(Map<String, dynamic> data) => jsonEncode({
  for (final e in data.entries)
    if (e.value != null) e.key: e.value.toString(),
});

/// Reads a local notification payload: JSON (TAS-584), or the older
/// `type|taskId|organizationId` text still in notifications shown before
/// the update.
Map<String, dynamic>? decodePushPayload(String? payload) {
  if (payload == null || payload.trim().isEmpty) return null;
  final text = payload.trim();
  if (text.startsWith('{')) {
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map) {
        return {for (final e in decoded.entries) e.key.toString(): e.value};
      }
    } catch (_) {}
    return null;
  }
  final parts = text.split('|');
  if (parts.length < 3) return null;
  return {'type': parts[0], 'taskId': parts[1], 'organizationId': parts[2]};
}

/// Reads one photo permission by the ids a push carries.
Future<PhotoPermission?> loadPhotoPermissionForPush(
  Map<String, dynamic> data, {
  FirebaseFirestore? firestore,
}) async {
  final org = pushValue(data, 'organizationId');
  final co = pushValue(data, 'companyId');
  final id = pushValue(data, 'permissionId');
  if (org == null || co == null || id == null) return null;
  try {
    final doc = await (firestore ?? FirebaseFirestore.instance)
        .collection('organizations')
        .doc(org)
        .collection('companies')
        .doc(co)
        .collection('photo_permissions')
        .doc(id)
        .get();
    if (!doc.exists) return null;
    return PhotoPermissionModel.fromFirestore(doc);
  } catch (e) {
    debugPrint('Push: photo permission read failed: $e');
    return null;
  }
}

/// How long a delegate's photo-permission push waits for the permission
/// read before opening the capture screen without a preselected one
/// (TAS-597: the screen loads its own list).
const Duration kPushPermissionReadTimeout = Duration(seconds: 5);

/// Resolves where a tapped push goes: reads the viewer and, for a delegate's
/// photo-permission push, the permission itself, then asks [pushTargetFor].
///
/// TAS-597: when the read takes longer than [readTimeout], the delegate
/// still lands on the capture screen (without a preselected permission)
/// instead of staying on home.
Future<PushTarget?> resolvePushTarget(
  Map<String, dynamic> data, {
  required Delegate? Function() viewer,
  required Future<PhotoPermission?> Function(Map<String, dynamic> data)
  loadPermission,
  DateTime Function()? now,
  Duration readTimeout = kPushPermissionReadTimeout,
}) async {
  final who = viewer();
  PhotoPermission? permission;
  if (pushNeedsPermission(data, who)) {
    try {
      permission = await loadPermission(data).timeout(readTimeout);
    } on TimeoutException {
      debugPrint('Push: photo permission read timed out');
      CrashlyticsService.log('push_permission_read_timeout').ignore();
      return PushTarget(
        '/photo-permissions/delegate',
        extra: DelegateCameraArgs(who!),
        push: true,
        permissionNotLoaded: true,
      );
    }
  }
  return pushTargetFor(
    data,
    viewer: who,
    permission: permission,
    now: (now ?? DateTime.now)(),
  );
}

/// TAS-597: keeps a tapped push from opening late.
///
/// Each tap takes a ticket ([begin]) when the handler starts (not the
/// message's sent time, so an old alert in the tray still opens); its target
/// is dropped when a newer tap started meanwhile, or when resolving took
/// longer than [maxAge]. Two pages on top of each other are avoided by
/// [pushOpenFor], not by a time window. A tap with no route also takes a
/// ticket: the last tap wins (an older one still resolving is dropped).
class PushTapGuard {
  PushTapGuard({
    DateTime Function()? clock,
    this.maxAge = const Duration(seconds: 10),
  }) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final Duration maxAge;

  int _seq = 0;

  /// Starts a tap; pass the ticket to [shouldOpen] once resolved.
  PushTapTicket begin() => PushTapTicket._(++_seq, _clock());

  /// Whether the resolved target of [ticket] should still be opened.
  bool shouldOpen(PushTapTicket ticket) {
    if (ticket._seq != _seq) return false;
    return _clock().difference(ticket._at) <= maxAge;
  }
}

/// The path of the page on top of [router]. After `push`, the match list's
/// `uri` still reports the base route, so the last match is read instead.
String topPagePath(GoRouter router) {
  final config = router.routerDelegate.currentConfiguration;
  if (config.matches.isEmpty) return config.uri.path;
  return Uri.parse(config.last.matchedLocation).path;
}

/// How a resolved push target is opened (TAS-597).
enum PushOpen { push, replace, none }

/// Decides how [target] opens given the page on top ([topPath]):
/// - another page on top: `push` (back returns to it);
/// - the same page for the same request ([topPermissionId]): nothing;
/// - the same page holding work not sent yet ([topHasUnsentWork]):
///   `push`, so it stays one back away instead of being thrown away;
/// - a capture screen opened outside the router on top
///   ([topIsPagelessCapture]): always `push`;
/// - otherwise the same page is replaced, never stacked twice.
PushOpen pushOpenFor(
  String topPath,
  PushTarget target, {
  String? topPermissionId,
  bool topHasUnsentWork = false,
  bool topIsPagelessCapture = false,
}) {
  // TAS-610: a capture screen opened with Navigator.push sits on the
  // router page under it; replacing that page would close it too.
  if (topIsPagelessCapture) return PushOpen.push;
  if (Uri.parse(target.location).path != topPath) return PushOpen.push;
  final extra = target.extra;
  final targetId = extra is DelegateCameraArgs
      ? extra.initialPermission?.uid
      : Uri.parse(target.location).queryParameters['permissionId'];
  if (targetId != null && targetId == topPermissionId) return PushOpen.none;
  if (topHasUnsentWork) return PushOpen.push;
  return PushOpen.replace;
}

/// One tap's place in [PushTapGuard].
class PushTapTicket {
  PushTapTicket._(this._seq, this._at);
  final int _seq;
  final DateTime _at;
}
