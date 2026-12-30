// TAS-1162: the record violation form follows the design system: one kind of
// field, official menus, a connected button group (radios where the two long
// labels do not fit), text styles from the theme. No Firebase app here, so the
// form uses the official schedule and has no branches. Fake data only.
// Run with SHOTS=<dir> to also write PNGs.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/design/widgets/button_group.dart';
import 'package:delegate_app/core/design/widgets/desktop_page.dart';
import 'package:delegate_app/core/design/widgets/menus.dart';
import 'package:delegate_app/core/design/widgets/text_fields.dart';
import 'package:delegate_app/features/penalties/domain/entities/standard_violation.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_bloc.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_event.dart';
import 'package:delegate_app/features/penalties/presentation/bloc/penalty_state.dart';
import 'package:delegate_app/features/penalties/presentation/pages/admin_create_penalty_page.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:delegate_app/features/penalties/presentation/widgets/picked_evidence_image.dart';
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _PenaltyBloc extends MockBloc<PenaltyEvent, PenaltyState>
    implements PenaltyBloc {}

class _Event extends Fake implements PenaltyEvent {}

Delegate _user() => Delegate(
  uid: 'seed-fake-d',
  firstName: 'رانيا',
  middleName: '',
  lastName: 'تسويق',
  fullName: 'رانيا تسويق',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000000',
  gender: DelegateGender.female,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1995),
  organizationUID: 'seed-fake-org',
  organizationName: 'منظمة تجريبية',
  companyUID: '',
  companyName: '',
  status: DelegateStatus.active,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2024),
  createdBy: 'seed',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: UserRole.marketing,
);

final _repeatable = officialViolationsSchedule.firstWhere(
  (v) => !v.isConfidential && (v.repeatedFine ?? 0) > 0,
);

class _NoContext extends Fake implements BuildContext {}

class _Picker extends ImagePickerPlatform with MockPlatformInterfaceMixin {
  int galleryOpened = 0;

  @override
  Future<List<XFile>> getMultiImageWithOptions({
    MultiImagePickerOptions options = const MultiImagePickerOptions(),
  }) async {
    galleryOpened++;
    return [XFile('/nowhere/proof.png')];
  }
}

void main() {
  late _PenaltyBloc bloc;
  final shots = Platform.environment['SHOTS'];

  setUpAll(() async {
    registerFallbackValue(_Event());
    if (shots == null) return;
    for (final (family, path) in [
      for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold'])
        ('Cairo', 'assets/fonts/Cairo/Cairo-$w.ttf'),
      (
        'MaterialIcons',
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ),
    ]) {
      final f = File(path);
      if (!f.existsSync()) continue;
      await (FontLoader(family)
            ..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync()))))
          .load();
    }
  });

  setUp(() {
    bloc = _PenaltyBloc();
    whenListen(
      bloc,
      const Stream<PenaltyState>.empty(),
      initialState: PenaltyInitialState(),
    );
  });

  final boundary = GlobalKey();

  Future<void> open(
    WidgetTester t, {
    required double width,
    double scale = 1,
    String lang = 'ar',
    bool dark = false,
    bool dialog = false,
  }) async {
    t.view.physicalSize = Size(width, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Widget page() => BlocProvider<PenaltyBloc>.value(
      value: bloc,
      child: AdminCreatePenaltyPage(
        adminDelegate: _user(),
        initialCompanyId: 'seed-fake-co',
        initialCompanyName: 'شركة تجريبية',
      ),
    );
    await t.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          theme: dark ? AppTheme.darkTheme() : AppTheme.lightTheme(),
          locale: Locale(lang),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: dialog
              ? Builder(
                  builder: (context) => TextButton(
                    onPressed: () =>
                        showDesktopPageDialog<void>(context, page: page()),
                    child: const Text('open'),
                  ),
                )
              : page(),
        ),
      ),
    );
    await t.pumpAndSettle();
    if (dialog) {
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
    }
  }

  Future<void> shot(WidgetTester t, String name) async {
    if (shots == null) return;
    await t.runAsync(() async {
      final image =
          await (boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary)
              .toImage();
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  String amount(WidgetTester t) => t
      .widgetList<EditableText>(find.byType(EditableText))
      .map((e) => e.controller.text)
      .join('|');

  Future<void> pickRule(WidgetTester t) async {
    final field = find.byType(MenuSelectField<int>);
    await t.ensureVisible(field);
    await t.pumpAndSettle();
    await t.tap(field);
    await t.pumpAndSettle();
    final item = find
        .textContaining('${_repeatable.id}. ${_repeatable.title}')
        .hitTestable();
    await t.tap(item.last);
    await t.pumpAndSettle();
  }

  testWidgets('desktop: the rule sets the fine, «repeated» changes it', (
    t,
  ) async {
    await open(t, width: 1440, dialog: true);
    await shot(t, 'form-1440');
    await pickRule(t);
    expect(amount(t), contains(_repeatable.defaultFine.toStringAsFixed(0)));

    final group = find.byType(ButtonGroup<bool>);
    expect(group, findsOneWidget);
    await t.ensureVisible(group);
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(
        of: group,
        matching: find.text('مخالفة مكررة (المرة الثانية)'),
      ),
    );
    await t.pumpAndSettle();
    expect(amount(t), contains(_repeatable.repeatedFine!.toStringAsFixed(0)));
    await shot(t, 'form-1440-filled');
    expect(t.takeException(), isNull);
  });

  testWidgets('desktop: the company list opens as a dialog', (t) async {
    await open(t, width: 1440, dialog: true);
    await t.tap(find.text('شركة تجريبية'));
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(Dialog), findsNWidgets(2));
    expect(t.takeException(), isNull);
  });

  testWidgets('required fields are marked and explained', (t) async {
    await open(t, width: 412);
    expect(find.byType(RequiredFieldsNote), findsOneWidget);
    // Company, branch, violation and details.
    expect(find.byType(RequiredLabel), findsNWidgets(4));
  });

  testWidgets('a required heading wraps with large text', (t) async {
    await open(t, width: 360, scale: 2);
    for (final p in t.renderObjectList<RenderParagraph>(
      find.descendant(
        of: find.byType(RequiredLabel),
        matching: find.byType(RichText),
      ),
    )) {
      expect(p.didExceedMaxLines, isFalse);
    }
  });

  testWidgets('phone: the company list stays a bottom sheet', (t) async {
    await open(t, width: 412);
    await t.tap(find.text('شركة تجريبية'));
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('desktop: «add files» opens the file window at once', (t) async {
    final picker = _Picker();
    ImagePickerPlatform.instance = picker;
    await open(t, width: 1440, dialog: true);
    final add = find.text(
      AppLocalizations.of(
        t.element(find.byType(RequiredFieldsNote)),
      )!.penAddFiles,
    );
    await t.ensureVisible(add);
    await t.pumpAndSettle();
    await t.tap(add);
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(picker.galleryOpened, 1);
    expect(find.text('proof.png'), findsOneWidget);
    expect(find.byType(PickedEvidenceImage), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('the browser reads a picked picture from its blob link', () {
    ImageProvider provider(bool isWeb) =>
        (PickedEvidenceImage(XFile('blob:x'), isWeb: isWeb).build(_NoContext())
                as Image)
            .image;
    expect(provider(true), isA<NetworkImage>());
    expect(provider(false), isA<FileImage>());
  });

  testWidgets('no branch chosen: nothing is recorded', (t) async {
    await open(t, width: 412);
    await pickRule(t);
    final submit = find.byType(FilledButton);
    await t.ensureVisible(submit);
    await t.pumpAndSettle();
    await t.tap(submit);
    await t.pumpAndSettle();
    verifyNever(() => bloc.add(any()));
    expect(find.text('الرجاء اختيار الفرع'), findsWidgets);
  });

  for (final (width, scale, lang, dark, dialog) in [
    (360.0, 1.0, 'ar', false, false),
    (360.0, 2.0, 'ar', false, false),
    (360.0, 1.0, 'en', true, false),
    (840.0, 1.0, 'en', false, true),
    (1440.0, 2.0, 'ar', true, true),
  ]) {
    testWidgets('fits: $width x$scale $lang dark=$dark', (t) async {
      await open(
        t,
        width: width,
        scale: scale,
        lang: lang,
        dark: dark,
        dialog: dialog,
      );
      await shot(t, 'form-${width.toInt()}-x$scale-$lang-$dark');
      final field = find.byType(MenuSelectField<int>);
      await t.ensureVisible(field);
      await t.pumpAndSettle();
      await t.tap(field);
      await t.pumpAndSettle();
      await shot(t, 'form-${width.toInt()}-x$scale-$lang-$dark-menu');
      // No rule is cut at the side of the menu.
      final menu = t.getRect(field);
      final rules = find.descendant(
        of: find.byType(MenuOption),
        matching: find.byType(Text),
      );
      expect(rules, findsWidgets);
      for (var i = 0; i < rules.evaluate().length; i++) {
        final r = t.getRect(rules.at(i));
        expect(r.left, greaterThanOrEqualTo(menu.left));
        expect(r.right, lessThanOrEqualTo(menu.right));
      }
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.byType(FilledButton),
        300,
        scrollable: find
            .descendant(
              of: find.byType(SingleChildScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('MenuSelectField: a choice clears the error', (t) async {
    final form = GlobalKey<FormState>();
    String? value;
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Form(
              key: form,
              child: MenuSelectField<String>(
                value: value,
                hintText: 'hint',
                options: const [MenuSelectOption(value: 'a', label: 'Alpha')],
                onChanged: (v) => setState(() => value = v),
                validator: (v) => v == null ? 'required' : null,
              ),
            ),
          ),
        ),
      ),
    );
    expect(form.currentState!.validate(), isFalse);
    await t.pumpAndSettle();
    expect(find.text('required'), findsOneWidget);
    await t.tap(find.text('hint'));
    await t.pumpAndSettle();
    await t.tap(find.text('Alpha'));
    await t.pumpAndSettle();
    expect(value, 'a');
    expect(find.text('required'), findsNothing);
    expect(find.text('Alpha'), findsOneWidget);
    expect(form.currentState!.validate(), isTrue);
  });
}
