# Flutter ProGuard Rules
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Google ML Kit Text Recognition
# Suppress missing optional language recognizers (Chinese, Devanagari, Japanese, Korean)
# referenced by the google_mlkit_text_recognition plugin
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
-dontwarn com.google.mlkit.vision.text.**

# Google ML Kit General
-keep class com.google.mlkit.** { *; }
-dontwarn com.google.mlkit.**
-dontwarn com.google.android.gms.**

# Google Play Core (deferred components optional dependencies referenced by Flutter engine)
-dontwarn com.google.android.play.core.**

# SQLite & Native C/C++ libraries
-keep class org.sqlite.** { *; }
-dontwarn org.sqlite.**

# Cryptography & Security
-keep class com.it_nomads.fluttersecurestorage.** { *; }
-dontwarn com.it_nomads.fluttersecurestorage.**

# Local Auth
-keep class io.flutter.plugins.localauth.** { *; }

# Prevent stripping native method linkages (JNI)
-keepclasseswithmembernames class * {
    native <methods>;
}
