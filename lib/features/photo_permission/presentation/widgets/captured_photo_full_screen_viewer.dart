import 'dart:io';

import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/design/tokens.dart';

/// What the user chose in [CapturedPhotoFullScreenViewer].
enum CapturedPhotoViewerAction { retake, delete }

/// TAS-302: shows one captured (stamped) photo on the whole screen, uncropped,
/// so the delegate can check the branch and date strip before sending.
///
/// Pops with [CapturedPhotoViewerAction.retake] or
/// [CapturedPhotoViewerAction.delete], or `null` when closed.
class CapturedPhotoFullScreenViewer extends StatelessWidget {
  final File photo;
  final int photoNumber;

  const CapturedPhotoFullScreenViewer({
    super.key,
    required this.photo,
    required this.photoNumber,
  });

  static Future<CapturedPhotoViewerAction?> open(
    BuildContext context, {
    required File photo,
    required int photoNumber,
  }) {
    return Navigator.of(context).push<CapturedPhotoViewerAction>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => CapturedPhotoFullScreenViewer(
          photo: photo,
          photoNumber: photoNumber,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // A photo viewer is dark in both themes: the dark theme's roles over the
    // photo (F-01, same as TAS-352), not Colors.black / white / red.
    final base = Theme.of(context);
    final dark = base.brightness == Brightness.dark ? base : _darkTheme;
    return Theme(
      data: dark,
      child: Builder(builder: (context) => _buildViewer(context, l10n)),
    );
  }

  static final ThemeData _darkTheme = AppTheme.darkTheme();

  Widget _buildViewer(BuildContext context, AppLocalizations l10n) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.scrim,
      appBar: AppBar(
        backgroundColor: scheme.scrim,
        foregroundColor: scheme.onSurface,
        title: Text(l10n.photoNumber(photoNumber)),
        leading: IconButton(
          key: const ValueKey('captured_photo_viewer_close'),
          icon: const Icon(Icons.close_rounded),
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: InteractiveViewer(
                maxScale: 4,
                child: Center(
                  child: Image.file(
                    photo,
                    key: const ValueKey('captured_photo_viewer_image'),
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                TashilSpacing.lg,
                TashilSpacing.sm,
                TashilSpacing.lg,
                TashilSpacing.md,
              ),
              child: Row(
                children: [
                  TextButton.icon(
                    key: const ValueKey('captured_photo_viewer_retake'),
                    onPressed: () => Navigator.of(
                      context,
                    ).pop(CapturedPhotoViewerAction.retake),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(l10n.retakePhoto),
                    style: TextButton.styleFrom(
                      foregroundColor: scheme.onSurface,
                    ),
                  ),
                  const Spacer(),
                  IconButton.filled(
                    key: const ValueKey('captured_photo_viewer_delete'),
                    onPressed: () => Navigator.of(
                      context,
                    ).pop(CapturedPhotoViewerAction.delete),
                    icon: const Icon(Icons.delete_outline_rounded, size: 20),
                    tooltip: l10n.deletePhoto,
                    style: IconButton.styleFrom(
                      backgroundColor: scheme.error,
                      foregroundColor: scheme.onError,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
