import 'package:equatable/equatable.dart';

/// TAS-841: what a successful offline-queue sync did. [sent] is how many
/// saved actions the server took; [offline] is true only when nothing was
/// queued and the phone had no network, so the tab must not say «تمت
/// المزامنة» under the «أنت غير متصل» banner (the banner says it all).
class AttendanceSyncOutcome extends Equatable {
  const AttendanceSyncOutcome({this.sent = 0, this.offline = false});

  /// Nothing queued, online (or no user to sync for).
  static const nothing = AttendanceSyncOutcome();

  final int sent;
  final bool offline;

  @override
  List<Object?> get props => [sent, offline];
}
