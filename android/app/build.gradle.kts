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

// Le cœur Rust contient llama.cpp (C++) et dépend de libc++_shared.so, que Gradle
// n'ajoute pas tout seul : sans elle, le cœur ne se charge pas et l'appli reste
// bloquée sur l'écran de lancement. On la copie depuis le NDK pour chaque processeur.
// Chemin fixe (File) : le SourceSet d'Android refuse un Provider.
val bibliothequesCpp: File = layout.buildDirectory.dir("bibliotheques-cpp").get().asFile
val copierLibcxx = tasks.register("copierLibcxx") {
    val ndk = android.ndkDirectory
    val sortie = bibliothequesCpp
    doLast {
        val processeurs = mapOf(
            "arm64-v8a" to "aarch64-linux-android",
            "armeabi-v7a" to "arm-linux-androideabi",
            "x86_64" to "x86_64-linux-android",
        )
        val prebuilt = ndk.resolve("toolchains/llvm/prebuilt").listFiles()?.firstOrNull()
            ?: throw GradleException("NDK introuvable : ${ndk}")
        for ((abi, triplet) in processeurs) {
            val source = prebuilt.resolve("sysroot/usr/lib/$triplet/libc++_shared.so")
            if (!source.exists()) throw GradleException("libc++_shared.so absente : $source")
            val dossier = sortie.resolve(abi)
            dossier.mkdirs()
            source.copyTo(dossier.resolve("libc++_shared.so"), overwrite = true)
        }
    }
}
android.sourceSets.getByName("main").jniLibs.srcDir(bibliothequesCpp)
tasks.named("preBuild") { dependsOn(copierLibcxx) }

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
