import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/help_videos/domain/help_video.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Thrown when the list was never read on this phone and there is no network.
class HelpVideosUnavailable implements Exception {
  const HelpVideosUnavailable();
}

/// Reads `system_config/help_videos` and keeps what this phone's user watched.
class HelpVideosRepository {
  HelpVideosRepository({required this.firestore, required this.prefs});

  final FirebaseFirestore firestore;
  final SharedPreferences prefs;

  /// Live list. Firestore's own cache answers first (0 ms, works offline), so
  /// there is no second copy of the list to keep in step.
  Stream<List<HelpVideo>> watch() => firestore
      .collection('system_config')
      .doc('help_videos')
      .snapshots()
      .map((snap) {
        // A missing doc from the cache means «not read yet», not «empty».
        if (!snap.exists && snap.metadata.isFromCache) {
          throw const HelpVideosUnavailable();
        }
        return HelpVideo.listFrom(snap.data());
      });

  static String _key(String uid) => 'help_videos_seen_$uid';

  Set<String> seen(String uid) => {...?prefs.getStringList(_key(uid))};

  Future<void> saveSeen(String uid, Set<String> ids) =>
      prefs.setStringList(_key(uid), ids.toList());
}
