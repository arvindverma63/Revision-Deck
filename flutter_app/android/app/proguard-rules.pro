# ML Kit text recognition: the plugin references every script model, but the app only ships
# Latin + Devanagari. Without these, R8 fails release builds on the missing classes.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
