import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:material_ui/material_ui.dart';

/// A picture picked for upload. `Image.file` does not exist in the browser,
/// where the picked file is a blob link (TAS-1164).
class PickedEvidenceImage extends StatelessWidget {
  const PickedEvidenceImage(
    this.file, {
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.isWeb = kIsWeb,
  });

  final XFile file;
  final double? width;
  final double? height;
  final BoxFit fit;
  final bool isWeb;

  @override
  Widget build(BuildContext context) => Image(
    image: isWeb
        ? NetworkImage(file.path) as ImageProvider
        : FileImage(File(file.path)),
    width: width,
    height: height,
    fit: fit,
    errorBuilder: (context, _, _) => Icon(
      Icons.broken_image_rounded,
      size: width,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );
}
