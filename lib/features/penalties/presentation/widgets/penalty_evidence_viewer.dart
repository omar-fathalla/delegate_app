import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/storage/storage_media.dart';
import 'package:delegate_app/core/widgets/storage_resolved_image.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/features/penalties/presentation/widgets/picked_evidence_image.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';
import 'package:url_launcher/url_launcher.dart';

/// ويدجت وخدمة عرض مستندات وإيصالات المخالفات داخل التطبيق دون الخروج منه
class PenaltyEvidenceViewer {
  /// عرض مستندات المخالفة (إيصال أو صورة أو مستند) داخل التطبيق
  static void showEvidence(
    BuildContext context, {
    required PenaltyEntity penalty,
  }) {
    if (penalty.evidenceFiles.isEmpty) {
      showTashilSnackBar(
        context,
        AppLocalizations.of(context)!.noViolationDocs,
      );
      return;
    }

    // إذا كان هناك ملف واحد فقط وهو صورة، افتح عارض الصور مباشرة لراحة المستخدم
    if (penalty.evidenceFiles.length == 1) {
      final file = penalty.evidenceFiles.first;
      if (_isImageFile(file)) {
        showImageLightbox(
          context,
          imageUrl: file.fileUrl,
          title: penalty.title,
          subtitle: penalty.companyName,
          fileName: file.fileName,
        );
        return;
      }
    }

    // إذا كانت هناك ملفات متعددة أو ملف PDF، أظهر نافذة اختيار واستعراض المستندات
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _EvidenceListBottomSheet(penalty: penalty),
    );
  }

  /// عارض الصور التفاعلي المكبر داخل التطبيق (InteractiveViewer Lightbox)
  static void showImageLightbox(
    BuildContext context, {
    required String imageUrl,
    String? title,
    String? subtitle,
    String? fileName,
  }) {
    showDialog<void>(
      context: context,
      barrierColor: _overlay.scrim.withValues(alpha: 0.87),
      builder: (ctx) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: _overlay.scrim.withValues(alpha: 0.8),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(16),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title ??
                                AppLocalizations.of(context)!.violationReceipt,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: _overlay.onSurface,
                                  fontWeight: FontWeight.bold,
                                ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (subtitle != null && subtitle.isNotEmpty)
                            Text(
                              subtitle,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: _overlay.onSurfaceVariant),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        color: _overlay.onSurface,
                      ),
                      tooltip: AppLocalizations.of(context)!.closeAction,
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              // Interactive Image Container
              Flexible(
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(16),
                  ),
                  child: Container(
                    color: _overlay.scrim,
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(context).size.height * 0.7,
                      maxWidth: double.infinity,
                    ),
                    child: InteractiveViewer(
                      minScale: 0.8,
                      maxScale: 5.0,
                      child: StorageResolvedImage(
                        pathOrUrl: imageUrl,
                        builder: (_, resolved) => CachedNetworkImage(
                          imageUrl: resolved,
                          fit: BoxFit.contain,
                          placeholder: (context, url) => Center(
                            child: Padding(
                              padding: EdgeInsets.all(40),
                              child: CircularProgressIndicator(
                                color: _overlay.onSurface,
                              ),
                            ),
                          ),
                          errorWidget: (context, url, error) => Center(
                            child: Padding(
                              padding: const EdgeInsets.all(40),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.broken_image_rounded,
                                    color: _overlay.onSurfaceVariant,
                                    size: 48,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    AppLocalizations.of(
                                      context,
                                    )!.imageLoadFailed,
                                    style: TextStyle(
                                      color: _overlay.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  TextButton.icon(
                                    onPressed: () async {
                                      final uri = Uri.parse(resolved);
                                      if (await canLaunchUrl(uri)) {
                                        await launchUrl(
                                          uri,
                                          mode: LaunchMode.externalApplication,
                                        );
                                      }
                                    },
                                    icon: const Icon(
                                      Icons.open_in_browser_rounded,
                                      size: 16,
                                    ),
                                    label: Text(
                                      AppLocalizations.of(
                                        context,
                                      )!.openInBrowser,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// عارض الصور المحلية أثناء الرفع في شاشة تسجيل المخالفة
  static void showLocalImageLightbox(
    BuildContext context, {
    required XFile file,
  }) {
    final fileName = file.name;
    showDialog<void>(
      context: context,
      barrierColor: _overlay.scrim.withValues(alpha: 0.87),
      builder: (ctx) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: _overlay.scrim.withValues(alpha: 0.8),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(16),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        fileName,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: _overlay.onSurface,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        color: _overlay.onSurface,
                      ),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(16),
                  ),
                  child: Container(
                    color: _overlay.scrim,
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(context).size.height * 0.7,
                      maxWidth: double.infinity,
                    ),
                    child: InteractiveViewer(
                      minScale: 0.8,
                      maxScale: 5.0,
                      child: PickedEvidenceImage(file),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  static bool _isImageFile(EvidenceFile file) {
    if (file.fileType.toUpperCase() == 'IMAGE' ||
        file.fileType.toUpperCase() == 'IMG') {
      return true;
    }
    final name = file.fileName.toLowerCase();
    return name.endsWith('.jpg') ||
        name.endsWith('.jpeg') ||
        name.endsWith('.png') ||
        name.endsWith('.webp') ||
        name.endsWith('.gif') ||
        name.endsWith('.bmp');
  }
}

/// نافذة سفلية تعرض فقاعات وبطاقات المستندات المرفقة للمخالفة
class _EvidenceListBottomSheet extends StatelessWidget {
  final PenaltyEntity penalty;

  const _EvidenceListBottomSheet({required this.penalty});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    // TAS-625: colour, shape and drag handle come from the sheet theme.
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(TashilRadius.medium),
                ),
                child: Icon(
                  Icons.receipt_long_rounded,
                  color: colorScheme.onPrimaryContainer,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocalizations.of(context)!.attachedDocuments,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '${penalty.companyName} - ${penalty.title}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 8),

          // Evidence Grid / List
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.55,
            ),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: penalty.evidenceFiles.length,
              separatorBuilder: (c, i) => const SizedBox(height: 10),
              itemBuilder: (ctx, index) {
                final file = penalty.evidenceFiles[index];
                final isImage = PenaltyEvidenceViewer._isImageFile(file);

                return InkWell(
                  onTap: () {
                    if (isImage) {
                      PenaltyEvidenceViewer.showImageLightbox(
                        context,
                        imageUrl: file.fileUrl,
                        title: penalty.title,
                        subtitle:
                            '${penalty.companyName} (${index + 1}/${penalty.evidenceFiles.length})',
                        fileName: file.fileName,
                      );
                    } else {
                      _openFile(file.fileUrl);
                    }
                  },
                  borderRadius: BorderRadius.circular(TashilRadius.large),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(TashilRadius.large),
                      border: Border.all(color: colorScheme.outlineVariant),
                    ),
                    child: Row(
                      children: [
                        // Thumbnail Preview
                        ClipRRect(
                          borderRadius: BorderRadius.circular(
                            TashilRadius.medium,
                          ),
                          child: Container(
                            width: 60,
                            height: 60,
                            color: colorScheme.surfaceContainerHighest,
                            child: isImage
                                ? StorageResolvedImage(
                                    pathOrUrl: file.fileUrl,
                                    builder: (_, resolved) =>
                                        CachedNetworkImage(
                                          imageUrl: resolved,
                                          fit: BoxFit.cover,
                                          placeholder: (context, url) =>
                                              const Center(
                                                child: SizedBox(
                                                  width: 20,
                                                  height: 20,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                      ),
                                                ),
                                              ),
                                          errorWidget: (context, url, err) =>
                                              Icon(
                                                Icons.image_rounded,
                                                color: colorScheme.primary,
                                              ),
                                        ),
                                  )
                                : Icon(
                                    file.fileType == 'PDF'
                                        ? Icons.picture_as_pdf_rounded
                                        : Icons.insert_drive_file_rounded,
                                    color: colorScheme.primary,
                                    size: 30,
                                  ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        // File Details
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                file.fileName.isNotEmpty
                                    ? file.fileName
                                    : AppLocalizations.of(
                                        context,
                                      )!.receiptNumber(index + 1),
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.w600),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isImage
                                          ? colorScheme.primaryContainer
                                          : colorScheme.tertiaryContainer,
                                      borderRadius: BorderRadius.circular(
                                        TashilRadius.small,
                                      ),
                                    ),
                                    child: Text(
                                      isImage
                                          ? AppLocalizations.of(
                                              context,
                                            )!.photoReceipt
                                          : file.fileType,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                            color: isImage
                                                ? colorScheme.onPrimaryContainer
                                                : colorScheme
                                                      .onTertiaryContainer,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    isImage
                                        ? AppLocalizations.of(
                                            context,
                                          )!.tapToPreview
                                        : AppLocalizations.of(
                                            context,
                                          )!.tapToOpen,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        // Action Icon
                        IconButton(
                          icon: Icon(
                            isImage
                                ? Icons.zoom_in_rounded
                                : Icons.open_in_new_rounded,
                            color: colorScheme.primary,
                          ),
                          onPressed: () {
                            if (isImage) {
                              PenaltyEvidenceViewer.showImageLightbox(
                                context,
                                imageUrl: file.fileUrl,
                                title: penalty.title,
                                subtitle:
                                    '${penalty.companyName} (${index + 1}/${penalty.evidenceFiles.length})',
                                fileName: file.fileName,
                              );
                            } else {
                              _openFile(file.fileUrl);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _openFile(String pathOrUrl) async {
    // TAS-42: a stored Storage path is resolved through the rules first.
    final url = await StorageMediaResolver.instance.tryResolve(pathOrUrl);
    if (url == null) return;
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}

/// The viewer sits over photos: dark theme roles, not Colors.black / white
/// (TAS-357).
final ColorScheme _overlay = AppTheme.darkTheme().colorScheme;
