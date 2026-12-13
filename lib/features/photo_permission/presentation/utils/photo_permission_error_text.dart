import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';

/// The snackbar text for a [PhotoPermissionError] (TAS-856), in one place
/// for every screen that sends a request: [existsText] (the screen's own
/// translated «already has a permission» line) when the request was
/// refused for that reason, else the error's message. The raw
/// `photo_permission_exists` code is never shown.
String photoPermissionErrorText(
  PhotoPermissionError state, {
  required String existsText,
}) => state.alreadyExists ? existsText : state.message;
