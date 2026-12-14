plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

fun resolveSetting(name: String): String? =
    (project.findProperty(name) as? String)?.takeIf { it.isNotBlank() }
        ?: System.getenv(name)?.takeIf { it.isNotBlank() }

val playhouseUrl = resolveSetting("PLAYHOUSE_URL")
    ?: "https://jokjabre.github.io/Playhouse/?tv=1"
val escapedPlayhouseUrl = playhouseUrl.replace("\\", "\\\\").replace("\"", "\\\"")

val keystorePath = resolveSetting("ANDROID_KEYSTORE_PATH")
val keystorePass = resolveSetting("ANDROID_KEYSTORE_PASS")
val keyAliasValue = resolveSetting("ANDROID_KEY_ALIAS")
val keyPassValue = resolveSetting("ANDROID_KEY_PASS")
val hasReleaseSigning = !keystorePath.isNullOrBlank() &&
    !keystorePass.isNullOrBlank() &&
    !keyAliasValue.isNullOrBlank() &&
    !keyPassValue.isNullOrBlank() &&
    file(keystorePath).exists()

android {
    namespace = "com.playhouse.tv"
    compileSdk = 34

    defaultConfig {
        applicationId = "com.playhouse.tv"
        minSdk = 26
        targetSdk = 34
        versionCode = 1
        versionName = "1.0.0"

        buildConfigField("String", "PLAYHOUSE_URL", "\"$escapedPlayhouseUrl\"")
    }

    buildFeatures {
        buildConfig = true
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = file(keystorePath!!)
                storePassword = keystorePass
                keyAlias = keyAliasValue
                keyPassword = keyPassValue
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            isShrinkResources = false
            if (hasReleaseSigning) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }
}

dependencies {
    implementation("androidx.core:core-ktx:1.13.1")
    implementation("androidx.appcompat:appcompat:1.7.0")
}
