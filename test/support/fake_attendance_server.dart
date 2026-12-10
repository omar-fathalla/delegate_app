import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/constants.dart';
import 'package:delegate_app/features/attendance/data/datasources/attendance_server_api.dart';

/// TAS-361: the app no longer writes attendance itself; delegateCheckIn /
/// delegateCheckOut do. This fake writes the same records the callables
/// write (functions/src/attendance_callables.ts), so data-source tests keep
/// checking what lands in Firestore.
class FakeAttendanceServer implements AttendanceServerApi {
  FakeAttendanceServer(this.fs, {this.uid = 'user1'});

  final FirebaseFirestore fs;

  /// The delegate id the server takes from the caller's token.
  String uid;

  /// Thrown after the write (when [write] is true) or instead of it.
  Object? error;
  bool write = true;
  final checkIns = <Map<String, dynamic>>[];
  final checkOuts = <Map<String, dynamic>>[];

  CollectionReference<Map<String, dynamic>> get _logs =>
      fs.collection(kAttendanceCollection);

  @override
  Future<Map<String, dynamic>> checkIn(Map<String, dynamic> data) async {
    checkIns.add(data);
    final id = data['requestId'] as String;
    if (write) {
      await _logs.doc(id).set({
        'delegateId': uid,
        'userId': uid,
        'companyId': data['companyId'],
        'organizationId': data['organizationId'],
        'timestamp': Timestamp.now(),
        'type': 'check_in',
        'location': {'latitude': data['lat'], 'longitude': data['lng']},
        'deviceInfo': data['deviceInfo'],
        'branchName': data['branchName'],
        'branchId': data['branchId'],
        'branchOrganizationUID': data['branchOrganizationUID'],
        for (final k in const [
          'delegateName',
          'phoneNumber',
          'companyName',
          'personalPhotoURL',
        ])
          if (data[k] != null) k: data[k],
        'source': 'server',
      });
    }
    if (error != null) throw error!;
    return {'ok': true, 'attendanceId': id};
  }

  @override
  Future<Map<String, dynamic>> checkOut(Map<String, dynamic> data) async {
    checkOuts.add(data);
    final id = data['attendanceId'] as String;
    if (write) {
      final inRef = _logs.doc(id);
      final rec = (await inRef.get()).data() ?? const <String, dynamic>{};
      final outId = '${id}_out';
      final location = {'latitude': data['lat'], 'longitude': data['lng']};
      await _logs.doc(outId).set({
        'delegateId': rec['delegateId'] ?? uid,
        'userId': rec['delegateId'] ?? uid,
        'companyId': rec['companyId'],
        'organizationId': rec['organizationId'],
        'timestamp': Timestamp.now(),
        'type': 'check_out',
        'location': location,
        'relatedCheckInId': id,
        if (rec['branchName'] != null) 'branchName': rec['branchName'],
        if (rec['branchId'] != null) 'branchId': rec['branchId'],
        if (rec['branchOrganizationUID'] != null)
          'branchOrganizationUID': rec['branchOrganizationUID'],
        'source': 'server',
      });
      await inRef.update({
        'checkOutTime': Timestamp.now(),
        'checkOutLocation': location,
        'checkOutDocId': outId,
      });
    }
    if (error != null) throw error!;
    return {'ok': true};
  }
}
