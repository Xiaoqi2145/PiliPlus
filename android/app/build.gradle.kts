import com.android.build.gradle.internal.api.ApkVariantOutputImpl
import org.jetbrains.kotlin.konan.properties.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val agpMajorVersion = com.android.Version.ANDROID_GRADLE_PLUGIN_VERSION
    .substringBefore('.')
    .toInt()
val builtInKotlinProperty = providers.gradleProperty("android.builtInKotlin").orNull
val isBuiltInKotlinEnabled = agpMajorVersion >= 9 &&
        (builtInKotlinProperty == null || builtInKotlinProperty.toBoolean())
if (!isBuiltInKotlinEnabled) {
    apply(plugin = "org.jetbrains.kotlin.android")
}

android {
    namespace = "com.example.piliplus"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_21
        targetCompatibility = JavaVersion.VERSION_21
    }

    defaultConfig {
        applicationId = "com.example.piliplus"
        minSdk = flutter.minSdkVersion
        targetSdk = 37
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    packagingOptions.jniLibs.useLegacyPackaging = true

    val keyProperties = Properties().also {
        val properties = rootProject.file("key.properties")
        if (properties.exists())
            it.load(properties.inputStream())
    }

    val config = keyProperties.getProperty("storeFile")?.let {
        signingConfigs.create("release") {
            storeFile = file(it)
            storePassword = keyProperties.getProperty("storePassword")
            keyAlias = keyProperties.getProperty("keyAlias")
            keyPassword = keyProperties.getProperty("keyPassword")
            enableV1Signing = true
            enableV2Signing = true
        }
    }

    buildFeatures {
        if (project.hasProperty("dev")) {
            resValues = true
        }
    }

    buildTypes {
        all {
            signingConfig = config ?: signingConfigs["debug"]
        }
        release {
            if (project.hasProperty("dev")) {
                applicationIdSuffix = ".dev"
                resValue(
                    type = "string",
                    name = "app_name",
                    value = "PiliPlus dev",
                )
            }
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
        debug {
            applicationIdSuffix = ".debug"
        }
    }

    applicationVariants.all {
        val variant = this
        variant.outputs.forEach { output ->
            (output as ApkVariantOutputImpl).versionCodeOverride = flutter.versionCode
        }
    }
}

// Rebuild only the mpv player core; the existing verified media_kit JAR
// supplies FFmpeg, dav1d, libass and libplacebo for each target ABI.
val coreDir = layout.buildDirectory.dir("pilimpv").get().asFile
val mpvSource = rootProject.file("mpv")
val mediaJars = rootProject.layout.buildDirectory.dir("media_kit_libs_android_video/output")
val sdkDir = androidComponents.sdkComponents.sdkDirectory.get().asFile
val platforms = providers.gradleProperty("target-platform").getOrElse("android-arm,android-arm64,android-x64")
val buildPlayerCore = tasks.register<Exec>("buildPlayerCore") {
    inputs.files(fileTree(mpvSource) { include("*.py", "*.patch", "*.h") })
    inputs.dir(mediaJars)
    inputs.property("platforms", platforms)
    inputs.property("ndk", flutter.ndkVersion)
    outputs.dir(coreDir.resolve("jni"))
    workingDir(coreDir)
    doFirst { coreDir.mkdirs() }
    commandLine(
        if (System.getProperty("os.name").startsWith("Windows")) "python" else "python3",
        mpvSource.resolve("build.py"), sdkDir, flutter.ndkVersion, mediaJars.get().asFile, platforms,
    )
}
android.sourceSets.getByName("main").jniLibs.srcDir(coreDir.resolve("jni"))
tasks.named("preBuild").configure { dependsOn(buildPlayerCore) }

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_21
    }
}

flutter {
    source = "../.."
}
