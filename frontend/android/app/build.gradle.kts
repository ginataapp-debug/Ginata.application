import java.io.FileInputStream
import java.util.Properties
import java.util.Base64

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

// The Windows environment can change the case of a Gradle property name.
// Staging endpoints must always select the separate application and callback.
val defines = providers.gradleProperty("dart-defines").orNull.orEmpty()
    .split(",").filter { it.isNotBlank() }
    .map { String(Base64.getDecoder().decode(it), Charsets.UTF_8) }
fun onlyValue(key: String) = defines.filter { it.startsWith("$key=") }
    .singleOrNull()?.substringAfter("=")
val stagingBuild = providers.gradleProperty("ginataStaging").orNull == "true" ||
    defines.any {
        it.startsWith("API_URL=https://ginata-staging-api.onrender.com/") ||
            it.startsWith("GINATA_ANDROID_CALLBACK=com.ginata.app.staging:") ||
            it == "GINATA_WEB_ORIGIN=https://staging.ginata.co.ke"
    }
if (stagingBuild) {
    require(onlyValue("API_URL") == "https://ginata-staging-api.onrender.com/api/v1" &&
        onlyValue("GINATA_ANDROID_CALLBACK") == "com.ginata.app.staging://login-callback" &&
        (onlyValue("GINATA_WEB_ORIGIN") == "https://staging.ginata.co.ke" ||
            Regex("https://(?:[a-z0-9-]*staging[a-z0-9-]*|codex-staging-ui[.]ginata-application)[.]pages[.]dev")
                .matches(onlyValue("GINATA_WEB_ORIGIN").orEmpty()))) {
        "Staging requires explicit isolated endpoints. Run frontend/scripts/build_staging_android.sh."
    }
}

android {
    namespace = "com.ginata.app.ginata_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.ginata.app.ginata_app"
        if (stagingBuild) applicationIdSuffix = ".staging"
        manifestPlaceholders["ginataLabel"] = if (stagingBuild) "Ginata Staging" else "Ginata"
        manifestPlaceholders["ginataLogin"] = if (stagingBuild) "com.ginata.app.staging" else "com.ginata.app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                null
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
