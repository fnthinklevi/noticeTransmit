# mobile_scanner 7.5.1（vendored 补丁）

来源：`mobile_scanner: 7.5.1`（pub.dev，上游仓库 <https://github.com/juliansteenbakker/mobile_scanner>）。
`pubspec.yaml` 里用 `dependency_overrides` 指向本目录；上游修复后删除 override 与本目录。

## 为什么 vendor

上游 `android/proguard-rules.pro` 用 4 条粗粒度 `-keep` 把整套 ML Kit 钉死进 release dex：

```
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_barcode.* { *; }
-keep class com.google.android.libraries.barhopper.* { *; }
-keep class com.google.photos.* { *; }
```

实测（7.5.1 + `com.google.mlkit:barcode-scanning:17.3.0`）这会让两套 barcode 实现同时
原样保留：bundled 模式运行时只走 `barcode-scanning` + 反射加载
`ThickBarcodeScannerCreator`，但 GMS 动态下载那套 `mlkit_vision_barcode.*`（684 个类）
和 `com.google.mlkit.*` 里的 model/未用公共类全被保名保成员，R8 既裁不掉也改不了名。

## 改了什么

1. `android/proguard-rules.pro`：收窄为运行期真正按类名/JNI 反射的入口：
   - manifest meta-data 里按类名实例化的 3 个 Firebase `ComponentRegistrar`：
     `com.google.mlkit.vision.barcode.internal.BarcodeRegistrar`、
     `com.google.mlkit.vision.common.internal.VisionCommonRegistrar`、
     `com.google.mlkit.common.internal.CommonComponentRegistrar`（保类名 + 无参构造）；
   - `com.google.mlkit.vision.barcode.bundled.internal.ThickBarcodeScannerCreator`
     （`zzo` 用字符串类名走 `DynamiteModule.instantiate` 反射加载，保类名 + 无参构造）；
   - `com.google.android.libraries.barhopper.*`（`libbarhopper_v3.so` 通过 JNI 按类名/
     成员名访问的 5 个类，保全部成员）；
   - 原样保留上游的 `Enum` 成员规则。
   - 三个 registrar 与 `ThickBarcodeScannerCreator` 的构造/成员保持方法由
     `play-services-mlkit-barcode-scanning` 的接口调用链保证；`barcode-scanning`
     AAR 自带的 proto 字段规则（`zzh` 子类）仍由 AGP 自动合并，未动。
2. `pubspec.yaml`：删掉 pub 发布用的 `screenshots` 段，`platforms` 只留 `android`
   （本仓库只构建 Android；未复制 `darwin/`、`example/`、`test/`）。
3. `lib/` 与 `android/` 源码相对上游 7.5.1 零改动，只改上述 `proguard-rules.pro`。

## 实测效果（1.6.12+209 → 1.6.12+210，arm64 release 单架构）

| 指标 | 209（上游规则） | 210（本补丁） | 差 |
|---|---:|---:|---:|
| APK 字节 | 38,512,890 | 38,414,756 | **−98,134（−0.25%）** |
| classes.dex 未压缩 | 6,587,724 | 6,287,060 | −300,664 |
| classes.dex 压缩后 | 2,816,605 | 2,732,233 | −84,372 |
| dex 定义类数 | 7,616 | 6,867 | **−749** |

公开的 `com.google.mlkit.*` 从「全部保名」变为只留反射入口，其余被 R8 改名/合并/裁掉；
`mlkit_vision_barcode.*` 684 个类不再原样保留。`lib/`、`.so`、tflite 模型与 209 完全一致
（`libbarhopper_v3.so` 4,946,720 B + 3 个 tflite 模型 880,888 B 是 bundled QR 解码器本体，
`zza.zzd()` 初始化时无条件打开三个模型，不能删）。

`build/app/outputs/mapping/release/` 实测保留入口（见 210 构建产物）：
`BarcodeRegistrar` / `VisionCommonRegistrar` / `CommonComponentRegistrar` /
`ThickBarcodeScannerCreator`（类名 + `<init>` 未改名）、`barhopper.*` 5 个类的类名与全部
字段/方法未改名、`ModuleDescriptor` 与 `GoogleApiActivity` / `MlKitInitProvider` /
`MlKitComponentDiscoveryService` 仍在；`configuration.txt` 只剩收窄后的规则，构建日志无
R8 Missing class 告警。