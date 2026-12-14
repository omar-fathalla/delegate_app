// Role shells for the router (TAS-528). Mobile and tests build them
// directly; web loads each one as a deferred library so `/hr/login` and the
// HR web do not download the other roles' code.
export 'role_shells_direct.dart'
    if (dart.library.js_interop) 'role_shells_web.dart';
