import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing key: app/android/key.properties (kept out of git) with storeFile (relative to
// app/android), storePassword, keyAlias and keyPassword. Without it release builds use the debug key.
val keystoreProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

// The NDK Flutter asks for when it is installed, otherwise the newest installed one: Gradle's
// own download of a missing NDK fails with the Android CLI that replaced sdkmanager.
fun installedNdkVersion(wanted: String): String {
    val local = Properties().apply {
        val file = rootProject.file("local.properties")
        if (file.exists()) file.inputStream().use { load(it) }
    }
    val sdk = local.getProperty("sdk.dir") ?: System.getenv("ANDROID_HOME") ?: return wanted
    val installed = File(sdk, "ndk").listFiles()
        ?.filter { File(it, "source.properties").isFile }
        ?.map { it.name }
        .orEmpty()
    if (wanted in installed || installed.isEmpty()) return wanted
    val newest = installed.maxWith { a, b ->
        val x = a.split('.').map { it.toIntOrNull() ?: 0 }
        val y = b.split('.').map { it.toIntOrNull() ?: 0 }
        (0 until maxOf(x.size, y.size))
            .map { x.getOrElse(it) { 0 }.compareTo(y.getOrElse(it) { 0 }) }
            .firstOrNull { it != 0 } ?: 0
    }
    logger.warn("NDK $wanted is not installed; using NDK $newest.")
    return newest
}

android {
    namespace = "dev.easymam.easy_mam"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = installedNdkVersion(flutter.ndkVersion)

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // The same identifier as the iOS app.
        applicationId = "dev.easymam.easyMam"
        // Android 7.0 and later.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (!keystoreProperties.isEmpty()) {
            create("release") {
                storeFile = rootProject.file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // The debug key keeps `flutter run --release` working without key.properties.
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        }
    }
}

dependencies {
    // SQLite for lib/data/db/sqlite.dart, which opens libsqlite3.so over FFI: Android's own
    // copy is private to the system. (The library sqlite3_flutter_libs bundles, from Maven Central.)
    implementation("eu.simonbinder:sqlite3-native-library:3.52.0")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
