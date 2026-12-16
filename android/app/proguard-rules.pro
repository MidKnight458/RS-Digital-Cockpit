# RS Digital Cockpit — Reglas R8 / ProGuard para compilación Release (Google Play AAB)

# Preservar Activity, NotificationListenerService y puente nativo Kotlin
-keep class com.rs.digital.cockpit.** { *; }

# Reflexión Bluetooth RFCOMM (BluetoothDevice.createRfcommSocket / createInsecureRfcommSocket)
-keepclassmembers class android.bluetooth.BluetoothDevice {
    public android.bluetooth.BluetoothSocket createRfcommSocket(int);
    public android.bluetooth.BluetoothSocket createInsecureRfcommSocket(int);
}

# Drivers de reflexión de usb-serial-for-android (FTDI, CH34x, CP210x, PL2303, CDC)
-keep class com.hoho.android.usbserial.driver.** { *; }

# Anotaciones y dependencias opcionales en tiempo de compilación
-dontwarn javax.annotation.**
-dontwarn com.google.errorprone.**
-dontwarn org.codehaus.mojo.animal_sniffer.**
