import java.util.Base64
import java.util.Properties
import java.net.URI

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Deliberately opt-in: no key is generated or automatically discovered.
val signingPropertiesPath = System.getenv("KUAITU_SIGNING_PROPERTIES")
val releaseSigning = signingPropertiesPath?.let { path ->
    Properties().apply { file(path).inputStream().use { load(it) } }
}

android {
    namespace = "com.kuaintu.kuaintu_rider"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.kuaintu.kuaintu_rider"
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

    buildTypes {
        release {
            // Missing credentials must never silently select the Debug key.
            signingConfig = null
        }
    }

    if (releaseSigning != null) {
        val required = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
        require(required.all { !releaseSigning.getProperty(it).isNullOrBlank() }) {
            "Release signing properties are incomplete."
        }
        val keyFile = file(releaseSigning.getProperty("storeFile"))
        require(keyFile.isFile) { "Release keystore does not exist." }
        val riderRelease = signingConfigs.create("riderRelease") {
            storeFile = keyFile
            storePassword = releaseSigning.getProperty("storePassword")
            keyAlias = releaseSigning.getProperty("keyAlias")
            keyPassword = releaseSigning.getProperty("keyPassword")
        }
        buildTypes.getByName("release").signingConfig = riderRelease
    }
}

val validateRiderRelease by tasks.registering {
    doLast {
        val defines = (project.findProperty("dart-defines") as? String).orEmpty()
            .split(',').filter { it.isNotBlank() }.associate {
                val pair = String(Base64.getDecoder().decode(it), Charsets.UTF_8).split('=', limit = 2)
                pair[0] to pair.getOrElse(1) { "" }
            }
        val uri = runCatching { URI(defines["API_BASE_URL"].orEmpty()) }.getOrNull()
        val host = uri?.host?.lowercase()
        require(uri != null && uri.scheme == "https" &&
            host in setOf("rider-test.ssszhuo.com", "fresh.ssszhuo.com") &&
            uri.userInfo == null && uri.rawQuery == null && uri.rawFragment == null &&
            uri.path.orEmpty().isEmpty() && (uri.port == -1 || uri.port == 443)) {
            "Release requires an approved HTTPS API_BASE_URL (no local/IP/HTTP fallback)."
        }
        require(host != "fresh.ssszhuo.com" || defines["ALLOW_PRODUCTION_API"] == "true") {
            "Production API requires explicit approval; use the independent test host for diagnostics."
        }
        require(releaseSigning != null || System.getenv("KUAITU_ALLOW_UNSIGNED_RELEASE") == "1") {
            "No Release signing configured. For unsigned local inspection only, set KUAITU_ALLOW_UNSIGNED_RELEASE=1."
        }
        if (releaseSigning == null) logger.warn("UNSIGNED RELEASE: cannot install or submit this artifact.")
        if (releaseSigning != null) {
            require(listOf("PRIVACY_POLICY_URL", "USER_TERMS_URL").all { key ->
                val document = runCatching { URI(defines[key].orEmpty()) }.getOrNull()
                document?.scheme == "https" && !document.host.isNullOrBlank() &&
                    document.host.contains('.') && !document.host.endsWith(".local") &&
                    !document.host.matches(Regex("[0-9.]+")) &&
                    document.userInfo == null && (document.port == -1 || document.port == 443)
            } && !defines["LEGAL_DOCUMENT_VERSION"].isNullOrBlank()) {
                "Signed Release requires confirmed HTTPS privacy/terms URLs and a document version."
            }
        }
        if (listOf("PRIVACY_POLICY_URL", "USER_TERMS_URL", "LEGAL_DOCUMENT_VERSION")
                .any { defines[it].isNullOrBlank() }) {
            logger.warn("Legal documents are not configured: App onboarding remains disabled.")
        }
    }
}
tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    dependsOn(validateRiderRelease)
}

dependencies {
    // Keep aligned with geolocator_android's current transitive dependency.
    implementation("com.google.android.gms:play-services-location:21.2.0")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
