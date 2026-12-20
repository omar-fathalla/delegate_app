// TAS-943: the HR delegates table (mobile) copies the national ID and the
// phone as sensitive, so Android 13+ hides them in the clipboard preview.
// The values are plain Text, so a long-press copy cannot skip that.
import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/core/services/sensitive_clipboard.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_bloc.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_event.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_state.dart';
import 'package:delegate_app/features/hr/presentation/pages/tabs/hr_delegates_tab.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _co = 'seed-fake-co';
const _nid = '29501011234567';
const _phone = '01000000099';

Delegate _person({
  required String uid,
  required String fullName,
  String nid = '',
  String phone = '',
  UserRole role = UserRole.delegate,
  DelegatePosition position = DelegatePosition.promoter,
}) => Delegate(
  uid: uid,
  firstName: fullName.split(' ').first,
  middleName: '',
  lastName: '',
  fullName: fullName,
  nationalityID: nid,
  motherName: '',
  city: 'القاهرة',
  phoneNumber: phone,
  gender: DelegateGender.male,
  position: position,
  birthDate: DateTime(1995),
  organizationUID: 'o-jomla',
  organizationName: 'جملة ماركت',
  companyUID: _co,
  companyName: 'شركة ألفا التجريبية',
  status: DelegateStatus.active,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'test',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: role,
);

final _hr = _person(
  uid: 'seed-fake-hr',
  fullName: 'مشرف تجريبي',
  phone: '01000000000',
  role: UserRole.hr,
  position: DelegatePosition.supervisor,
);

final _delegate = _person(
  uid: 'fake-tas943-d0',
  fullName: 'أحمد سمير حسن',
  nid: _nid,
  phone: _phone,
);

class _MockBloc extends MockBloc<AdminDelegatesEvent, AdminDelegatesState>
    implements AdminDelegatesBloc {}

/// What each path received: the sensitive channel and Clipboard.setData.
class _Calls {
  final sensitive = <String>[];
  final plain = <String>[];
}

_Calls _mockChannels(WidgetTester t, {Object? channelError}) {
  final calls = _Calls();
  final messenger = t.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SensitiveClipboard.channel, (call) async {
    if (channelError != null) throw channelError;
    calls.sensitive.add((call.arguments as Map)['text'] as String);
    return null;
  });
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') {
      calls.plain.add((call.arguments as Map)['text'] as String);
    }
    return null;
  });
  addTearDown(() {
    messenger.setMockMethodCallHandler(SensitiveClipboard.channel, null);
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
  });
  return calls;
}

Future<void> _pump(WidgetTester t) async {
  t.view.physicalSize = const Size(1440, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme(const Color(0xFF6750A4)),
      locale: const Locale('ar'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: HRDelegatesTab(hrDelegate: _hr)),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> _tapCopy(WidgetTester t, String tooltip) async {
  await t.tap(find.byTooltip(tooltip));
  await t.pumpAndSettle();
}

void main() {
  setUp(() {
    sl.allowReassignment = true;
    final bloc = _MockBloc();
    whenListen(
      bloc,
      const Stream<AdminDelegatesState>.empty(),
      initialState: AdminDelegatesLoaded(delegates: [_delegate]),
    );
    sl.registerFactory<AdminDelegatesBloc>(() => bloc);
    WebRuntimePolicy.debugIsWebOverride = false;
  });

  tearDown(() {
    WebRuntimePolicy.debugReset();
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('android: national ID goes through the sensitive channel', (
    t,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final calls = _mockChannels(t);
    await _pump(t);

    await _tapCopy(t, 'نسخ الرقم القومي');

    expect(calls.sensitive, [_nid]);
    expect(calls.plain, isEmpty);
    expect(find.text('تم نسخ الرقم القومي بنجاح'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('android: phone goes through the sensitive channel', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final calls = _mockChannels(t);
    await _pump(t);

    await _tapCopy(t, 'نسخ رقم الهاتف');

    expect(calls.sensitive, [_phone]);
    expect(calls.plain, isEmpty);
    expect(find.text('تم نسخ رقم الهاتف بنجاح'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('android, old native build: falls back to Clipboard.setData', (
    t,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final calls = _mockChannels(t, channelError: MissingPluginException());
    await _pump(t);

    await _tapCopy(t, 'نسخ الرقم القومي');

    expect(calls.plain, [_nid]);
    expect(find.text('تم نسخ الرقم القومي بنجاح'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('android, channel error: falls back to Clipboard.setData', (
    t,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final calls = _mockChannels(
      t,
      channelError: PlatformException(code: 'copy_failed'),
    );
    await _pump(t);

    await _tapCopy(t, 'نسخ رقم الهاتف');

    expect(calls.plain, [_phone]);
    expect(find.text('تم نسخ رقم الهاتف بنجاح'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('iOS: uses Clipboard.setData, not the Android channel', (
    t,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final calls = _mockChannels(t);
    await _pump(t);

    await _tapCopy(t, 'نسخ الرقم القومي');

    expect(calls.sensitive, isEmpty);
    expect(calls.plain, [_nid]);
    expect(find.text('تم نسخ الرقم القومي بنجاح'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('the values are plain Text, not SelectableText', (t) async {
    _mockChannels(t);
    await _pump(t);

    expect(find.text(_nid), findsOneWidget);
    expect(find.text(_phone), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is SelectableText && (w.data == _nid || w.data == _phone),
      ),
      findsNothing,
    );
    expect(
      find.ancestor(of: find.text(_nid), matching: find.byType(SelectableText)),
      findsNothing,
    );
    expect(
      find.ancestor(
        of: find.text(_phone),
        matching: find.byType(SelectableText),
      ),
      findsNothing,
    );
  });
}
