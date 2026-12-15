plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.atelierroman.atelier_roman"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.atelierroman.atelier_roman"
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
    }

    // Signature des versions publiées : la clé vient des variables d'environnement
    // (secrets GitHub dans la CI). Sans elles, on signe avec la clé de débogage.
    val cleSignature = System.getenv("ANDROID_KEYSTORE_PATH")
    signingConfigs {
        if (cleSignature != null) {
            create("publication") {
                storeFile = file(cleSignature)
                storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("ANDROID_KEY_ALIAS") ?: "atelier-roman"
                keyPassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (cleSignature != null) "publication" else "debug")
            // La version publiée ne vise que les appareils 64 bits ARM (tous les téléphones et
            // tablettes récents) : sans ce filtre, la dictée hors ligne ajouterait ses
            // bibliothèques pour quatre processeurs et l'APK grossirait inutilement.
            ndk { abiFilters += listOf("arm64-v8a") }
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
