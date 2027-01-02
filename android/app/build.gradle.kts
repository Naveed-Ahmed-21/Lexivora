import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Only apply Google Services when real Firebase config is present locally so
// builds without gitignored google-services.json keep working in guest mode.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.isFile) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

fun signingProp(propKey: String, envKey: String): String? {
    val fromFile = keystoreProperties.getProperty(propKey)?.trim()
    if (!fromFile.isNullOrEmpty()) return fromFile
    val fromEnv = System.getenv(envKey)?.trim()
    return if (fromEnv.isNullOrEmpty()) null else fromEnv
}

val releaseStoreFilePath = signingProp("storeFile", "ANDROID_KEYSTORE_PATH")
val releaseStorePassword = signingProp("storePassword", "ANDROID_KEYSTORE_PASSWORD")
val releaseKeyAlias = signingProp("keyAlias", "ANDROID_KEY_ALIAS")
val releaseKeyPassword = signingProp("keyPassword", "ANDROID_KEY_PASSWORD")

val releaseStoreFile = releaseStoreFilePath?.let { path ->
    val candidate = file(path)
    if (candidate.isAbsolute) candidate else rootProject.file(path)
}

val missingReleaseSigningFields = buildList {
    if (releaseStoreFilePath == null) {
        add("storeFile / ANDROID_KEYSTORE_PATH")
    } else if (releaseStoreFile == null || !releaseStoreFile.isFile) {
        add("storeFile (file not found)")
    }
    if (releaseStorePassword == null) add("storePassword / ANDROID_KEYSTORE_PASSWORD")
    if (releaseKeyAlias == null) add("keyAlias / ANDROID_KEY_ALIAS")
    if (releaseKeyPassword == null) add("keyPassword / ANDROID_KEY_PASSWORD")
}
val hasReleaseSigning = missingReleaseSigningFields.isEmpty()

android {
    namespace = "com.naveed.lexivora"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.naveed.lexivora"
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

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = releaseStoreFile!!
                storePassword = releaseStorePassword!!
                keyAlias = releaseKeyAlias!!
                keyPassword = releaseKeyPassword!!
            }
        }
    }

    buildTypes {
        debug {
            signingConfig = signingConfigs.getByName("debug")
        }
        release {
            // R8 shrinking remains disabled until Firebase, flutter_local_notifications,
            // flutter_tts, and speech_to_text reflection paths are smoke-tested on device.
            isMinifyEnabled = false
            isShrinkResources = false
            if (hasReleaseSigning) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
        // Separate, explicit direct-install build type for sideload testing and
        // non-Play-Store submission (DEBUG-SIGNED / non-debuggable AOT release).
        // Kept strictly separate from `release`, which stays protected by the
        // fail-closed production signing guard below.
        create("directInstall") {
            initWith(getByName("release"))
            isDebuggable = false
            isMinifyEnabled = false
            isShrinkResources = false
            signingConfig = signingConfigs.getByName("debug")
            matchingFallbacks += listOf("release")
        }
    }
}

gradle.taskGraph.whenReady {
    val requiresReleaseSigning = allTasks.any { task ->
        val n = task.name.lowercase()
        task.project == project &&
            (n == "assemblerelease" ||
                n == "bundlerelease" ||
                n == "packagerelease" ||
                n == "signreleasebundle" ||
                n == "validatesigningrelease")
    }
    if (requiresReleaseSigning && !hasReleaseSigning) {
        throw GradleException(
            "Production release signing is not configured. Missing: " +
                missingReleaseSigningFields.joinToString(", ") +
                ". Copy android/key.properties.example to android/key.properties " +
                "(gitignored) or set ANDROID_KEYSTORE_PATH, ANDROID_KEYSTORE_PASSWORD, " +
                "ANDROID_KEY_ALIAS, and ANDROID_KEY_PASSWORD. " +
                "Debug signing is never used for release builds."
        )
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
