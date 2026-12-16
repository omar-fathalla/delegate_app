// TAS-1005: the new number is proved on a second FirebaseApp, never on the
// delegate's own session. With sign-up disabled (TAS-17) Firebase sends a
// code only to a number some Auth user holds; requestDelegatePhoneChange
// puts the new number on a short-lived probe user (phchg_<uid>), and this
// app signs in to it with the SMS code to get the ID token the server
// checks. The default app's delegate session is untouched.
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

const String phoneChangeProbeAppName = 'tas1005-phone-change-probe';

Future<FirebaseAuth> phoneChangeProbeAuth() async {
  FirebaseApp app;
  try {
    app = Firebase.app(phoneChangeProbeAppName);
  } on FirebaseException {
    app = await Firebase.initializeApp(
      name: phoneChangeProbeAppName,
      options: Firebase.app().options,
    );
  }
  return FirebaseAuth.instanceFor(app: app);
}
