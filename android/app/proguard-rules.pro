# Flutter wrapper & engine
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# flutter_local_notifications (Gson serialization for scheduled notifications)
-keep class com.dexterous.** { *; }
-keepclassmembers class * {
    @com.google.gson.annotations.SerializedName <fields>;
}

# SQLite / Drift native JNI
-keep class org.sqlite.** { *; }
-keep class io.simolus.sqlite3.** { *; }

# Google Play Services & Firebase ship their own consumer R8/ProGuard rules.
# Avoid broad `-keep class com.google.android.gms.** { *; }` so R8 can shrink unused GMS code.
-dontwarn com.google.android.gms.**

# Flutter optional Play Store Deferred Components (not used unless enabled)
-dontwarn com.google.android.play.core.**

# Suppress harmless warnings from optional transitive references
-dontwarn org.joda.time.**
-dontwarn javax.annotation.**
-dontwarn com.google.errorprone.annotations.**
