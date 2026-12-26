import 'dart:async';

import 'package:delegate_app/features/help_videos/data/help_videos_repository.dart';
import 'package:delegate_app/features/help_videos/domain/help_video.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

enum HelpVideosStatus { loading, ready, failed }

class HelpVideosState extends Equatable {
  const HelpVideosState({
    this.status = HelpVideosStatus.loading,
    this.videos = const [],
    this.seen = const {},
    this.audience,
  });

  final HelpVideosStatus status;
  final List<HelpVideo> videos;
  final Set<String> seen;

  /// The signed-in user's own audience.
  final HelpAudience? audience;

  List<HelpVideo> forAudience(HelpAudience? a) => [
    for (final v in videos)
      if (v.audience == a) v,
  ];

  /// The red mark: new videos not watched yet. A supervisor also sees the
  /// delegates' videos, so theirs count too.
  int newCount(DateTime now) => audience == HelpAudience.supervisor
      ? HelpAudience.values.fold(0, (n, a) => n + newCountFor(a, now))
      : newCountFor(audience, now);

  /// The part of [newCount] that belongs to one audience.
  int newCountFor(HelpAudience? a, DateTime now) =>
      forAudience(a).where((v) => v.isNew(now, seen)).length;

  HelpVideosState copyWith({
    HelpVideosStatus? status,
    List<HelpVideo>? videos,
    Set<String>? seen,
  }) => HelpVideosState(
    status: status ?? this.status,
    videos: videos ?? this.videos,
    seen: seen ?? this.seen,
    audience: audience,
  );

  @override
  List<Object?> get props => [status, videos, seen, audience];
}

/// «شرح التطبيق» for the signed-in user (TAS-1106). One instance and one
/// listener on one document for the whole session: the menu mark and the page
/// read the same state.
class HelpVideosCubit extends Cubit<HelpVideosState> {
  HelpVideosCubit(this._repository) : super(const HelpVideosState());

  final HelpVideosRepository _repository;
  StreamSubscription<List<HelpVideo>>? _sub;
  String? _uid;

  Object? _owner;

  /// Called by each shell; again for the same user does nothing while the
  /// listener is alive. The latest [owner] ends it with [stop].
  void start(Delegate user, {Object? owner}) {
    if (owner != null) _owner = owner;
    if (_uid == user.uid && _sub != null) return;
    final sameUser = _uid == user.uid;
    _uid = user.uid;
    emit(
      HelpVideosState(
        status: sameUser ? state.status : HelpVideosStatus.loading,
        videos: sameUser ? state.videos : const [],
        seen: _repository.seen(user.uid),
        audience: HelpAudience.of(user.role),
      ),
    );
    _listen();
  }

  /// The shell is gone (logout). No listener may outlive the session:
  /// `FirestoreCacheReset` terminates Firestore at the login screen, which
  /// would leave this one silently dead for the next login. A shell already
  /// replaced by a newer one (chain switch) stops nothing.
  void stop(Object owner) {
    if (!identical(_owner, owner)) return;
    _owner = null;
    _sub?.cancel();
    _sub = null;
  }

  /// After a failure («إعادة المحاولة»).
  void retry() {
    if (state.videos.isEmpty) {
      emit(state.copyWith(status: HelpVideosStatus.loading));
    }
    _listen();
  }

  void _listen() {
    _sub?.cancel();
    _sub = _repository.watch().listen(
      (videos) =>
          emit(state.copyWith(status: HelpVideosStatus.ready, videos: videos)),
      onError: (Object e) {
        debugPrint('help videos: ${e.runtimeType}');
        // «Not read yet» keeps listening: the server's answer follows when
        // the network is back. A refused read (signed out) ends the stream.
        if (e is! HelpVideosUnavailable) {
          _sub?.cancel();
          _sub = null;
        }
        if (state.videos.isEmpty) {
          emit(state.copyWith(status: HelpVideosStatus.failed));
        }
      },
    );
  }

  void markSeen(String videoId) {
    final uid = _uid;
    if (uid == null || state.seen.contains(videoId)) return;
    final seen = {...state.seen, videoId};
    emit(state.copyWith(seen: seen));
    _repository.saveSeen(uid, seen).ignore();
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
