import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The owner's own key, described in android/key.properties. It is never committed.
val ownKey = rootProject.file("key.properties").takeIf { it.exists() }?.let { file ->
    Properties().apply { file.reader().use { load(it) } }
}

android {
    namespace = "com.faresaltaifi.muath_alsuraihi"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // The same identifier as the iOS app. It cannot change after publishing.
        applicationId = "com.faresaltaifi.muathalsuraihi"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = maxOf(24, flutter.minSdkVersion)
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Packages bring libraries for every processor. Keep only those the app itself is
    // built for, or the APK installs on phones where it cannot start.
    val abis = mapOf("android-arm" to "armeabi-v7a", "android-arm64" to "arm64-v8a", "android-x64" to "x86_64")
    val targets = (project.findProperty("target-platform") as String?)?.split(',')?.mapNotNull { abis[it] }
    if (targets != null) {
        packaging.jniLibs.excludes += (abis.values + "x86" - targets.toSet()).map { "lib/$it/**" }
    }

    signingConfigs {
        if (ownKey != null) create("own") {
            storeFile = file(ownKey.getProperty("storeFile"))
            storePassword = ownKey.getProperty("storePassword")
            keyAlias = ownKey.getProperty("keyAlias")
            keyPassword = ownKey.getProperty("keyPassword") ?: ownKey.getProperty("storePassword")
        }
    }

    buildTypes {
        release {
            // Without the owner's key the build is a trial, which Google Play refuses.
            signingConfig = signingConfigs.getByName(if (ownKey != null) "own" else "debug")
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}
