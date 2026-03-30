import java.io.File
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

fun loadDotEnv(repoRoot: File): Map<String, String> {
    val envFile = File(repoRoot, ".env")
    if (!envFile.isFile) return emptyMap()
    val text = envFile.readText()
    if (text.isBlank()) return emptyMap()
    val map = mutableMapOf<String, String>()
    for (line in text.lineSequence()) {
        val trimmed = line.trim()
        if (trimmed.isEmpty() || trimmed.startsWith("#")) continue
        val eq = trimmed.indexOf('=')
        if (eq <= 0) continue
        val key = trimmed.substring(0, eq).trim()
        if (key.isEmpty()) continue
        var value = trimmed.substring(eq + 1).trim()
        if (value.length >= 2) {
            val q0 = value.first()
            val q1 = value.last()
            if ((q0 == '"' && q1 == '"') || (q0 == '\'' && q1 == '\'')) {
                value = value.substring(1, value.length - 1)
            }
        }
        map[key] = value
    }
    return map
}

val repoRoot: File = rootProject.projectDir.parentFile!!
val dotEnvKeys: Map<String, String> = loadDotEnv(repoRoot)
val googleMapsAndroidKey: String =
    dotEnvKeys["GOOGLE_MAPS_ANDROID_API_KEY"]?.takeIf { it.isNotBlank() }
        ?: dotEnvKeys["ROUTES_API_KEY"]?.takeIf { it.isNotBlank() }
        ?: ""

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.active"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.active"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["GOOGLE_MAPS_ANDROID_KEY"] = googleMapsAndroidKey

        val localProps = java.util.Properties()
        val localPropsFile = rootProject.file("local.properties")
        if (localPropsFile.exists()) localProps.load(localPropsFile.inputStream())


    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = JvmTarget.JVM_11
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("com.google.ar:core:1.44.0")
}
