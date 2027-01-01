import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/button_group.dart';
import 'package:delegate_app/core/design/widgets/menus.dart';
import 'package:delegate_app/core/design/widgets/text_fields.dart';
import 'package:delegate_app/features/auth/domain/delegate_login_validator.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_draft.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// What the delegate's details fields hold.
class FathallaInfoControllers {
  final firstName = TextEditingController();
  final middleName = TextEditingController();
  final lastName = TextEditingController();
  final motherName = TextEditingController();
  final nationalId = TextEditingController();
  final phone = TextEditingController();
  String gender = 'Male';
  String city = '';

  FathallaPersonalInfo get info => FathallaPersonalInfo(
    firstName: firstName.text,
    middleName: middleName.text,
    lastName: lastName.text,
    motherName: motherName.text,
    nationalId: nationalId.text,
    phone: phone.text,
    gender: gender,
    city: city,
  );

  set info(FathallaPersonalInfo i) {
    firstName.text = i.firstName;
    middleName.text = i.middleName;
    lastName.text = i.lastName;
    motherName.text = i.motherName;
    nationalId.text = i.nationalId;
    phone.text = i.phone;
    gender = i.gender;
    city = i.city;
  }

  void dispose() {
    for (final c in [
      firstName,
      middleName,
      lastName,
      motherName,
      nationalId,
      phone,
    ]) {
      c.dispose();
    }
  }
}

/// The delegate's details on the new form and on the edit screen; the parent
/// has the [Form].
class FathallaInfoFields extends StatefulWidget {
  const FathallaInfoFields({
    super.key,
    required this.controllers,
    required this.onChanged,
    this.original,
    this.lockIdentity = false,
  });

  final FathallaInfoControllers controllers;
  final VoidCallback onChanged;

  /// The stored details on the edit screen. A value that did not change is not
  /// judged again: an old delegate may miss what a new one needs.
  final FathallaPersonalInfo? original;

  /// TAS-1193: the delegate has copies in other chains with the same ID and
  /// mobile, so the two are shown and not changed here.
  final bool lockIdentity;

  @override
  State<FathallaInfoFields> createState() => _FathallaInfoFieldsState();
}

class _FathallaInfoFieldsState extends State<FathallaInfoFields> {
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = widget.controllers;
    final emirates = c.info.isEmirates;
    final locked = widget.lockIdentity;
    String? name(String? v, bool required) =>
        switch (FathallaPersonalInfo.nameProblem(v ?? '', required: required)) {
          FathallaNameProblem.missing => l.fatFieldRequired,
          FathallaNameProblem.short => l.fatNameShort,
          null => null,
        };
    Widget nameField(
      String key,
      TextEditingController controller,
      String label, {
      String? stored,
      bool required = true,
    }) => TashilTextFormField(
      key: ValueKey('fathalla_$key'),
      controller: controller,
      label: label,
      isRequired: required,
      textInputAction: TextInputAction.next,
      onChanged: (_) => widget.onChanged(),
      validator: (v) => (v ?? '') == stored ? null : name(v, required),
    );
    final labels = Theme.of(context).textTheme.labelLarge;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: TashilSpacing.lg,
      children: [
        nameField(
          'first_name',
          c.firstName,
          l.fatFirstName,
          stored: widget.original?.firstName,
        ),
        nameField(
          'middle_name',
          c.middleName,
          l.fatMiddleName,
          stored: widget.original?.middleName,
          required: !emirates,
        ),
        nameField(
          'last_name',
          c.lastName,
          l.fatLastName,
          stored: widget.original?.lastName,
        ),
        nameField(
          'mother_name',
          c.motherName,
          l.fatMotherName,
          stored: widget.original?.motherName,
          required: !emirates,
        ),
        TashilTextFormField(
          key: const ValueKey('fathalla_national_id'),
          controller: c.nationalId,
          label: l.fatNationalId,
          isRequired: true,
          supportingText: locked ? l.fatIdentityLocked : l.fatNationalIdHint,
          readOnly: locked,
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr,
          textInputAction: TextInputAction.next,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[0-9٠-٩۰-۹]')),
            LengthLimitingTextInputFormatter(delegateIdMaxDigits),
          ],
          onChanged: (_) {
            // The Emirates ID turns three fields optional.
            setState(() {});
            widget.onChanged();
          },
          validator: (v) {
            if (locked || v == widget.original?.nationalId) return null;
            if ((v ?? '').trim().isEmpty) return l.fatFieldRequired;
            if (!isValidDelegateId(v!)) return l.adfInvalidNationalId;
            return isPlausibleNewDelegateId(v)
                ? null
                : l.adfImpossibleNationalId;
          },
        ),
        TashilTextFormField(
          key: const ValueKey('fathalla_phone'),
          controller: c.phone,
          label: l.fatPhone,
          isRequired: true,
          supportingText: locked ? l.fatIdentityLocked : l.fatPhoneHint,
          readOnly: locked,
          keyboardType: TextInputType.phone,
          textDirection: TextDirection.ltr,
          onChanged: (_) => widget.onChanged(),
          validator: (v) {
            if (locked || v == widget.original?.phone) return null;
            if ((v ?? '').trim().isEmpty) return l.fatFieldRequired;
            return isDelegateMobile(v!) ? null : l.fatPhoneInvalid;
          },
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: TashilSpacing.sm,
          children: [
            Text(l.fatGender, style: labels),
            ButtonGroup<String>(
              variant: ButtonGroupVariant.connected,
              expand: true,
              items: [
                ButtonGroupItem(value: 'Male', label: l.male),
                ButtonGroupItem(value: 'Female', label: l.female),
              ],
              selected: {c.gender},
              onSelectionChanged: (s) {
                setState(() => c.gender = s.first);
                widget.onChanged();
              },
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: TashilSpacing.sm,
          children: [
            DefaultTextStyle.merge(
              style: labels,
              child: emirates
                  ? Text(l.fatCity)
                  : RequiredLabel(l.fatCity, maxLines: null),
            ),
            MenuSelectField<String>(
              key: const ValueKey('fathallac.city'),
              value: kFathallaCities.contains(c.city) ? c.city : null,
              hintText: l.fatCityHint,
              leadingIcon: Icons.location_city_rounded,
              options: [
                for (final v in kFathallaCities)
                  MenuSelectOption(value: v, label: v),
              ],
              onChanged: (v) {
                setState(() => c.city = v);
                widget.onChanged();
              },
              validator: (_) =>
                  c.city.isEmpty && !emirates && widget.original?.city != ''
                  ? l.fatFieldRequired
                  : null,
            ),
          ],
        ),
      ],
    );
  }
}
