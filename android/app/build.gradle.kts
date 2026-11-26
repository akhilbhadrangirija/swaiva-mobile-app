import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing key (D-049). android/key.properties and the keystore it
// names are never committed (see android/key.properties.example). Without
// them a release build falls back to this machine's debug key, which will not
// install over a copy signed with the shared key; tool/build_apk.sh refuses
// to build a release APK that way.
val releaseKeyFile = rootProject.file("key.properties")
val releaseKey = Properties().apply {
    if (releaseKeyFile.exists()) FileInputStream(releaseKeyFile).use { load(it) }
}
val hasReleaseKey = releaseKeyFile.exists()

// Firebase config is never committed. Without google-services.json the app
// still builds and runs; the cloud path reports "not configured" and every
// answer uses the on-device writer or the template answer.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

android {
    namespace = "com.swaiva.swaiva_app"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications needs java.time on older APIs (D-030).
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.swaiva.swaiva_app"
        // Android 11+: required by flutter_edge_ai_litertlm (spec stack table).
        minSdk = 30
        targetSdk = 35
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                storeFile = rootProject.file(releaseKey.getProperty("storeFile"))
                storePassword = releaseKey.getProperty("storePassword")
                keyAlias = releaseKey.getProperty("keyAlias")
                keyPassword = releaseKey.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // On-device Gemma path needs arm64; release APKs are arm64-only
            // (O3). Debug builds keep every ABI for emulators.
            ndk {
                abiFilters += listOf("arm64-v8a")
            }
            signingConfig = signingConfigs.getByName(if (hasReleaseKey) "release" else "debug")
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}

// Release APKs are arm64-only (D-014). `abiFilters` does not strip native
// libraries that some plugin AARs ship for other ABIs, which would let a
// 32-bit-only phone install the app and then crash (Flutter is arm64-only
// here). Exclude them for release variants only; debug keeps every ABI.
androidComponents {
    onVariants(selector().withBuildType("release")) { variant ->
        variant.packaging.jniLibs.excludes.addAll(
            listOf("lib/armeabi-v7a/**", "lib/armeabi/**", "lib/x86/**", "lib/x86_64/**")
        )
    }
}
