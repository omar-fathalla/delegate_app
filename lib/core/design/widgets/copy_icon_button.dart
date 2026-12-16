import 'dart:async';

import 'package:delegate_app/core/services/sensitive_clipboard.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Icon button that copies [text] and confirms it in place (TAS-637).
///
/// Use it instead of a snackbar inside a bottom sheet or dialog: a
/// snackbar from there lands on the page under the barrier and stays after
/// the sheet closes (TAS-593 snackbars are persistent).
///
/// After the copy the icon turns into a check and the tooltip reads
/// [copiedTooltip] for [feedbackDuration], then both go back. Screen
/// readers hear [announcement], a fixed text: never pass the copied value
/// itself (it can be a secret, e.g. a TOTP key).
class TashilCopyIconButton extends StatefulWidget {
  const TashilCopyIconButton({
    super.key,
    required this.text,
    required this.tooltip,
    required this.announcement,
    this.copiedTooltip = 'تم النسخ',
    this.feedbackDuration = const Duration(seconds: 2),
    this.sensitive = false,
  });

  /// TAS-829: a secret. On Android 13+ the clipboard preview shows dots
  /// instead of the text ([SensitiveClipboard]). Android only: on iOS and
  /// web it is a normal copy.
  final bool sensitive;

  /// The value put on the clipboard. Never shown or announced.
  final String text;

  /// Tooltip (and accessible name) before copying, e.g. «نسخ المفتاح».
  final String tooltip;

  /// Tooltip while the check icon is shown.
  final String copiedTooltip;

  /// Fixed text announced to screen readers after the copy.
  final String announcement;

  final Duration feedbackDuration;

  @override
  State<TashilCopyIconButton> createState() => _TashilCopyIconButtonState();
}

class _TashilCopyIconButtonState extends State<TashilCopyIconButton> {
  Timer? _reset;
  bool _copied = false;

  Future<void> _copy() async {
    if (widget.sensitive) {
      await SensitiveClipboard.copy(widget.text);
    } else {
      await Clipboard.setData(ClipboardData(text: widget.text));
    }
    if (!mounted) return;
    _reset?.cancel();
    setState(() => _copied = true);
    _reset = Timer(widget.feedbackDuration, () {
      if (mounted) setState(() => _copied = false);
    });
    SemanticsService.sendAnnouncement(
      View.of(context),
      widget.announcement,
      Directionality.of(context),
    );
  }

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: _copied ? widget.copiedTooltip : widget.tooltip,
      icon: Icon(_copied ? Icons.check_rounded : Icons.copy_rounded),
      onPressed: _copy,
    );
  }
}
