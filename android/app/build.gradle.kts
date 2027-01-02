import java.util.Base64
import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import java.util.Properties

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}
// TAS-12: test-only opt-in (env ORG_GRADLE_PROJECT_allowDebugSignedRelease=true).
// When set, every release is debug-signed, even if key.properties exists, so a
// "debug-signed" test APK can never carry the upload key.
val allowDebugSignedRelease =
    (findProperty("allowDebugSignedRelease") as String?)?.toBoolean() == true

// tashil-dev "Dev Maps Android key" — set locally (see android/README_MAPS_KEYS.md); never commit.
fun loadDevMapsAndroidKey(): String? {
    System.getenv("DEV_MAPS_ANDROID_KEY")?.trim()?.takeIf { it.isNotEmpty() }?.let {
        return it
    }
    val localPropertiesFile = rootProject.file("local.properties")
    if (!localPropertiesFile.exists()) return null
    val p = Properties()
    localPropertiesFile.inputStream().use { p.load(it) }
    return p.getProperty("devMapsAndroidKey")?.trim()?.takeIf { it.isNotEmpty() }
}

android {
    namespace = "com.tashil.delegate"
    // TAS-468: flutter_local_notifications 23 / androidx.core 1.19 need
    // compileSdk 37 (AAR metadata). compileSdk only picks the API stubs we
    // build against; it does not change runtime behaviour. targetSdk below
    // stays on Flutter's value.
    compileSdk = maxOf(37, flutter.compileSdkVersion)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_21
        targetCompatibility = JavaVersion.VERSION_21
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.tashil.delegate"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Production Maps key (must remain byte-for-byte for prod/store builds).
        manifestPlaceholders["GOOGLE_MAPS_ANDROID_API_KEY"] =
            "AIzaSyDQkxCw7YSM1-qUxcjT9oWA9DNZyp3fsOk"
    }

    // Always pass --flavor on Android: `flutter build apk --flavor prod` or
    // `--flavor dev --dart-define=ENV=dev`. (No pubspec default-flavor: it
    // would also apply to iOS, which has no flavor schemes.)
    // "prod" is the default Gradle variant and keeps the store applicationId and the
    // production google-services.json (android/app/google-services.json).
    // "dev" installs beside prod and uses android/app/src/dev/google-services.json
    // (tashil-dev). Build with: flutter build apk --flavor dev --dart-define=ENV=dev
    flavorDimensions += "env"
    productFlavors {
        create("prod") {
            dimension = "env"
            isDefault = true
            manifestPlaceholders["appLabel"] = "Tashil Employee"
            manifestPlaceholders["inviteLinkHost"] = "tashil.sw-point.com"
        }
        create("dev") {
            dimension = "env"
            applicationIdSuffix = ".dev"
            versionNameSuffix = "-dev"
            manifestPlaceholders["appLabel"] = "Tashil Dev"
            manifestPlaceholders["inviteLinkHost"] = "tashil-admin-dev.web.app"
            manifestPlaceholders["GOOGLE_MAPS_ANDROID_API_KEY"] =
                loadDevMapsAndroidKey().orEmpty()
            testInstrumentationRunner = "pl.leancode.patrol.PatrolJUnitRunner"
            // Patrol dev smoke: keep app data between runs (clearPackageData breaks re-login state).
            testInstrumentationRunnerArguments["clearPackageData"] = "false"
        }
    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties.getProperty("keyAlias")
            keyPassword = keystoreProperties.getProperty("keyPassword")
            storeFile = keystoreProperties.getProperty("storeFile")?.takeIf { it.isNotBlank() }?.let { file(it) }
            storePassword = keystoreProperties.getProperty("storePassword")
        }
        // Debug builds use the default ~/.android/debug.keystore (its SHA-1 is
        // registered on the Maps key). The upload key must never be used for
        // debug signing or have its password in source (TAS-12).
    }

    testOptions {
        execution = "ANDROIDX_TEST_ORCHESTRATOR"
    }

    buildTypes {
        release {
            // Without key.properties (or with the test-only opt-in) a release is
            // debug-signed. Fine for dev-flavor smoke builds, but a prod release must
            // never be debug-signed by accident (TAS-12): the guard on
            // preProdReleaseBuild below fails it unless allowDebugSignedRelease=true.
            signingConfig = if (keystorePropertiesFile.exists() && !allowDebugSignedRelease) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

// TAS-12: a prod release (APK or AAB) must be signed with the upload key from
// key.properties. Fail at execution time (not configuration) so debug and dev
// builds are untouched. Never print the property values.
// Resolved at configuration time so the doFirst below does not touch the Project API.
val releaseStoreFile: File? =
    keystoreProperties.getProperty("storeFile")?.takeIf { it.isNotBlank() }?.let { file(it) }
tasks.matching { it.name == "preProdReleaseBuild" }.configureEach {
    doFirst {
        if (allowDebugSignedRelease) {
            logger.warn("TAS-12: prod release is debug-signed (allowDebugSignedRelease=true); key.properties is ignored. Not for the store.")
            return@doFirst
        }
        if (!keystorePropertiesFile.exists()) {
            throw GradleException(
                "TAS-12: android/key.properties is missing, so this prod release would be " +
                    "debug-signed. Use the upload key (CI: android-release.yml), or pass " +
                    "ORG_GRADLE_PROJECT_allowDebugSignedRelease=true for a test-only build."
            )
        }
        val missing = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
            .filter { keystoreProperties.getProperty(it).isNullOrBlank() }
        if (missing.isNotEmpty()) {
            throw GradleException("TAS-12: key.properties has empty values for: ${missing.joinToString()}")
        }
        val storeFile = releaseStoreFile
        if (storeFile == null || !storeFile.exists() || storeFile.length() == 0L) {
            throw GradleException("TAS-12: keystore file from key.properties is missing or empty.")
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")

    androidTestImplementation("androidx.test:runner:1.5.1")
    androidTestImplementation("androidx.test.ext:junit:1.1.5")
    androidTestImplementation("junit:junit:4.13.2")
    androidTestUtil("androidx.test:orchestrator:1.5.1")
}

flutter {
    source = "../.."
}

// The flavor and the Dart ENV must agree, otherwise a "Tashil Dev" package
// could talk to prod Firestore (or the store package to tashil-dev).
// Flutter passes --dart-define values as base64 in the "dart-defines" property.
val dartEnv: String = (project.findProperty("dart-defines") as String?)
    ?.split(",")
    ?.filter { it.isNotBlank() }
    ?.map { String(Base64.getDecoder().decode(it)) }
    ?.firstOrNull { it.startsWith("ENV=") }
    ?.removePrefix("ENV=")
    ?: "prod"

gradle.taskGraph.whenReady {
    val requested = gradle.startParameter.taskNames
    val taskNames = if (requested.isNotEmpty()) {
        requested.map { it.substringAfterLast(':') }
    } else {
        allTasks.filter { it.project == project }.map { it.name }
    }
    val buildsDev = taskNames.any { Regex("Dev", RegexOption.IGNORE_CASE).containsMatchIn(it) }
    val buildsProd = taskNames.any { Regex("Prod", RegexOption.IGNORE_CASE).containsMatchIn(it) }
    val androidAppBuild = taskNames.any {
        Regex(
            "^(assemble|bundle|install|connected).*",
            RegexOption.IGNORE_CASE,
        ).containsMatchIn(it)
    }
    if (androidAppBuild && !buildsDev && !buildsProd) {
        throw GradleException(
            "Android builds require an explicit Flutter --flavor. " +
                "Use: flutter run|build ... --flavor prod (store; ENV=prod or unset), or " +
                "--flavor dev --dart-define=ENV=dev (tashil-dev). See README.md.",
        )
    }
    val runsProdInstrumented = requested.any {
        Regex(
            "(connected|device)Prod.*(AndroidTest|Test)|assembleProd.*AndroidTest",
            RegexOption.IGNORE_CASE,
        ).containsMatchIn(it)
    }
    if (runsProdInstrumented) {
        throw GradleException(
            "Patrol / instrumented tests are dev-flavor only. " +
                "Use connectedDevDebugAndroidTest with --flavor dev --dart-define=ENV=dev.",
        )
    }
    if (buildsDev && dartEnv != "dev") {
        throw GradleException("Flavor 'dev' requires --dart-define=ENV=dev (got ENV=$dartEnv).")
    }
    if (buildsProd && dartEnv != "prod") {
        throw GradleException("Flavor 'prod' requires ENV=prod or no ENV define (got ENV=$dartEnv).")
    }
    if (buildsDev && loadDevMapsAndroidKey().isNullOrEmpty()) {
        throw GradleException(
            "Flavor 'dev' requires the tashil-dev Android Maps API key. " +
                "Set devMapsAndroidKey in android/local.properties (gitignored) or " +
                "DEV_MAPS_ANDROID_KEY in the environment. See android/README_MAPS_KEYS.md.",
        )
    }
}

afterEvaluate {
    tasks.matching { it.name.matches(Regex("^assemble.+AndroidTest$")) }.configureEach {
        val appAssembleName = name.removeSuffix("AndroidTest")
        tasks.findByName(appAssembleName)?.let { dependsOn(it) }
    }
}

// TAS-327: AGP 9 built-in Kotlin; jvmTarget moved out of android { kotlinOptions }.
kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_21)
    }
}
