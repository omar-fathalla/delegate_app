import 'dart:convert';

import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/auth/domain/current_session.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String cachedDelegateKey = 'cachedDelegate';
const String cachedAllDelegatesKey = 'cachedAllDelegates';

abstract class AuthLocalDataSource {
  /// حفظ بيانات المندوب محلياً
  Future<void> cacheDelegateData(DelegateModel delegate);

  /// TAS-831: an update of the signed-in user (profile edit, photo, chain
  /// switch, fresh names). Moves [CurrentSession] always, but writes the
  /// saved copy only if one exists, i.e. the user chose «تذكرني». Does
  /// nothing when no session is running or [delegate] is another person
  /// (a late write after logout must not bring the old user back).
  /// [samePersonOnly] false (a chain switch the user picked): any running
  /// session takes it.
  Future<void> refreshCachedDelegateData(
    DelegateModel delegate, {
    bool samePersonOnly = true,
  });

  /// استرجاع بيانات المندوب المحفوظة
  DelegateModel? getCachedDelegateData();

  /// حفظ بيانات جميع المنظمات للمندوب الحالي
  ///
  /// TAS-946: the list (phone, national ID, mother's name, birth date of
  /// every chain copy) is kept in memory for this run, and written to the
  /// device only when «تذكرني» saved the same person (`cachedDelegate`).
  /// Otherwise an old saved list is removed.
  Future<void> cacheAllDelegatesData(List<DelegateModel> delegates);

  /// TAS-946: an update of the list after sign-in (fresh chains from the
  /// server). Does nothing when no session is running or the list is not
  /// the signed-in person, so a late write after logout brings nothing back.
  Future<void> refreshCachedAllDelegatesData(List<DelegateModel> delegates);

  /// استرجاع بيانات جميع المنظمات (TAS-946: the in-memory list first, then
  /// the saved one).
  List<DelegateModel> getCachedAllDelegatesData();

  /// TAS-946: signed out. Drops the in-memory list, and the saved one when
  /// no user is remembered (a list left by an older build without «تذكرني»).
  void forgetUnsavedAllDelegates();

  /// مسح بيانات المندوب المحفوظة
  Future<void> clearCachedData();
}

class AuthLocalDataSourceImpl implements AuthLocalDataSource {
  final SharedPreferences sharedPreferences;

  AuthLocalDataSourceImpl({required this.sharedPreferences});

  /// TAS-946: the signed-in person's chain copies for this run of the app.
  List<DelegateModel>? _allDelegates;

  @override
  Future<void> cacheDelegateData(DelegateModel delegate) async {
    // TAS-548: a chain switch or a profile edit is the current user too.
    CurrentSession.set(delegate);
    try {
      final jsonMap = delegate.toLocalJson();
      final jsonString = json.encode(jsonMap);
      await sharedPreferences.setString(cachedDelegateKey, jsonString);
    } catch (e) {
      throw const CacheFailure('فشل في حفظ البيانات محلياً');
    }
    // TAS-946: «تذكرني» saves the user here (login, MFA, chain picked), so
    // the list that sign-in kept in memory is saved with it.
    final all = _allDelegates;
    if (all != null && _containsPerson(all, delegate)) {
      await _writeAllDelegates(all);
    }
  }

  @override
  Future<void> refreshCachedDelegateData(
    DelegateModel delegate, {
    bool samePersonOnly = true,
  }) async {
    final current = CurrentSession.delegate;
    if (current == null) return;
    if (samePersonOnly && !isSameSignedInPerson(current, delegate)) return;
    CurrentSession.set(delegate);
    if (sharedPreferences.getString(cachedDelegateKey) == null) return;
    try {
      final jsonString = json.encode(delegate.toLocalJson());
      await sharedPreferences.setString(cachedDelegateKey, jsonString);
    } catch (e) {
      throw const CacheFailure('فشل في حفظ البيانات محلياً');
    }
  }

  @override
  DelegateModel? getCachedDelegateData() {
    try {
      final jsonString = sharedPreferences.getString(cachedDelegateKey);
      if (jsonString == null) return null;
      final jsonMap = json.decode(jsonString) as Map<String, dynamic>;
      return DelegateModel.fromJson(jsonMap, jsonMap['uid'] ?? '');
    } catch (e) {
      return null;
    }
  }

  @override
  Future<void> cacheAllDelegatesData(List<DelegateModel> delegates) async {
    _allDelegates = List.unmodifiable(delegates);
    final saved = getCachedDelegateData();
    if (saved != null && _containsPerson(delegates, saved)) {
      await _writeAllDelegates(delegates);
    } else {
      await sharedPreferences.remove(cachedAllDelegatesKey);
    }
  }

  @override
  Future<void> refreshCachedAllDelegatesData(
    List<DelegateModel> delegates,
  ) async {
    final current = CurrentSession.delegate;
    if (current == null || !_containsPerson(delegates, current)) return;
    await cacheAllDelegatesData(delegates);
  }

  @override
  void forgetUnsavedAllDelegates() {
    _allDelegates = null;
    if (sharedPreferences.getString(cachedDelegateKey) == null) {
      sharedPreferences.remove(cachedAllDelegatesKey).ignore();
    }
  }

  static bool _containsPerson(List<DelegateModel> list, Delegate person) =>
      list.any((d) => isSameSignedInPerson(person, d));

  Future<void> _writeAllDelegates(List<DelegateModel> delegates) async {
    try {
      final jsonList = delegates.map((d) => d.toLocalJson()).toList();
      final jsonString = json.encode(jsonList);
      await sharedPreferences.setString(cachedAllDelegatesKey, jsonString);
    } catch (e) {
      throw const CacheFailure('فشل في حفظ بيانات المنظمات');
    }
  }

  @override
  List<DelegateModel> getCachedAllDelegatesData() {
    final inMemory = _allDelegates;
    if (inMemory != null) return List.of(inMemory);
    try {
      final jsonString = sharedPreferences.getString(cachedAllDelegatesKey);
      if (jsonString == null) return [];
      final jsonList = json.decode(jsonString) as List<dynamic>;
      return jsonList
          .map(
            (item) => DelegateModel.fromJson(
              item as Map<String, dynamic>,
              (item as Map)['uid'] ?? '',
            ),
          )
          .toList();
    } catch (e) {
      return [];
    }
  }

  @override
  Future<void> clearCachedData() async {
    CurrentSession.clear();
    _allDelegates = null;
    // 1. مسح المفاتيح الأساسية لبيانات المندوب والمنظمات
    await sharedPreferences.remove(cachedDelegateKey);
    await sharedPreferences.remove(cachedAllDelegatesKey);

    // 2. مسح شامل لكافة الكاشات والبيانات المرتبطة بالمستخدم والجلسة السابقة
    // مع الإبقاء الصارم على معرّف الجهاز الثابت (persistent_app_device_uuid)
    // وإعدادات التطبيق العامة (الثيم، اللغة، وحالة طلب تقييم التطبيق)
    final allKeys = sharedPreferences.getKeys();
    final keysToRemove = <String>[];

    for (final key in allKeys) {
      if (key == cachedDelegateKey || key == cachedAllDelegatesKey) continue;

      // الحفاظ على معرّف البصمة الرقمية للهاتف وإعدادات واجهة المستخدم العامة
      if (key == 'persistent_app_device_uuid' ||
          key == 'app_theme_mode' ||
          key == 'locale_code' ||
          key.startsWith('review_service_')) {
        continue;
      }

      // مسح كافة كاشات الحضور والانصراف، الإشعارات، الجزاءات، الأذونات، الفروع، والسلاسل
      if (key.startsWith('cachedAttendance') ||
          key.startsWith('cached_attendance') ||
          key.startsWith('activeAttendance') ||
          // TAS-363: the old single-device queue key (never filled). The
          // per-delegate queue `offline_attendance_queue_v1_*` is kept on
          // logout on purpose: it is sent at the same delegate's next login.
          key == 'cachedOfflineAttendanceQueue' ||
          key.startsWith('cached_penalties') ||
          key.startsWith('cached_leaves') ||
          key.startsWith('cached_recent_photos') ||
          key.startsWith('marketing_recent_photos') ||
          key.startsWith('photo_permission') ||
          key.startsWith('photo_permissions') ||
          key.startsWith('cached_notifications') ||
          key.startsWith('user_notifications') ||
          key.startsWith('supervisor_orgs_') ||
          key.startsWith('offline_actions_') ||
          key.startsWith('user_session_') ||
          key.startsWith('cached_device_') ||
          key.startsWith('fav_branches_') ||
          key.startsWith('active_branch_') ||
          key.startsWith('cached_due_receipts_') ||
          key.startsWith('billing_') ||
          // TAS-591: the company payment history cache.
          key.startsWith('company_payment_history_') ||
          key.startsWith('company_penalties_') ||
          key.startsWith('pinned_violation_') ||
          key.startsWith('selected_departments_')) {
        keysToRemove.add(key);
      }
    }

    for (final key in keysToRemove) {
      await sharedPreferences.remove(key);
    }
  }
}
