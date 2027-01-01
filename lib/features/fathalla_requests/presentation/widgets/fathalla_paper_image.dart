import 'dart:io';

import 'package:material_ui/material_ui.dart';

/// A picked image on the phone, decoded small: it is only a thumbnail.
ImageProvider fathallaFileImage(String path) =>
    ResizeImage(FileImage(File(path)), width: 168);
