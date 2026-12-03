import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

fun loadProperties(name: String): Properties {
    val properties = Properties()
    val file = rootProject.file(name)
    if (file.exists()) file.inputStream().use { properties.load(it) }
    return properties
}

val localProperties = loadProperties("local.properties")
// Release signing is optional: create android/key.properties (never commit it).
val keystoreProperties = loadProperties("key.properties")
val hasReleaseKeystore = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
    .all { !keystoreProperties.getProperty(it).isNullOrBlank() }

// Google Maps key: GOOGLE_MAPS_API_KEY env var (CI) or MAPS_API_KEY in local.properties.
val mapsApiKey: String = (System.getenv("GOOGLE_MAPS_API_KEY")
    ?: localProperties.getProperty("MAPS_API_KEY")
    ?: "").trim()
require(mapsApiKey.matches(Regex("[A-Za-z0-9_-]*"))) { "Invalid Google Maps API key format." }

android {
    namespace = "com.zidhan.mytrack"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.zidhan.mytrack"
        minSdk = maxOf(24, flutter.minSdkVersion)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["MAPS_API_KEY"] = mapsApiKey
    }

    signingConfigs {
        if (hasReleaseKeystore) {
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
            // Falls back to debug signing so `flutter run --release` works without a keystore.
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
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
