import 'dart:async';

import 'package:delegate_app/features/help_videos/domain/help_target.dart';
import 'package:delegate_app/features/help_videos/presentation/help_videos_cubit.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart' as di;
import 'package:flutter/widgets.dart';

/// Set by the player's «افتح الشاشة» after it returned to the shell.
final ValueNotifier<HelpTarget?> helpTargetRequest = ValueNotifier(null);

/// What the delegate and company supervisor shells share for «شرح التطبيق»:
/// the count behind the red mark, and opening the screen a video explains.
mixin HelpVideosShell<T extends StatefulWidget> on State<T> {
  StreamSubscription<HelpVideosState>? _helpSub;
  int _newHelpVideos = 0;

  /// New videos for this user; 0 without the feature (widget tests).
  int get newHelpVideos => _newHelpVideos;

  void openHelpTarget(HelpTarget target);

  void startHelpVideos(Delegate user) {
    _helpSub?.cancel();
    helpTargetRequest
      ..removeListener(_onTarget)
      ..addListener(_onTarget);
    if (!di.sl.isRegistered<HelpVideosCubit>()) return;
    final cubit = di.sl<HelpVideosCubit>()..start(user, owner: this);
    _newHelpVideos = cubit.state.newCount(DateTime.now());
    _helpSub = cubit.stream.listen((state) {
      final count = state.newCount(DateTime.now());
      if (mounted && count != _newHelpVideos) {
        setState(() => _newHelpVideos = count);
      }
    });
  }

  void stopHelpVideos() {
    _helpSub?.cancel();
    helpTargetRequest.removeListener(_onTarget);
    if (di.sl.isRegistered<HelpVideosCubit>()) {
      di.sl<HelpVideosCubit>().stop(this);
    }
  }

  void _onTarget() {
    final target = helpTargetRequest.value;
    if (target == null || !mounted) return;
    helpTargetRequest.value = null;
    openHelpTarget(target);
  }
}
