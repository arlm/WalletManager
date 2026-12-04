plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.compose.compiler)
}

android {
    namespace = "br.com.alexandremarcondes.walletmanager"
    compileSdk {
        version = release(37) { minorApiLevel = 1 }
    }

    android.buildFeatures.buildConfig = true

    defaultConfig {
        applicationId = "br.com.alexandremarcondes.walletmanager"
        minSdk = 24
        targetSdk = 37
        versionCode = 1
        versionName = "1.0"

        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        vectorDrawables.useSupportLibrary = true
    }

    buildTypes {
        debug {
            applicationIdSuffix = ".debug"
            versionNameSuffix = "-debug"
        }
        release {
            isMinifyEnabled = false
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        viewBinding = true
        compose = true
    }

    sourceSets.getByName("test").resources.directories.add("../../test-vectors")
    sourceSets.getByName("androidTest").assets.srcDir("../../test-vectors")

    packaging {
        resources {
            excludes += "/META-INF/{AL2.0,LGPL2.1}"
        }
    }
}

composeCompiler {
    reportsDestination = layout.buildDirectory.dir("compose_compiler")
}

dependencies {
    implementation(libs.camera.camera2)
    implementation(libs.camera.lifecycle)
    implementation(libs.camera.view)
    implementation(kotlin("reflect"))

    implementation(libs.bundles.android.core)
    implementation(libs.bundles.android.activity)
    implementation(libs.bundles.android.navigation)
    implementation(libs.bundles.android.lifecycle)

    implementation(libs.bundles.android.material.core)
    implementation(libs.bundles.android.material.icons)
    implementation(libs.bundles.android.material.material3)

    implementation(libs.bundles.android.compose.core)
    implementation(libs.lifecycle.viewmodel.compose)
    implementation(libs.compose.livedata)
    implementation(libs.activity.compose)
    implementation(libs.splashscreen.core)

    testImplementation(libs.bundles.tests.core)
    androidTestImplementation(libs.bundles.android.tests)

    debugImplementation(libs.bundles.android.compose.tooling)

    implementation(libs.glide)
    implementation(libs.bouncycastle)
    implementation(libs.zxing.core)
}
