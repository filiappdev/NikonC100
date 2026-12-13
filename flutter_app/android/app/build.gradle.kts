import com.android.build.api.dsl.ApplicationExtension
import java.io.FileInputStream
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.Properties
import java.util.TimeZone
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = listOf(
    file("keystore.properties"),
    rootProject.file("keystore.properties"),
    rootProject.file("key.properties"),
).firstOrNull { it.exists() }

if (keystorePropertiesFile != null) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

fun resolveIncrementalVersionCode(): Int {
    val envBuild = System.getenv("BUILD_NUMBER")?.toLongOrNull()
    val flutterCode = flutter.versionCode.toLong()
    val epochMinutes = System.currentTimeMillis() / 60000L
    val chosen = when {
        envBuild != null && envBuild > 0L -> envBuild
        flutterCode > 1L -> flutterCode
        else -> epochMinutes
    }
    return chosen.coerceAtMost(2100000000L).toInt()
}

fun resolveTimestampVersionName(): String {
    val envName = System.getenv("VERSION_NAME")?.trim()
    if (!envName.isNullOrEmpty()) return envName
    val flutterName = flutter.versionName.trim()
    if (flutterName.isNotEmpty() && flutterName != "1.0.0") return flutterName
    val fmt = SimpleDateFormat("yyMMddHHmm", Locale.US).apply {
        timeZone = TimeZone.getTimeZone("UTC")
    }
    return "1.0.${fmt.format(Date())}"
}

extensions.configure<ApplicationExtension> {
    namespace = "com.filiappdev.app.rilievonic100.android"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.filiappdev.app.rilievonic100.android"
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = flutter.targetSdkVersion
        versionCode = resolveIncrementalVersionCode()
        versionName = resolveTimestampVersionName()
    }

    signingConfigs {
        val storeFileName = keystoreProperties.getProperty("storeFile")?.trim()
        val resolvedStoreFile = if (!storeFileName.isNullOrEmpty()) {
            listOf(file(storeFileName), rootProject.file(storeFileName), file("release.keystore"))
                .firstOrNull { it.exists() }
        } else {
            null
        }
        if (resolvedStoreFile != null) {
            create("release") {
                storeFile = resolvedStoreFile
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                    ?: keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
                ?: signingConfigs.getByName("debug")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
    }
}

flutter {
    source = "../.."
}
