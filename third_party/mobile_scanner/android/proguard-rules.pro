# PATCH(fnthink)：上游 7.5.1 的原始规则是四条粗粒度 -keep：
#   -keep class com.google.mlkit.** { *; }
#   -keep class com.google.android.gms.internal.mlkit_vision_barcode.* { *; }
#   -keep class com.google.android.libraries.barhopper.* { *; }
#   -keep class com.google.photos.* { *; }
# 其中前两条会把两套 barcode 实现整包钉死进 release dex：bundled 模式实际只走
# barcode-scanning:17.3.0 + ThickBarcodeScannerCreator，而
# mlkit_vision_barcode.*（GMS 动态下载那套，684 个类）与 mlkit 里的 model/未用
# 公共类都被原样保留、连改名都做不到。实测仅保留运行期真正按类名/JNI 反射的入口，
# 其余交给 R8 裁剪与混淆。详见 third_party/mobile_scanner/PATCHES.md。

# manifest meta-data（com.google.firebase.components:<类名>）里按类名反射实例化的
# Firebase ComponentRegistrar。
-keep class com.google.mlkit.vision.barcode.internal.BarcodeRegistrar { <init>(); }
-keep class com.google.mlkit.vision.common.internal.VisionCommonRegistrar { <init>(); }
-keep class com.google.mlkit.common.internal.CommonComponentRegistrar { <init>(); }

# bundled 实现入口：zzo 用字符串
# "com.google.mlkit.vision.barcode.bundled.internal.ThickBarcodeScannerCreator"
# 走 DynamiteModule.instantiate 反射加载。
-keep class com.google.mlkit.vision.barcode.bundled.internal.ThickBarcodeScannerCreator { <init>(); }

# libbarhopper_v3.so 通过 JNI 按类名/成员名访问这 5 个类（含字段读写）。
-keep class com.google.android.libraries.barhopper.* { *; }

-keepclassmembers class * extends java.lang.Enum {
    <fields>;
    public static **[] values();
    public static ** valueOf(java.lang.String);
}