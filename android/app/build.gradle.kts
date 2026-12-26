import java.util.Properties

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.fnthink.notice"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    // ===== 证书固定（C1 框架，默认关闭）=====
    // 多 pin 用「;」分隔，例如：sha256/AAAA...;sha256/BBBB...
    // 注入方式（任选其一，禁止硬编码进仓库）：
    //   · 环境变量 CERT_PINS / ENABLE_CERT_PINNING（CI 或本地 shell）
    //   · Gradle 参数 -PcertPins=... -PenableCertPinning=true
    // 证书轮换/启用流程见 base.md「10.x 证书固定」。
    val certPins = System.getenv("CERT_PINS")
        ?: (project.findProperty("certPins") as? String)
        ?: ""
    val enableCertPinning = (System.getenv("ENABLE_CERT_PINNING") ?: "")
            .equals("true", ignoreCase = true) ||
        (project.findProperty("enableCertPinning") as? String)
            ?.equals("true", ignoreCase = true) == true

    buildFeatures {
        buildConfig = true
    }

    // 签名守卫的适用面：下面这段在**配置期**执行，若无条件 throw，则任何一次 gradle 调用
    // （PR 门禁 analyze.yml 的 :app:testDebugUnitTest / :app:lintDebug、
    //   仪器测试的 assembleDebugAndroidTest）在没有密钥时都会失败——
    // 而它们根本不产出 release 包，也不需要签名。故只在「本次调用真要打 release 包」时才拦。
    // 判定口径：任务名既像打包（assemble/bundle/build）又像 release；裸 assemble/bundle/build 全量任务同样要求。
    val requestedTasks = gradle.startParameter.taskNames
    val needsReleaseSigning = requestedTasks.any { raw ->
        val t = raw.substringAfterLast(':').lowercase()
        val packaging =
            t.contains("assemble") || t.contains("bundle") || t.contains("package") || t == "build"
        val release = t.contains("release") || t == "build" || t == "assemble" || t == "bundle"
        packaging && release
    }

    signingConfigs {
        create("release") {
            // 1) CI：优先从环境变量读取（由 GitHub Actions secrets 在构建时注入，日志自动脱敏）
            val envStoreFile: String? = System.getenv("KEYSTORE_FILE")
            val envStorePassword: String? = System.getenv("KEYSTORE_PASSWORD")
            val envKeyAlias: String? = System.getenv("KEY_ALIAS")
            val envKeyPassword: String? = System.getenv("KEY_PASSWORD")

            // 2) 本地开发：从被 .gitignore 忽略的 android/key.properties 读取（绝不进版本库）
            val keyPropsFile = rootProject.file("key.properties")
            val props = Properties()
            if (keyPropsFile.exists()) {
                props.load(keyPropsFile.inputStream())
            }
            val propsStoreFile = props.getProperty("storeFile")
            val propsStorePassword = props.getProperty("storePassword")
            val propsKeyAlias = props.getProperty("keyAlias")
            val propsKeyPassword = props.getProperty("keyPassword")

            // 3) 合并：环境变量优先，其次 key.properties
            // ⚠ 空字符串 ≠ null：GitHub Actions secrets 未设置时模板渲染为空字符串 ""
            //   不是 null，Kotlin 的 ?: 不跳过 ""，导致 if 分支误判为"四个都齐了"。
            //   这里用 takeIf { it.isNotBlank() } 让空字符串也当作缺失处理。
            val finalStoreFile = envStoreFile?.takeIf { it.isNotBlank() } ?: propsStoreFile
            val finalStorePassword = envStorePassword?.takeIf { it.isNotBlank() } ?: propsStorePassword
            val finalKeyAlias = envKeyAlias?.takeIf { it.isNotBlank() } ?: propsKeyAlias
            val finalKeyPassword = envKeyPassword?.takeIf { it.isNotBlank() } ?: propsKeyPassword

            // 4) 任一缺失都明确失败，绝不回退到源码中写死的密码
            if (finalStoreFile != null && finalStorePassword != null &&
                finalKeyAlias != null && finalKeyPassword != null) {
                storeFile = file(finalStoreFile)
                storePassword = finalStorePassword
                keyAlias = finalKeyAlias
                keyPassword = finalKeyPassword
                // 签名方案：V1 (JAR) + V2 (APK全文件) + V3 (密钥轮换)
                enableV1Signing = true
                enableV2Signing = true
                enableV3Signing = true
            } else if (needsReleaseSigning) {
                throw GradleException(
                    "未找到发布签名配置，构建已中止。请二选一：\n" +
                    "  · 本地：在 android/key.properties 中填写 storeFile / storePassword / keyAlias / keyPassword（该文件已被 .gitignore 忽略）；\n" +
                    "  · CI：设置环境变量 KEYSTORE_FILE / KEYSTORE_PASSWORD / KEY_ALIAS / KEY_PASSWORD。\n" +
                    "禁止将任何密钥明文写入被 git 跟踪的源文件。"
                )
            } else {
                // 不产出 release 包的调用（测试 / lint / IDE 同步）放行，但留下可见痕迹：
                // 一旦有人在此环境下打 release，上面那条分支会立刻拦住。
                logger.warn(
                    "未找到发布签名配置：本次调用（${requestedTasks.joinToString(" ")}）" +
                        "不涉及 release 打包，继续执行。"
                )
            }
        }
    }

    // 兜底守卫：不依赖上面的任务名启发式。真正打 release 包之前再确认签名有效，
    // 守住「未签名包绝不静默归档」这条底线。
    // ⚠ 必须惰性挂载：`tasks.matching{}` 会**立即实体化**被匹配的任务，实测在
    //   :app:testDebugUnitTest 这类无关调用里也会强建 assembleRelease，
    //   既触发本守卫误报，又引出 AGP 内部 "KotlinJvmAndroidCompilation 'release' not found"。
    //   故用 afterEvaluate + findByName（不存在则跳过，且不强迫创建）。
    afterEvaluate {
        tasks.findByName("packageRelease")?.doFirst {
            val cfg = signingConfigs.getByName("release")
            if (cfg.storeFile == null || !cfg.storeFile!!.exists()) {
                throw GradleException(
                    "release 打包前校验失败：签名配置为空（storeFile 缺失或不存在）。" +
                        "请提供 KEYSTORE_FILE / KEYSTORE_PASSWORD / KEY_ALIAS / KEY_PASSWORD，" +
                        "或本地 android/key.properties。"
                )
            }
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_21
        targetCompatibility = JavaVersion.VERSION_21
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.fnthink.notice"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = 37
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // 证书固定：多 pin 用「;」分隔注入 BuildConfig，空值不启用；
        // Debug 构建在 buildTypes 中强制关闭（见下方 debug 块）。
        buildConfigField(
            "String",
            "CERT_PINS",
            "\"${certPins.replace("\\", "\\\\").replace("\"", "\\\"")}\"",
        )
        buildConfigField("boolean", "ENABLE_CERT_PINNING", enableCertPinning.toString())

        // N7 诊断模式产品化：诊断日志开关已由编译期 BuildConfig.DIAG_MERGE_LOGS
        // 改为运行时 DiagLog（「更多」页连点版本号 7 次切换，见 DiagLog.kt）

        // 按 Flutter --target-platform 动态设置 ABI 过滤
        // 单架构包必须纯净，只含一种 .so，不得混入其他架构的第三方库！
        // 检测优先级：环境变量 > Flutter Gradle 属性 > 多架构回退
        // ⚠ Flutter 3.47 传的是 -Ptarget-platform=android-arm64（带横线！），
        //   不是 flutter.targetPlatform 也不是 FLUTTER_TARGET_PLATFORM。
        ndk {
            abiFilters.clear()
            val envTarget = System.getenv("FLUTTER_TARGET_PLATFORM")
            val flutterTarget = project.findProperty("target-platform") as? String
            val targetPlatform = envTarget ?: flutterTarget ?: ""
            when {
                targetPlatform.contains("arm64") && !targetPlatform.contains(",") -> {
                    abiFilters.add("arm64-v8a")
                    println("[abiFilter] single-arch arm64-v8a")
                }
                targetPlatform.contains("x64") && !targetPlatform.contains(",") -> {
                    abiFilters.add("x86_64")
                    println("[abiFilter] single-arch x86_64")
                }
                targetPlatform.contains("arm") && !targetPlatform.contains("arm64") && !targetPlatform.contains(",") -> {
                    abiFilters.add("armeabi-v7a")
                    println("[abiFilter] single-arch armeabi-v7a")
                }
                else -> {
                    abiFilters.add("arm64-v8a")
                    abiFilters.add("armeabi-v7a")
                    abiFilters.add("x86_64")
                    // ⚠ 这四行 println 一律用 ASCII：Gradle 的 stdout 是 UTF-8，
                    // 而 Windows 控制台默认代码页是 936（GBK）⇒ 中文会显示成
                    // 「铻嶅悎鍖咃紙鍏ㄦ灦鏋勶級」这类乱码（同一串 UTF-8 字节被按 GBK 解）。
                    // 要么把控制台切到 65001，要么像这里一样别在构建脚本里打非 ASCII。
                    println("[abiFilter] universal (all ABIs)")
                }
            }
        }
    }

    lint {
        // CI 闸门：.github/workflows/analyze.yml 跑 :app:lintDebug，error 即红。
        // baseline 只放过已核对过的误报：预 33 分支上的 UnspecifiedRegisterReceiverFlag
        // （两参调用在 <33 合法且无需导出标志）、以及 Flutter 工具自生成的
        // android/local.properties 反斜杠（该文件不入库、由工具重写，改不了）。
        // 新增 error 不会被 baseline 兜住——「只放已知、不放新账」的棘轮。
        baseline = file("lint-baseline.xml")
        abortOnError = true
        // android/local.properties 由 Flutter 工具生成（Windows 下路径写法必然触发
        // PropertyEscape），且该文件不入库——改不了也不该改，故直接关掉这条检查，
        // 不把它写进 baseline（baseline 里的这条会带上本机绝对路径，换机器就失配）。
        disable += "PropertyEscape"
        // 发布构建已由 ABI/版本双闸门把关，lint 只在显式 lintDebug 时评估
        checkReleaseBuilds = false
    }

    buildTypes {
        debug {
            // 证书固定 Debug 恒关闭：开发期证书变化频繁，避免调试时误断连
            buildConfigField("boolean", "ENABLE_CERT_PINNING", "false")
            // 真机测试包：`-PnoticeTestAppIdSuffix=.devtest`（或环境变量
            // ORG_GRADLE_PROJECT_noticeTestAppIdSuffix）时换一个包名安装，
            // 与官方包并存、互不覆盖；不带这个属性时行为逐字不变（官方包名）。
            (project.findProperty("noticeTestAppIdSuffix") as? String)
                ?.takeIf { it.isNotBlank() }
                ?.let { applicationIdSuffix = it }
        }
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            signingConfig = signingConfigs.getByName("release")
        }
    }

    packaging {
        resources {
            excludes += setOf(
                "META-INF/NOTICE.md",
                "META-INF/LICENSE.md",
            )
        }
    }

    testOptions {
        unitTests {
            // JVM 单测放行 android.util.Log 等框架桩（RuleEngine/FilterEngine 日志路径），
            // 返回默认值而非抛出 "not mocked"
            isReturnDefaultValues = true
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_21
    }
}

dependencies {
    implementation("com.squareup.okhttp3:okhttp:5.5.1")
    implementation("com.tencent.bugly:crashreport:4.1.9.7")
    implementation("com.sun.mail:android-mail:1.6.8")
    implementation("com.sun.mail:android-activation:1.6.8")
    // 原生端加密存储（C2）：主密钥 alias 与 `EncryptedSharedPreferences` 的算法必须与
    // flutter_secure_storage 那侧一致，才能跨端读同一份数据。
    // ⚠ 2026-10-20 现读更正（T162 批次 E-2）：那句「与 flutter_secure_storage 同源同版本」
    // 已经过期 —— 插件 10.x 起**自带一份 vendored 拷贝**（`com.it_nomads.…crypto.MasterKey`／
    // `EncryptedSharedPreferences`）、改用 `tink-android`，**不再依赖这个 androidx 构件**；
    // 两端互通靠的是**约定**（默认 alias `_androidx_security_master_key_` ＋ AES256-SIV 键名／
    // AES256-GCM 值），不是共享同一个库 ⇒ 本行这个版本号只管本仓自己这一份 SecurePrefs。
    implementation("androidx.security:security-crypto:1.1.0")
    // 幻念推送身份密钥（T26）：Android 平台的 Ed25519 要 API 30+，而 minSdk 是 24。
    // 30 以下用这把纯 Java 实现签名/验签，私钥仍由 KeyStore 里不可导出的 AES-GCM 密钥包裹后落盘。
    // 只依赖它做曲线算术，不引整套 provider（BouncyCastle 为数 MB，为一个算法不值得）。
    implementation("net.i2p.crypto:eddsa:0.3.0")
    // 幻念推送"被杀之后还有人去问一次"（T33 第二片 / §4-9）：闹钟到点之后交给 WorkManager 执行一轮。
    // 必须自己声明：pub 插件 workmanager_android 把它写成 implementation（不外泄给 app 编译类路径），
    // 版本与 workmanager_android 0.10.10 锁在同一档（2.11.2），否则同一个进程里出现两套 androidx.work
    // 就是这个类找不到。workmanager_android 0.10.10 的 android/build.gradle 仍声明 2.11.2，
    // 2.12.0 会被 test/architecture/workmanager_dependency_guard_test.dart 拦下。
    implementation("androidx.work:work-runtime:2.11.2")
    // 原生侧单元测试（如验证码提取 SmsDispatcher.extractCode）
    testImplementation("junit:junit:4.13.2")
    // JVM 单测无 Android 的 org.json 桩可用，引入真实实现供 RuleEngine/WebhookPayloadBuilder 测试
    testImplementation("org.json:json:20261213")
    // 仪表测试（androidTest）：更新包完整性校验需真实 Context 的正/负例
    // 版本受项目既有约束限制（androidx.test:runner 被 strictly 1.3.0 锁定），勿随意升级
    androidTestImplementation("androidx.test.ext:junit:1.1.3")
    androidTestImplementation("androidx.test:runner:1.3.0")
    androidTestImplementation("androidx.test:core:1.3.0")
}

flutter {
    source = "../.."
}
