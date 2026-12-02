plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    // [Firebase/Gradle] Processa android/app/google-services.json para gerar recursos FCM no APK.
    id("com.google.gms.google-services")
}

android {
    namespace = "com.aquisio.aquisio_mobile"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // [Firebase/AppId] Pacote oficial vinculado no projeto aquisio-tech do Firebase Console.
        applicationId = "br.com.aquisio.mobile"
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
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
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
    // [Firebase/BOM] Centraliza versões compatíveis dos SDKs nativos de mensageria FCM.
    implementation(platform("com.google.firebase:firebase-bom:33.7.0"))
    implementation("com.google.firebase:firebase-messaging")
}

// [Build/Windows] Contorna erro de arquivos somente-leitura nos intermediários de assets no Windows durante rebuild.
afterEvaluate {
    tasks.matching { it.name.startsWith("cleanMerge") && it.name.endsWith("Assets") }.configureEach {
        enabled = false
    }
    tasks.matching { it.name.startsWith("compileFlutterBuild") }.configureEach {
        doFirst {
            rootProject.file("../assets").walkTopDown().forEach { file ->
                if (file.isFile && !file.canWrite()) {
                    file.setWritable(true)
                }
            }
            layout.buildDirectory.dir("intermediates/flutter").get().asFile
                .takeIf { it.exists() }
                ?.walkTopDown()
                ?.forEach { file ->
                    if (file.isFile && !file.canWrite()) {
                        file.setWritable(true)
                    }
                }
        }
    }
}

