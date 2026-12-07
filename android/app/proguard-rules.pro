# RS Digital Cockpit — Reglas R8 / ProGuard para compilación Release (Google Play AAB)

# Preservar Activity, NotificationListenerService y puente nativo Kotlin
-keep class com.rs.digital.cockpit.** { *; }

# Reflexión Bluetooth RFCOMM (BluetoothDevice.createRfcommSocket)
-keepclassmembers class android.bluetooth.BluetoothDevice {
    public android.bluetooth.BluetoothSocket createRfcommSocket(int);
}

# Anotaciones y dependencias opcionales en tiempo de compilación
-dontwarn javax.annotation.**
-dontwarn com.google.errorprone.**
-dontwarn org.codehaus.mojo.animal_sniffer.**
