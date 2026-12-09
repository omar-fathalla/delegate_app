import 'package:equatable/equatable.dart';

class DashboardSummary extends Equatable {
  final int totalDelegates;
  final int checkedInToday;
  /// Delegates not checked in and not on leave (TAS-739).
  final int absentToday;

  /// Delegates on an approved full-day leave today who did not check in
  /// (TAS-739); not part of [absentToday].
  final int onLeaveToday;
  final int totalCompanies;

  const DashboardSummary({
    required this.totalDelegates,
    required this.checkedInToday,
    required this.absentToday,
    this.onLeaveToday = 0,
    this.totalCompanies = 0,
  });

  @override
  List<Object?> get props => [
        totalDelegates,
        checkedInToday,
        absentToday,
        onLeaveToday,
        totalCompanies,
      ];
}
