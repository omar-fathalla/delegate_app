// TAS-360, TAS-404, TAS-433: small pure rules behind the UI text fixes.
import 'package:delegate_app/core/utils/delegate_position_label.dart';
import 'package:delegate_app/features/penalties/data/models/penalty_rule_model.dart';
import 'package:delegate_app/features/penalties/domain/entities/standard_violation.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/profile/presentation/pages/user_profile_screen.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final ar = lookupAppLocalizations(const Locale('ar'));
  final en = lookupAppLocalizations(const Locale('en'));

  group('delegatePositionLabel (TAS-404 / TAS-433, rule of TAS-434)', () {
    test('a delegate account is «مندوب» whatever its position', () {
      for (final position in DelegatePosition.values) {
        expect(
          delegatePositionLabel(
            ar,
            role: UserRole.delegate,
            position: position,
          ),
          'مندوب',
        );
      }
    });

    test('only a staff model with position supervisor reads «مشرف»', () {
      expect(
        delegatePositionLabel(
          ar,
          role: UserRole.admin,
          position: DelegatePosition.supervisor,
        ),
        'مشرف',
      );
      expect(
        delegatePositionLabel(
          ar,
          role: UserRole.admin,
          position: DelegatePosition.promoter,
        ),
        'مندوب',
      );
    });

    test('never the raw enum name, in either language', () {
      for (final l10n in [ar, en]) {
        for (final role in UserRole.values) {
          for (final position in DelegatePosition.values) {
            final label = delegatePositionLabel(
              l10n,
              role: role,
              position: position,
            );
            expect(label, isNot(contains('PROMOTER')));
            expect(label, isNot(contains('SUPERVISOR')));
          }
        }
      }
    });
  });

  group('departmentsCount plural (TAS-404)', () {
    test('Arabic singular, dual and plural forms', () {
      expect(ar.departmentsCount(1), 'قسم واحد');
      expect(ar.departmentsCount(2), 'قسمين');
      expect(ar.departmentsCount(3), '3 أقسام');
      expect(ar.departmentsCount(10), '10 أقسام');
      expect(ar.departmentsCount(11), '11 قسمًا');
      expect(ar.departmentsCount(100), '100 قسم');
    });

    test('English', () {
      expect(en.departmentsCount(1), '1 department');
      expect(en.departmentsCount(3), '3 departments');
    });
  });

  group('l10n keys for the English / emoji leftovers (TAS-433)', () {
    test('live tracking title is Arabic in Arabic', () {
      expect(ar.liveTrackingTitle, 'التتبع المباشر');
      expect(en.liveTrackingTitle, 'Live Tracking');
    });

    test('duties guide titles carry no emoji', () {
      for (final text in [
        ar.dutiesGuideOrgAdmin,
        ar.dutiesGuideCompanySupervisor,
        en.dutiesGuideOrgAdmin,
      ]) {
        expect(text, isNot(contains('📋')));
      }
    });
  });

  group('prescribedActionFor (TAS-404)', () {
    StandardViolation byId(int id) =>
        officialViolationsSchedule.firstWhere((v) => v.id == id);

    test('a block action is returned, first and repeated', () {
      final withBlock = officialViolationsSchedule.firstWhere(
        (v) => v.action1.contains('block'),
      );
      expect(
        prescribedActionFor(withBlock, repeated: false),
        withBlock.action1.trim(),
      );
      expect(prescribedActionFor(withBlock, repeated: true), isNotNull);
    });

    test('an action that only repeats the fine is not shown', () {
      expect(prescribedActionFor(byId(27), repeated: false), isNull);
      expect(prescribedActionFor(byId(27), repeated: true), isNull);
    });

    test('a saved title (with the repeat suffix) finds its schedule row', () {
      final v = byId(28);
      expect(officialViolationForTitle(v.title)?.id, 28);
      expect(officialViolationForTitle('${v.title} (مخالفة مكررة)')?.id, 28);
      expect(officialViolationForTitle('مخالفة مش في اللائحة'), isNull);
    });
  });

  group('scheduleActionFor: penalty_rules rows (TAS-404 review 2)', () {
    // The form holds rows built from penalty_rules (fromRule), whose action1
    // is only the fine; the block must still show, same as the details.
    StandardViolation fromRuleOf(StandardViolation official) =>
        StandardViolation.fromRule(
          PenaltyRuleModel(
            id: 'standard_${official.id}',
            title: official.title,
            defaultFine: official.defaultFine,
            repeatedFine: official.repeatedFine,
            category: official.category,
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026),
          ),
          999,
        );

    test(
      'a rule row with a block title shows the block, first and repeated',
      () {
        final official = officialViolationsSchedule.firstWhere(
          (v) => v.action1.contains('block'),
        );
        final row = fromRuleOf(official);
        expect(
          prescribedActionFor(row, repeated: false),
          isNull,
          reason: 'the rule row alone only knows the fine',
        );
        expect(
          scheduleActionFor(row, repeated: false),
          official.action1.trim(),
        );
        expect(
          scheduleActionFor(row, repeated: true),
          prescribedActionFor(official, repeated: true),
        );
      },
    );

    test('form and details agree for every schedule row', () {
      for (final official in officialViolationsSchedule) {
        for (final repeated in [false, true]) {
          final details = scheduleActionFor(
            officialViolationForTitle(official.title)!,
            repeated: repeated,
          );
          expect(
            scheduleActionFor(fromRuleOf(official), repeated: repeated),
            details,
            reason: '${official.id} repeated=$repeated',
          );
        }
      }
    });

    test('a company rule the schedule does not have falls back to itself', () {
      final row = StandardViolation.fromRule(
        PenaltyRuleModel(
          id: 'custom_1',
          title: 'مخالفة خاصة بالشركة',
          defaultFine: 150,
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
        1,
      );
      expect(scheduleActionFor(row, repeated: false), isNull);
    });
  });

  group('profileShowsPasswordChange (TAS-360)', () {
    test('hidden for a delegate (custom-token sign-in, no password)', () {
      expect(profileShowsPasswordChange(UserRole.delegate), isFalse);
    });

    test('shown for every staff role', () {
      for (final role in UserRole.values.where((r) => r != UserRole.delegate)) {
        expect(profileShowsPasswordChange(role), isTrue, reason: role.name);
      }
    });

    test('unknown role: shown only when the user has a password provider', () {
      expect(
        profileShowsPasswordChange(null, providerIds: () => ['password']),
        isTrue,
      );
      expect(
        profileShowsPasswordChange(null, providerIds: () => ['custom']),
        isFalse,
      );
      expect(profileShowsPasswordChange(null, providerIds: () => []), isFalse);
    });
  });
}
