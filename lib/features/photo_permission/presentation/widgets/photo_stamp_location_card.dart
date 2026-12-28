import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/services/photo_location_service.dart';
import '../../data/services/photo_watermark.dart';
import '../../domain/entities/photo_geo.dart';

/// TAS-1149: the position that goes on the next photo, before it is taken.
class PhotoStampLocationCard extends StatelessWidget {
  const PhotoStampLocationCard({
    super.key,
    required this.loading,
    required this.geo,
    required this.place,
    required this.onRetry,
  });

  final bool loading;
  final PhotoGeo? geo;
  final PhotoStampPlace? place;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final at = geo;

    final icon = at == null
        ? (loading
              ? Symbols.location_searching_rounded
              : Symbols.location_off_rounded)
        : at.isMocked
        ? Symbols.wrong_location_rounded
        : Symbols.location_on_rounded;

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
            Icon(icon, color: cs.onSurfaceVariant),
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
