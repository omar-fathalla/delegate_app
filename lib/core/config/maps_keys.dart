/// Google Maps / Places API keys per environment.
///
/// These are public client keys, restricted in Google Cloud by referrer
/// (web) or app signature (Android). Selected through [AppEnv].
class MapsKeys {
  MapsKeys._();

  /// Production Maps JavaScript key (practice-firebase-72df1). Unchanged.
  static const String prodMapsJs = 'AIzaSyB4gLHxxHshJVbpOR5oq69lLotyfd6mwKs';

  /// Production Places key used by GooglePlacesService. Unchanged.
  static const String prodPlaces = 'AIzaSyDQkxCw7YSM1-qUxcjT9oWA9DNZyp3fsOk';

  /// SHA-1 of the Play **App signing** certificate of `com.tashil.delegate`
  /// (production), sent as `X-Android-Cert` with [prodPlaces] (TAS-705).
  /// It replaces the leaked old upload key `42:52:13:BF…`, which is being
  /// removed from the key's allowed applications. dev uses [devMapsPlaces]
  /// (referrer-restricted), so no dev fingerprint is needed.
  static const String prodAppSigningCertSha1 =
      '10cf3abbac2bf4280137d8774229fb4afb64f1c0';

  /// tashil-dev "Dev Maps/Places web key": referrer-restricted to tashil-dev
  /// hosts and localhost; Maps JavaScript API + Places API only.
  static const String devMapsPlaces = 'AIzaSyB5Kq_ccBFOGWqJgcZk7kyNwrd5TZUjo_g';
}
