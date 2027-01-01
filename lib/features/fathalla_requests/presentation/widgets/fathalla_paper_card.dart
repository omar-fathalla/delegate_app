import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/money.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/button_group.dart';
import 'package:delegate_app/core/design/widgets/text_fields.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_draft.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'fathalla_paper_image.dart';

String fathallaPaperTitle(AppLocalizations l, FathallaPaper p) => switch (p) {
  FathallaPaper.personalPhoto => l.fatPaperPhoto,
  FathallaPaper.nationalId => l.fatPaperId,
  FathallaPaper.authorizationLetter => l.fatPaperAuth,
  FathallaPaper.insurance => l.fatPaperInsurance,
  FathallaPaper.health => l.fatPaperHealth,
  FathallaPaper.paymentReceipt => l.fatPaperReceipt,
  FathallaPaper.electronicReceipt => l.fatPaperElectronic,
};

/// The two options of insurance and health, in order.
(String, String) fathallaVariantLabels(AppLocalizations l, FathallaPaper p) =>
    p == FathallaPaper.insurance
    ? (l.fatInsuranceLetter, l.fatInsuranceS1)
    : (l.fatHealthCertificate, l.fatHealthReceipt);

String _hint(AppLocalizations l, FathallaPaper p) => switch (p) {
  FathallaPaper.personalPhoto => l.fatPaperPhotoHint,
  FathallaPaper.nationalId => l.fatPaperIdHint,
  FathallaPaper.authorizationLetter => l.fatPaperAuthHint,
  FathallaPaper.insurance || FathallaPaper.health => l.fatPaperOneOf,
  FathallaPaper.paymentReceipt => l.fatPaperReceiptHint,
  FathallaPaper.electronicReceipt => l.fatPaperElectronicHint,
};

IconData _icon(FathallaPaper p) => switch (p) {
  FathallaPaper.personalPhoto => Icons.person_rounded,
  FathallaPaper.nationalId => Icons.badge_rounded,
  FathallaPaper.authorizationLetter => Icons.description_rounded,
  FathallaPaper.insurance => Icons.shield_rounded,
  FathallaPaper.health => Icons.health_and_safety_rounded,
  FathallaPaper.paymentReceipt => Icons.receipt_long_rounded,
  FathallaPaper.electronicReceipt => Icons.phone_android_rounded,
};

/// One of the seven papers: what it is, its choice, the file and, on the two
/// receipts, the number.
class FathallaPaperCard extends StatelessWidget {
  const FathallaPaperCard({
    super.key,
    required this.paper,
    required this.papers,
    required this.secondOption,
    required this.amount,
    required this.showErrors,
    required this.onPick,
    required this.onRemove,
    required this.onSecondOption,
    required this.onDeducted,
    this.codeController,
    this.onCodeChanged,
  });

  final FathallaPaper paper;
  final FathallaPapers papers;

  /// The option chosen for insurance / health.
  final bool secondOption;

  /// Pounds, on the two receipts; null while it is not known.
  final int? amount;
  final bool showErrors;
  final VoidCallback onPick;
  final VoidCallback onRemove;
  final ValueChanged<bool> onSecondOption;
  final ValueChanged<bool> onDeducted;
  final TextEditingController? codeController;
  final ValueChanged<String>? onCodeChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final title = fathallaPaperTitle(l, paper);
    final required = papers.isRequired(paper);
    final deducted =
        paper == FathallaPaper.paymentReceipt && papers.deductedFromCompany;
    final file = papers.files[paper];
    final muted = text.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    return Card.filled(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsetsDirectional.all(TashilSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: TashilSpacing.md,
          children: [
            Row(
              spacing: TashilSpacing.md,
              children: [
                CircleAvatar(
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                  child: Icon(_icon(paper)),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (required)
                        DefaultTextStyle.merge(
                          style: text.titleMedium,
                          child: RequiredLabel(title, maxLines: null),
                        )
                      else
                        Text(title, style: text.titleMedium),
                      Text(
                        required || paper == FathallaPaper.paymentReceipt
                            ? _hint(l, paper)
                            : '${l.fatOptional} · ${_hint(l, paper)}',
                        style: muted,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (paper.hasVariant)
              _choice(
                fathallaVariantLabels(l, paper),
                secondOption,
                onSecondOption,
              ),
            if (paper == FathallaPaper.paymentReceipt)
              _choice(
                (l.fatPaysDelegate, l.fatPaysCompany),
                papers.deductedFromCompany,
                onDeducted,
              ),
            if (deducted)
              Text(l.fatPaysCompanyNote, style: muted)
            else ...[
              if (amount case final pounds? when paper.hasCode)
                Text(
                  l.fatAmount(Money.formatEgp(pounds.toDouble())),
                  style: text.bodyLarge,
                ),
              if (file == null)
                OutlinedButton.icon(
                  key: ValueKey('fathalla_pick_${paper.key}'),
                  onPressed: onPick,
                  icon: const Icon(Icons.attach_file_rounded),
                  label: Text(
                    l.fatAttach,
                    semanticsLabel: l.fatAttachFor(title),
                  ),
                )
              else
                _file(context, l, title, file),
              if (showErrors && required && file == null)
                Text(
                  l.fatPaperMissing,
                  key: ValueKey('fathalla_missing_${paper.key}'),
                  style: text.bodySmall?.copyWith(color: scheme.error),
                ),
              if (paper.hasCode)
                TashilTextFormField(
                  key: ValueKey('fathalla_code_${paper.key}'),
                  controller: codeController,
                  label: l.fatReceiptNumber,
                  supportingText: l.fatReceiptNumberHint,
                  isRequired: true,
                  keyboardType: TextInputType.number,
                  textDirection: TextDirection.ltr,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp('[0-9٠-٩۰-۹]')),
                  ],
                  onChanged: onCodeChanged,
                  errorText: showErrors
                      ? switch (papers.codeProblem(paper)) {
                          FathallaCodeProblem.missing => l.fatFieldRequired,
                          FathallaCodeProblem.format => l.fatReceiptNumberHint,
                          FathallaCodeProblem.same => l.fatCodeSame,
                          null => null,
                        }
                      : null,
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _choice(
    (String, String) labels,
    bool second,
    ValueChanged<bool> onChanged,
  ) => ButtonGroup<bool>(
    key: ValueKey('fathalla_choice_${paper.key}'),
    variant: ButtonGroupVariant.connected,
    expand: true,
    items: [
      ButtonGroupItem(value: false, label: labels.$1),
      ButtonGroupItem(value: true, label: labels.$2),
    ],
    selected: {second},
    onSelectionChanged: (s) => onChanged(s.first),
  );

  Widget _file(
    BuildContext context,
    AppLocalizations l,
    String title,
    FathallaPaperFile file,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      key: ValueKey('fathalla_file_${paper.key}'),
      spacing: TashilSpacing.sm,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(TashilRadius.small),
          child: SizedBox.square(
            dimension: TashilSizes.thumbnail,
            child: ColoredBox(
              color: scheme.surface,
              child: file.isPdf
                  ? Icon(
                      Icons.picture_as_pdf_rounded,
                      color: scheme.onSurfaceVariant,
                    )
                  : Image(
                      image: kIsWeb
                          ? NetworkImage(file.file.path)
                          : fathallaFileImage(file.file.path),
                      fit: BoxFit.cover,
                      excludeFromSemantics: true,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.image_rounded),
                    ),
            ),
          ),
        ),
        Expanded(
          child: Text(
            file.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textDirection: TextDirection.ltr,
            // A file name reads left to right but sits next to its picture.
            textAlign: Bidi.isRtl(context) ? TextAlign.right : TextAlign.left,
          ),
        ),
        TextButton(onPressed: onPick, child: Text(l.fatReplace)),
        IconButton(
          onPressed: onRemove,
          tooltip: l.fatRemoveFor(title),
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    );
  }
}
