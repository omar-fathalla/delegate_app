import 'package:delegate_app/features/marketing_search/presentation/marketing_search_l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:delegate_app/core/design/tokens.dart';

/// قسم البحث عن المندوبين بالاسم ورقم الموبايل (TAS-392: theme text fields
/// and one FilledButton).
class DelegateSearchSection extends StatelessWidget {
  final TextEditingController nameController;
  final TextEditingController phoneController;
  final VoidCallback onSearch;

  /// Fields and button beside each other at their own size (desktop toolbar).
  final bool inline;

  const DelegateSearchSection({
    super.key,
    required this.nameController,
    required this.phoneController,
    required this.onSearch,
    this.inline = false,
  });

  @override
  Widget build(BuildContext context) {
    final name = ListenableBuilder(
      listenable: nameController,
      builder: (context, _) => Semantics(
        // TAS-393: stable id for Maestro (Android EditText bounds are
        // taller than the visible field, so text taps miss it).
        identifier: 'delegate_search_name',
        child: TextField(
          key: const Key('delegate_search_name'),
          controller: nameController,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: searchL10n(context).msrDelegateName,
            hintText: searchL10n(context).msrDelegateNameHint,
            prefixIcon: const Icon(Icons.badge_rounded),
            suffixIcon: nameController.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear_rounded),
                    tooltip: searchL10n(context).msrClear,
                    onPressed: nameController.clear,
                  )
                : null,
          ),
          onSubmitted: (_) => onSearch(),
        ),
      ),
    );
    final phone = ListenableBuilder(
      listenable: phoneController,
      builder: (context, _) => Semantics(
        // TAS-393: stable id for Maestro (Android EditText bounds are
        // taller than the visible field, so text taps miss it).
        identifier: 'delegate_search_phone',
        child: TextField(
          key: const Key('delegate_search_phone'),
          controller: phoneController,
          keyboardType: TextInputType.phone,
          textDirection: TextDirection.ltr,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-\s]')),
          ],
          decoration: InputDecoration(
            labelText: searchL10n(context).msrPhone,
            hintText: searchL10n(context).msrOptional,
            prefixIcon: const Icon(Icons.phone_android_rounded),
            suffixIcon: phoneController.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear_rounded),
                    tooltip: searchL10n(context).msrClear,
                    onPressed: phoneController.clear,
                  )
                : null,
          ),
          onSubmitted: (_) => onSearch(),
        ),
      ),
    );
    final button = FilledButton.icon(
      key: const Key('delegate_search_button'),
      onPressed: onSearch,
      icon: const Icon(Icons.search_rounded),
      label: Text(searchL10n(context).msrSearchDelegate),
    );
    if (inline) {
      return Wrap(
        spacing: TashilSpacing.sm,
        runSpacing: TashilSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(width: 240, child: name),
          SizedBox(width: 220, child: phone),
          button,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        name,
        const SizedBox(height: TashilSpacing.md),
        phone,
        const SizedBox(height: TashilSpacing.lg),
        button,
      ],
    );
  }
}
