// TAS-1024: the profile opened from the shell takes the AuthBloc copy of the
// same document, which carries edits made in this run (a new phone).
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/profile/presentation/pages/user_profile_screen.dart';
import 'package:flutter_test/flutter_test.dart';

DelegateModel _d(String uid, String phone) =>
    DelegateModel.fromJson({'uid': uid, 'phoneNumber': phone}, uid);

void main() {
  test('same uid: the session copy (new phone) wins', () {
    final r = profileDelegateFor(
      _d('d1', '01000092802'),
      _d('d1', '01000092801'),
    );
    expect(r?.phoneNumber, '01000092801');
  });
  test('another chain copy or no session keeps the passed delegate', () {
    expect(profileDelegateFor(_d('d1', 'a'), _d('d2', 'b'))?.uid, 'd1');
    expect(profileDelegateFor(_d('d1', 'a'), null)?.phoneNumber, 'a');
  });
  test('nothing passed stays null (the screen reads the session itself)', () {
    expect(profileDelegateFor(null, _d('d1', 'a')), isNull);
  });
}
