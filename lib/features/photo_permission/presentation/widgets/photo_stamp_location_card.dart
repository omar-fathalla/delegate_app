import 'dart:async';

import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/services/photo_location_service.dart';
import '../../data/services/photo_watermark.dart';
import '../../domain/entities/photo_geo.dart';

/// TAS-1149: the position that goes on the next photo, with the small map
/// the stamp takes its picture from. The map has to be on screen for the
/// maps SDK to draw it, so the person sees exactly what is stamped.
class PhotoStampLocationCard extends StatelessWidget {
  const PhotoStampLocationCard({
    super.key,
    required this.loading,
    required this.geo,
    required this.place,
    required this.onMap,
    required this.onRetry,
    this.mapBuilder,
  });

  final bool loading;
  final PhotoGeo? geo;
  final PhotoStampPlace? place;
  final void Function(PhotoGeo at, Uint8List picture) onMap;
  final VoidCallback onRetry;

  /// Tests draw no real map.
  final Widget Function(PhotoGeo at)? mapBuilder;

  static const double _side = 96;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final at = geo;
    final picture = place?.map;

    final Widget square;
    if (at == null) {
      square = Icon(
        loading
            ? Symbols.location_searching_rounded
            : Symbols.location_off_rounded,
        color: cs.onSurfaceVariant,
      );
    } else if (picture != null) {
      square = Image.memory(picture, fit: BoxFit.cover, gaplessPlayback: true);
    } else if (at.isMocked) {
      square = Icon(Symbols.wrong_location_rounded, color: cs.onSurfaceVariant);
    } else {
      square =
          mapBuilder?.call(at) ??
          _SnapshotMap(
            key: ValueKey((at.latitude, at.longitude)),
            at: at,
            onPicture: (png) => onMap(at, png),
          );
    }

    final String title;
    final String? detail;
    if (at == null) {
      title = loading ? l10n.photoStampLocating : l10n.photoStampNoLocation;
      detail = loading ? null : l10n.photoStampNoLocationHint;
    } else if (at.isMocked) {
      title = l10n.photoStampMocked;
      detail = null;
    } else {
      title = l10n.photoStampReady;
      detail = place?.address ?? Bidi.ltr(PhotoWatermark.formatCoordinates(at));
    }

    return Card.filled(
      key: const Key('capture_location_card'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(TashilSpacing.md),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(TashilRadius.medium),
              child: SizedBox.square(
                dimension: _side,
                child: ColoredBox(
                  color: cs.surfaceContainerHigh,
                  child: square,
                ),
              ),
            ),
            const SizedBox(width: TashilSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: tt.titleSmall),
                  if (detail != null)
                    Text(
                      detail,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                ],
              ),
            ),
            if (at == null && !loading)
              IconButton.filled(
                key: const Key('capture_location_retry'),
                tooltip: l10n.photoStampRetry,
                onPressed: onRetry,
                icon: const Icon(Symbols.refresh_rounded),
              ),
          ],
        ),
      ),
    );
  }
}

/// A still satellite map that hands over one picture of itself once its
/// tiles are drawn. Offline the tiles never come and nothing is handed over.
class _SnapshotMap extends StatefulWidget {
  const _SnapshotMap({super.key, required this.at, required this.onPicture});

  final PhotoGeo at;
  final ValueChanged<Uint8List> onPicture;

  @override
  State<_SnapshotMap> createState() => _SnapshotMapState();
}

class _SnapshotMapState extends State<_SnapshotMap> {
  /// Tries at about 1, 3, 6, 11, 21 and 41 seconds after the map is made.
  static const _waits = [1, 2, 3, 5, 10, 20];

  Future<void> _take(GoogleMapController map) async {
    for (final seconds in _waits) {
      await Future<void>.delayed(Duration(seconds: seconds));
      if (!mounted) return;
      try {
        final png = await map.takeSnapshot();
        if (png != null && !await isBlankMapPicture(png)) {
          if (mounted) widget.onPicture(png);
          return;
        }
      } catch (e) {
        debugPrint('TAS-1149: no map picture yet: ${e.runtimeType}');
      }
    }
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: GoogleMap(
      mapType: MapType.satellite,
      initialCameraPosition: CameraPosition(
        target: LatLng(widget.at.latitude, widget.at.longitude),
        zoom: 17,
      ),
      onMapCreated: (map) => unawaited(_take(map)),
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      myLocationButtonEnabled: false,
      compassEnabled: false,
    ),
  );
}
