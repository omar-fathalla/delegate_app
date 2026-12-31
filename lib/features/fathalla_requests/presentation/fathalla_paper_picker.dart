import 'package:delegate_app/core/design/widgets/sheets.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_draft.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

/// Where a paper comes from.
enum FathallaPaperSource { camera, gallery, files }

/// Opens the picker of [source]; null when the person closed it.
typedef FathallaPaperPicker =
    Future<FathallaPaperFile?> Function(FathallaPaperSource source);

/// Asks where the file comes from, opens that picker and checks the type and
/// the size ([maxMb]). Null when the person stopped or the file was refused
/// (the reason is already on the screen).
Future<FathallaPaperFile?> askForFathallaFile(
  BuildContext context, {
  required String title,
  required int maxMb,
  FathallaPaperPicker? picker,
}) async {
  final l = AppLocalizations.of(context)!;
  final source = await showActionSheet<FathallaPaperSource>(
    context: context,
    title: title,
    groups: [
      [
        if (!kIsWeb)
          SheetAction(
            label: l.fatFromCamera,
            value: FathallaPaperSource.camera,
            icon: Icons.photo_camera_rounded,
          ),
        SheetAction(
          label: l.fatFromGallery,
          value: FathallaPaperSource.gallery,
          icon: Icons.photo_library_rounded,
        ),
        SheetAction(
          label: l.fatFromFiles,
          value: FathallaPaperSource.files,
          icon: Icons.upload_file_rounded,
        ),
      ],
    ],
  );
  if (source == null || !context.mounted) return null;
  try {
    final picked = await (picker ?? pickFathallaPaper)(source);
    if (picked == null) return null;
    final problem = fathallaFileProblem(
      maxMb,
      picked.name,
      await picked.file.length(),
    );
    if (problem == null) return picked;
    if (!context.mounted) return null;
    showTashilSnackBar(context, switch (problem) {
      FathallaFileProblem.type => l.fatFileType,
      FathallaFileProblem.size => l.fatFileSize(maxMb),
      FathallaFileProblem.empty => l.fatFileEmpty,
    });
  } catch (e) {
    debugPrint('TAS-1190 pick failed: $e');
    if (context.mounted) showTashilSnackBar(context, l.fatPickFailed);
  }
  return null;
}

/// Camera and gallery through image_picker (photos are made smaller, the
/// personal photo may be 5 MB at most), files through the system's file picker.
Future<FathallaPaperFile?> pickFathallaPaper(FathallaPaperSource source) async {
  if (source == FathallaPaperSource.files) {
    final f = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: kFathallaPaperExtensions,
    );
    return f == null ? null : FathallaPaperFile(file: f.xFile, name: f.name);
  }
  final x = await ImagePicker().pickImage(
    source: source == FathallaPaperSource.camera
        ? ImageSource.camera
        : ImageSource.gallery,
    imageQuality: 85,
    maxWidth: 2400,
    maxHeight: 2400,
  );
  return x == null ? null : FathallaPaperFile(file: x, name: x.name);
}
