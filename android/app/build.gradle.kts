import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The upload key for Google Play, named in android/key.properties (storeFile, storePassword, keyAlias, keyPassword).
// Neither that file nor the key is ever committed (.gitignore): they stay on this computer and in the owner's backup.
// Without it a release APK is signed with the debug key, which only installs over a test build on a phone; a Play
// bundle refuses to build without it, so a debug-signed bundle can never be uploaded by mistake.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) FileInputStream(keystorePropertiesFile).use { load(it) }
}
val hasUploadKey = keystorePropertiesFile.exists()
if (!hasUploadKey && gradle.startParameter.taskNames.any { it.contains("bundle", ignoreCase = true) }) {
    throw GradleException("A Google Play bundle needs the upload key: android/key.properties is missing (see RELEASE.md).")
}

// Firebase, which delivers the app's notifications (lib/core/push.dart): its settings are android/app/google-services.json,
// as the Firebase console gives it (project AFFHAN, Android app com.affhan.app). Read here into the string resources
// Firebase starts from, instead of through Google's Gradle plugin, and never committed (.gitignore). Without the file
// the app builds and runs without notifications; a Play bundle refuses to build without it.
val googleServicesFile = file("google-services.json")
val firebaseValues: Map<String, String> = if (!googleServicesFile.exists()) emptyMap() else {
    @Suppress("UNCHECKED_CAST")
    val json = groovy.json.JsonSlurper().parse(googleServicesFile) as Map<String, Any?>
    @Suppress("UNCHECKED_CAST")
    val project = json["project_info"] as Map<String, Any?>
    @Suppress("UNCHECKED_CAST")
    val client = (json["client"] as List<Map<String, Any?>>).firstOrNull {
        val info = it["client_info"] as Map<*, *>
        (info["android_client_info"] as Map<*, *>)["package_name"] == "com.affhan.app"
    } ?: throw GradleException("google-services.json has no Android app com.affhan.app: download it again from Firebase (see RELEASE.md).")
    val info = client["client_info"] as Map<*, *>
    val apiKey = ((client["api_key"] as List<*>).first() as Map<*, *>)["current_key"] as String
    listOfNotNull(
        "google_app_id" to info["mobilesdk_app_id"] as String,
        "google_api_key" to apiKey,
        "gcm_defaultSenderId" to project["project_number"] as String,
        "project_id" to project["project_id"] as String,
        (project["storage_bucket"] as String?)?.let { "google_storage_bucket" to it },
    ).toMap()
}
if (firebaseValues.isEmpty() && gradle.startParameter.taskNames.any { it.contains("bundle", ignoreCase = true) }) {
    throw GradleException("A Google Play bundle needs Firebase's android/app/google-services.json, for notifications (see RELEASE.md).")
}

android {
    namespace = "com.affhan.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // The app's identity on Google Play: it can never change once published.
        applicationId = "com.affhan.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        firebaseValues.forEach { (name, value) -> resValue("string", name, value) }
    }

    buildFeatures {
        resValues = true
    }

    signingConfigs {
        create("release") {
            if (hasUploadKey) {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = keystoreProperties.getProperty("storeFile")?.let { file(it) }
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (hasUploadKey) "release" else "debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
