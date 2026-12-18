/// TAS-780: delegate_requests.requestType read like the rules
/// (get('requestType', 'new_delegate')) and the server (requestTypeOf in
/// functions/src/request_type.ts): the field is missing -> 'new_delegate',
/// a String as written (no trim, no case change), anything else (null, a
/// number) -> ''.
String requestTypeOf(Map<String, dynamic> request) {
  if (!request.containsKey('requestType')) return 'new_delegate';
  final v = request['requestType'];
  return v is String ? v : '';
}
