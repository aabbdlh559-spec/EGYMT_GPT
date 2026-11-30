# Preserve runtime annotations used by Android and plugin reflection.
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod

# Android launches this class by its manifest name.
-keep class com.etechviral.self_host_group_chat_app.MainActivity { *; }

# Firebase initialization is declared by the merged Android manifest.
-keep class com.google.firebase.provider.FirebaseInitProvider { *; }

# Keep warnings from optional Google/Firebase platform classes from breaking R8.
-dontwarn com.google.android.gms.**
-dontwarn com.google.firebase.**
