import 'package:equatable/equatable.dart';

/// TAS-1149: where the phone was when a field photo was taken. Read from the
/// phone's own GPS, so it works without internet. No position is a null
/// [PhotoGeo], never 0,0.
class PhotoGeo extends Equatable {
  const PhotoGeo({
    required this.latitude,
    required this.longitude,
    this.altitude,
    this.accuracy,
    this.isMocked = false,
  });

  final double latitude;
  final double longitude;

  /// Metres; null when the phone did not give one.
  final double? altitude;

  /// Metres (radius of the error circle); null when unknown.
  final double? accuracy;

  /// The phone said the position comes from a mock-location app.
  final bool isMocked;

  /// Good enough to name a place: real, and within [preciseMeters].
  static const double preciseMeters = 100;
  bool get isPrecise =>
      !isMocked && (accuracy ?? double.infinity) <= preciseMeters;

  @override
  List<Object?> get props => [
    latitude,
    longitude,
    altitude,
    accuracy,
    isMocked,
  ];
}
