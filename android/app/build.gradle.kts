plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

// Assinatura: se o GitHub tiver os secrets ANDROID_KEYSTORE_* (ver android/README.md),
// o APK sai sempre com a mesma chave e atualiza por cima. Sem eles, usa a chave
// de debug do runner (funciona, mas para atualizar e preciso desinstalar antes).
val keystoreFile = System.getenv("ANDROID_KEYSTORE_FILE")?.let { file(it) }

android {
    namespace = "io.github.caiosalt.concord"
    compileSdk = 35

    defaultConfig {
        applicationId = "io.github.caiosalt.concord"
        minSdk = 26
        targetSdk = 35
        versionCode = (System.getenv("VERSION_CODE") ?: "1").toInt()
        versionName = System.getenv("VERSION_NAME") ?: "1.0.0"
    }

    signingConfigs {
        if (keystoreFile != null && keystoreFile.exists()) {
            create("release") {
                storeFile = keystoreFile
                storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("ANDROID_KEY_ALIAS")
                keyPassword = System.getenv("ANDROID_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
}

dependencies {
    implementation("androidx.core:core-ktx:1.13.1")
    implementation("androidx.activity:activity-ktx:1.9.3")
}
