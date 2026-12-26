plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

val receiverVersionCode = (System.getenv("ANDROID_VERSION_CODE")?.toIntOrNull() ?: 1).coerceAtLeast(1)
val receiverVersionName = System.getenv("ANDROID_VERSION_NAME")?.takeIf { it.isNotBlank() } ?: "1.0.0"
val ksPath = System.getenv("ANDROID_KEYSTORE_PATH")?.takeIf { it.isNotBlank() }
val ksPass = System.getenv("ANDROID_KEYSTORE_PASS")?.takeIf { it.isNotBlank() }
val ksAlias = System.getenv("ANDROID_KEY_ALIAS")?.takeIf { it.isNotBlank() }
val keyPass = System.getenv("ANDROID_KEY_PASS")?.takeIf { it.isNotBlank() } ?: ksPass

android {
    namespace = "com.playhouse.receiver"
    compileSdk = 34

    defaultConfig {
        applicationId = "com.playhouse.receiver"
        minSdk = 24
        targetSdk = 34
        versionCode = receiverVersionCode
        versionName = receiverVersionName

        ndk {
            abiFilters += listOf("armeabi-v7a", "arm64-v8a")
        }
    }

    signingConfigs {
        if (ksPath != null && ksPass != null && ksAlias != null) {
            create("release") {
                storeFile = file(ksPath)
                storePassword = ksPass
                keyAlias = ksAlias
                keyPassword = keyPass
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        }
        debug {
            isMinifyEnabled = false
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }

    buildFeatures {
        viewBinding = false
    }

    packaging {
        resources {
            excludes += setOf("/META-INF/{AL2.0,LGPL2.1}")
        }
    }
}

dependencies {
    implementation("androidx.core:core-ktx:1.13.1")
    implementation("androidx.appcompat:appcompat:1.7.0")
    implementation("io.getstream:stream-webrtc-android:1.1.3")
}
