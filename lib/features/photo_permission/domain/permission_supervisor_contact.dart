import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:flutter/foundation.dart';

import 'entities/photo_permission.dart';

/// TAS-656: «تواصل مع مشرف الشركة» on the photo-permissions screen.
///
/// Marketing, marketing promotion and the branches-marketing manager do not
/// contact the company supervisor (user decision 30 Nov 2026, TAS-612); they
/// also cannot read `companies/{co}/admins` once TAS-523 is deployed. The
/// button stays for the chain admin, super admin and technical support.
bool canContactCompanySupervisor(UserRole role) => switch (role) {
  UserRole.marketing ||
  UserRole.marketingPromotion ||
  UserRole.branchesMarketingManager => false,
  _ => true,
};

/// `users.role` values of a company supervisor / company admin
/// (`companyAdminRoles()` in firestore.rules).
const _companyAdminRoles = {
  'company-admin',
  'company_admin',
  'companyadmin',
  'admin',
  'supervisor',
  'company_supervisor',
};

/// Name, phone and company of the supervisor of [permission]'s company, as the
/// dialog shows them (`name`, `phone`, `companyName`), or null.
///
/// Each source is tried on its own, so a denied read does not skip the rest:
/// 1. `users/{requestedBy}`, only when that user is a company supervisor /
///    admin (an HR requester is not shown as the supervisor);
/// 2. `organizations/{org}/companies/{co}/admins/{requestedBy}`;
/// 3. the first `admins` doc of the company with a phone (`limit(5)`).
/// The company document is never read (its phone moved to `private/profile`
/// in TAS-524).
Future<Map<String, dynamic>?> resolvePermissionSupervisorContact(
  FirebaseFirestore firestore,
  PhotoPermission permission,
) async {
  Map<String, dynamic>? info(Map<String, dynamic>? data) {
    if (data == null) return null;
    final first = (data['firstName'] ?? '').toString();
    final last = (data['lastName'] ?? '').toString();
    final name = (data['fullName'] ?? data['name'] ?? '$first $last')
        .toString()
        .trim();
    final phone = (data['phoneNumber'] ?? data['phone'] ?? '')
        .toString()
        .trim();
    if (phone.isEmpty) return null;
    return {
      'name': name.isNotEmpty ? name : 'مشرف الشركة',
      'phone': phone,
      'companyName': permission.companyName,
    };
  }

  final requester = permission.requestedBy;
  final org = permission.organizationUID;
  final company = permission.companyUID;

  if (requester.isNotEmpty) {
    try {
      final user = await firestore.collection('users').doc(requester).get();
      final role = (user.data()?['role'] ?? '').toString().toLowerCase();
      if (_companyAdminRoles.contains(role)) {
        final res = info(user.data());
        if (res != null) return res;
      }
    } catch (e) {
      debugPrint('TAS-656 users/$requester: $e');
    }
  }

  if (org.isEmpty || company.isEmpty) return null;
  final admins = firestore
      .collection('organizations')
      .doc(org)
      .collection('companies')
      .doc(company)
      .collection('admins');

  if (requester.isNotEmpty) {
    try {
      final res = info((await admins.doc(requester).get()).data());
      if (res != null) return res;
    } catch (e) {
      debugPrint('TAS-656 admins/$requester: $e');
    }
  }

  try {
    final list = await admins.limit(5).get();
    for (final doc in list.docs) {
      final res = info(doc.data());
      if (res != null) return res;
    }
  } catch (e) {
    debugPrint('TAS-656 admins list: $e');
  }
  return null;
}
