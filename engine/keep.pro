# The engine and Godot's plugin registry find these by name.
-keep class org.godotengine.** { *; }
-keep class com.godot.** { *; }
-keep class io.github.florianvazelle.** { *; }
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod
-dontwarn **
