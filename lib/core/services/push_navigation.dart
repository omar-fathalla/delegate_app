import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/services/push_route.dart';
import 'package:delegate_app/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:delegate_app/features/photo_permission/data/models/photo_permission_model.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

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

/// Resolves where a tapped push goes: reads the viewer and, for a delegate's
/// photo-permission push, the permission itself, then asks [pushTargetFor].
Future<PushTarget?> resolvePushTarget(
  Map<String, dynamic> data, {
  required Delegate? Function() viewer,
  required Future<PhotoPermission?> Function(Map<String, dynamic> data)
  loadPermission,
  DateTime Function()? now,
}) async {
  final who = viewer();
  final permission = pushNeedsPermission(data, who)
      ? await loadPermission(data)
      : null;
  return pushTargetFor(
    data,
    viewer: who,
    permission: permission,
    now: (now ?? DateTime.now)(),
  );
}
