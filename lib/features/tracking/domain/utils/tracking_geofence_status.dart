import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

import '../entities/delegate_tracking_session.dart';

/// UI presentation for geofence / presence status on Live Tracking; the
/// title follows the app language (TAS-730).
class TrackingGeofenceStatus {
  const TrackingGeofenceStatus({
    required this.title,
    required this.color,
    required this.backgroundColor,
    required this.icon,
  });

  final String title;
  final Color color;
  final Color backgroundColor;
  final IconData icon;

  static TrackingGeofenceStatus resolve(
    DelegateTrackingSession session,
    ColorScheme colorScheme,
    AppLocalizations l10n,
  ) {
    switch (session.currentStatus) {
      case TrackingStatus.suspended:
        return TrackingGeofenceStatus(
          title: l10n.ltStatusSuspended,
          color: colorScheme.error,
          backgroundColor: colorScheme.errorContainer.withValues(alpha: 0.35),
          icon: Icons.block_rounded,
        );
      case TrackingStatus.forgotSignature:
        return TrackingGeofenceStatus(
          title: l10n.ltStatusForgotSignature,
          color: const Color(0xFFB8860B),
          backgroundColor: const Color(0xFFB8860B).withValues(alpha: 0.12),
          icon: Icons.edit_off_rounded,
        );
      case TrackingStatus.checkedOut:
        return TrackingGeofenceStatus(
          title: l10n.ltStatusCheckedOut,
          color: colorScheme.outline,
          backgroundColor: colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.4,
          ),
          icon: Icons.logout_rounded,
        );
      case TrackingStatus.offline:
        return TrackingGeofenceStatus(
          title: l10n.ltStatusOffline,
          color: const Color(0xFF757575),
          backgroundColor: colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.4,
          ),
          icon: Icons.cloud_off_rounded,
        );
      case TrackingStatus.outsideZone:
        if (session.isInGracePeriod) {
          return TrackingGeofenceStatus(
            title: l10n.ltStatusGrace(session.remainingGraceSeconds),
            color: const Color(0xFFC65102),
            backgroundColor: const Color(0xFFC65102).withValues(alpha: 0.1),
            icon: Icons.hourglass_top_rounded,
          );
        }
        final excess = (session.currentDistanceMeters - session.geofenceRadius)
            .toInt();
        return TrackingGeofenceStatus(
          title: l10n.ltStatusOutsideBy(excess),
          color: const Color(0xFFC65102),
          backgroundColor: const Color(0xFFC65102).withValues(alpha: 0.1),
          icon: Icons.warning_amber_rounded,
        );
      case TrackingStatus.insideZone:
        return TrackingGeofenceStatus(
          title: l10n.ltStatusInsideAt(session.currentDistanceMeters.toInt()),
          color: const Color(0xFF2E7D32),
          backgroundColor: const Color(0xFF2E7D32).withValues(alpha: 0.1),
          icon: Icons.check_circle_rounded,
        );
    }
  }
}
