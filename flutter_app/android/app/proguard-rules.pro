# ML Kit text recognition: the plugin references every script model, but the app only ships
# Latin + Devanagari. Without these, R8 fails release builds on the missing classes.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**

# Google sign-in (Credential Manager): the Play Services provider is loaded by reflection,
# so R8 must not strip or rename it in release builds.
-if class androidx.credentials.CredentialManager
-keep class androidx.credentials.playservices.** { *; }
-keep class com.google.android.libraries.identity.googleid.** { *; }
