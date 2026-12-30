import 'package:delegate_app/features/marketing_search/presentation/marketing_search_l10n.dart';
import 'package:material_ui/material_ui.dart';

import 'package:delegate_app/core/design/tokens.dart';

/// قسم البحث عن الشركات (TAS-392: theme text field + one FilledButton).
/// Company search section widget.
class CompanySearchSection extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onSearch;

  /// Field and button beside each other at their own size (desktop toolbar).
  final bool inline;

  const CompanySearchSection({
    super.key,
    required this.controller,
    required this.onSearch,
    this.inline = false,
  });

  @override
  Widget build(BuildContext context) {
    final field = ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Semantics(
        // TAS-393: stable id for Maestro (Android EditText bounds are
        // taller than the visible field, so text taps miss it).
        identifier: 'company_search_code',
        child: TextField(
          key: const Key('company_search_code'),
          controller: controller,
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr, // Codes are LTR.
          decoration: InputDecoration(
            labelText: searchL10n(context).msrCompanyCode,
            hintText: searchL10n(context).msrCompanyCodeHint,
            prefixIcon: const Icon(Icons.business_rounded),
            suffixIcon: controller.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear_rounded),
                    tooltip: searchL10n(context).msrClear,
                    onPressed: controller.clear,
                  )
                : null,
          ),
          onSubmitted: (_) => onSearch(),
        ),
      ),
    );
    final button = FilledButton.icon(
      key: const Key('company_search_button'),
      onPressed: onSearch,
      icon: const Icon(Icons.search_rounded),
      label: Text(searchL10n(context).msrSearchCompany),
    );
    if (inline) {
      return Wrap(
        spacing: TashilSpacing.sm,
        runSpacing: TashilSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(width: 280, child: field),
          button,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        field,
        const SizedBox(height: TashilSpacing.lg),
        button,
      ],
    );
  }
}
