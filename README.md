<div align="center">

<img src="android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png" alt="RS Digital Cockpit" width="96" height="96" />

# RS Digital Cockpit

**Car Launcher Android, telemetría OBD-II KWP2000 en tiempo real y centro multimedia automotriz para Renault Clio II Sport 172 Fase 2 (motor F4R 736, ECU Siemens Sirius 34).**

![Versión](https://img.shields.io/badge/Versi%C3%B3n-2.17.4-FF411A?style=for-the-badge)
![Flutter](https://img.shields.io/badge/Flutter-%3E%3D3.22-02569B?style=for-the-badge&logo=flutter&logoColor=white)
![Android](https://img.shields.io/badge/Android-8.0%2B%20(API%2026--36)-3DDC84?style=for-the-badge&logo=android&logoColor=black)
![Riverpod](https://img.shields.io/badge/Riverpod-2.6-00B4AB?style=for-the-badge)
![OBD-II](https://img.shields.io/badge/OBD--II-ISO%2014230--4%20KWP2000-FF6B00?style=for-the-badge)

</div>

**RS Digital Cockpit** (`com.rs.digital.cockpit`) convierte teléfonos, tablets y pantallas Android automotrices en un cuadro de instrumentos digital, navegador GPS con telemetría de pista y lanzador de cabina en pantalla completa inmersiva. Todo el conjunto de funciones es 100 % gratuito, opera sin conexión cuando es necesario y adapta su interfaz automáticamente al idioma del sistema (Español / Inglés mediante `AppL10n`).

> [!NOTE]
> El manifiesto Android fuerza el renderizador **Skia** (`io.flutter.embedding.android.EnableImpeller=false` en `android/app/src/main/AndroidManifest.xml`) para maximizar la estabilidad y fluidez en pantallas automotrices de recursos ajustados. Además, incluye el simulador integrado **F4R 736** (`Clio172TrackSimulatorDataSource`) para probar la aplicación sin adaptador ni vehículo.

## Funcionalidades

### `COCKPIT`: Tablero Digital, Estilos y Driving Eco²

- **Dos estilos globales de interfaz** (ambos con modo Claro, Oscuro y Automático del sistema mediante `ThemeMode.system` por defecto):
  - **RS Moderno**: paletas *Night Stage* y *Daylight Cup*, 3 carátulas de tacómetro (*Sagem OEM 2004 Phase 2*, *172 Cup / Jean Ragnotti Edition*, *Clio V6 255 Phase 2 Titanium*) y 2 ranuras laterales modulares intercambiables (`CockpitCardType`: Fuerzas G, Mini Mapa GPS, Control Multimedia, Telemetría Motor F4R, Viaje/Reloj/Picos, Apps Rápidas o ranura vacía) con detección automática de hardware IMU.
  - **R.S. Monitor**: tipografía LCD matricial y segmentada (`VehicleLcdMatrix` / `VehicleLcdSegments`), personalización RGB completa de fondo y tinta para modo claro y oscuro, presets `NARANJA OEM` (fondo `R0 G0 B0` / tinta `R255 G65 B26`), `ÁMBAR VDO`, `BLANCO / NEGRO` y `MI PRESET` sincronizado en la nube, asignación de 25 métricas (`RsMetricId`) mediante pulsación prolongada de 3 s y panel derecho intercambiable entre Fuerzas G y Mini Mapa GPS.
- **Tres páginas horizontales en cabina**:
  - **Driving Eco²** (izquierda): entrenador de conducción eficiente inspirado en Renault con puntuación de 0 a 100 (0 a 5 hojas) ponderada en **Aceleración (35 %)**, **Cambio de marcha + GSI en vivo (35 %)** y **Anticipación (30 %)**, aviso de subida de marcha tanto sobre 2,500 RPM como en crucero constante, filtro de embrague para caja `JC5-129` (`Jc5GearTracker`), medición de distancia en inercia sin inyección (DFCO) y reinicio automático de sesión tras suspensión o contacto apagado.
  - **Instrumentos / Tacómetro** (centro por defecto): protección térmica configurable en frío y caliente con Shift-Light progresivo, activación VVT, marcha filtrada `JC5-129` y sondeo dinámico de PIDs prioritarios al personalizar lecturas (mantener pulsado 3 s en R.S. Monitor).
  - **Performance / Parámetros de motor** (derecha): aceleraciones `0-30`, `0-60`, `0-100 km/h`, `1/8` y `1/4` de milla, medias/picos del viaje y acceso directo a la vista detallada de Fuerzas G con calibración a cero (`0.00 G`).
- **Pantalla completa in-app**: botón dedicado para ocultar las barras superior e inferior de la aplicación (`cockpitBarsHiddenProvider`), independiente del modo inmersivo permanente del sistema Android (`MainActivity.applyImmersiveFullscreen`).

### `MULTIMEDIA`: Audio del Sistema y Pantallas Automotrices

- **Integración con `MediaSessionManager`**: mediante `RsMediaNotificationListenerService` y respaldo por *broadcasts* (Spotify / Android Music), muestra carátula de fondo, título, artista, barra de progreso interactiva (`seekTo`), Shuffle, Repeat y controles ampliados de conducción en pantalla única sin desplazamiento vertical.
- **Volumen automático por velocidad (GALA / SDVC)**: compensación global en todas las pestañas basada en la fuente global de velocidad (`OBD-II` o `GPS`), con suavizado EMA, histéresis, cooldown, respeto a cambios manuales del usuario y protección ante `ATT` / silencio.
- **Gestos táctiles con HUD temporal**: deslizar izquierda/derecha cambia de pista (`next`/`previous`), deslizar vertical en mitad izquierda ajusta brillo de ventana (`window.attributes.screenBrightness`, sin `WRITE_SETTINGS`), deslizar vertical en mitad derecha ajusta volumen y doble toque alterna `Play/Pausa`.
- **Visualizador de espectro FFT en tiempo real (60 Hz en R.S. Monitor)**: analiza la mezcla de salida de Android vía `android.media.audiofx.Visualizer(0)` (`SCALING_MODE_AS_PLAYED`, captura de `1024` muestras y escala dB calibrada) en 20 bandas logarítmicas (chip opcional `FFT REAL` para conceder `RECORD_AUDIO`, sin grabar micrófono), con bus compartido con conteo de referencias para mantener la señal viva al cambiar de tema, ladrillos LCD retro a **60 Hz** en R.S. Monitor, barras degradadas con *peak-hold* a **45–60 Hz** en RS Modern y respaldo sintético automático cuando el audio sale por hardware externo o falta el permiso (`Ticker` detenido en pausa para 0 % CPU).
- **Botón rápido DSP / App configurable**: visible por defecto en la barra superior del reproductor y activable/ocultable desde **Ajustes -> Audio y Car Launcher**. Inicia vacío y al tocarlo permite elegir cualquier aplicación o actividad instalada (incluyendo accesos multi-actividad `DSP / EQ`, `Radio` o `BT` de pantallas chinas bajo el mismo paquete); al mantenerlo pulsado permite cambiarla o desvincularla.
- **Control de volumen multi-backend con detección automática**: soporta estrategias `Automático`, `Estándar Android (Silencioso)`, `Pantalla Automotriz (MCU / Híbrido)` compatible con buses FYT (`com.syu.ms`), `CarAudioManager` y teclas físicas SWC, así como `Panel del Sistema` nativo.
- **Flexibilidad en cabina**: permite ocultar la barra de volumen desde Ajustes si una unidad principal gestiona el audio únicamente por hardware, e incluye botón `ATT` para atenuar el volumen un **75 %** y restaurar el nivel anterior con un toque.

### `A. AUTO`: Turn-by-Turn Animado con Open Headunit (Android Auto)

- **Vista dedicada con flechas vectoriales animadas (`AaAnimatedTurnByTurnView`)**: diseñada exclusivamente para navegación Turn-by-Turn (flechas de dirección, ángulo real `turn_angle` en giros y glorietas con número de salida, cambios de carril, salidas, vueltas en U, contador animado de metros/km + segundos `time_seconds`, barra de aproximación, calle actual `current_road`, próxima calle, acción, destino y ETA), con trazo redondeado en **RS Modern** y estilo matricial recto en **R.S. Monitor**.
- **Tarjeta intercambiable en Cockpit**: disponible como `CockpitCardType.turnByTurn` en **RS Modern** (preset *Turn-by-Turn + Música* y botón rápido de intercambio con Mini Mapa, Fuerzas G, Multimedia, etc.) y en el selector derecho de **R.S. Monitor** (`Fuerzas G` -> `Mini Mapa` -> `Turn-by-Turn`).
- **Conexión en segundo plano (`no_ui`) y cambio sin recargar**: opción de enlace automático silencioso en segundo plano al iniciar (`autoConnectBackground`), consulta real del estado `ACTION_QUERY_STATE` (`TransportStarted` / `connected`), y elevación de proyección vía `ACTION_RAISE_PROJECTION` (o `FLAG_ACTIVITY_NEW_TASK | FLAG_ACTIVITY_REORDER_TO_FRONT` sin reiniciar la `Activity` de Open Headunit).
- **Asistente de voz y llamadas**: botón de micrófono en cabecera (RS Modern y R.S. Monitor) y en `A. AUTO` para invocar Google Assistant / Gemini (`KEYCODE_SEARCH`), banner animado de llamada entrante o activa (`AaCallOverlayBanner`) vía `NotificationListenerService` y botones directos para **Contestar / Colgar** (`KEYCODE_CALL` / `KEYCODE_ENDCALL`, con respaldo `PendingIntent` cuando Open Headunit no está conectado).
- **Banner superior inteligente**: `AaTurnByTurnBanner` muestra la maniobra animada en otras pestañas y se oculta automáticamente cuando `A. AUTO` o la tarjeta Turn-by-Turn ya están visibles en pantalla.
- **Integración limpia y sin ducking de audio**: usa `SESSION_STATE`, `NAVIGATION_UPDATE`, `ACTION_RAISE_PROJECTION`, sincronización automática día/noche (`day`/`night`/`auto`) y puente `ACTION_MEDIA_KEYPRESS` con Open Headunit (`com.andrerinas.headunitrevived`) sin incrustar código AGPL-3.0. Los sonidos táctiles de RS Digital Cockpit se mezclan con `USAGE_MEDIA` + `CONTENT_TYPE_MUSIC` sin pedir `AudioFocus`.
- **Personalización en Ajustes -> Audio y Car Launcher**: permite mostrar/ocultar la pestaña `A. AUTO`, el banner superior Turn-by-Turn, la sincronización día/noche, el inicio en pantalla dividida, el puente de teclas multimedia, la conexión automática en segundo plano (`no_ui`) y el destino opcional (`IP`/`MAC`/`nombre`).

### `TRACK`: Mapa GPS, Lugares Cercanos y Cronómetro

- **Mapa interactivo** (`google_maps_flutter`): seguimiento automático al conductor, trazado del recorrido, búsqueda cercana de **Talleres**, **Gasolineras** y **Estacionamientos** con OpenStreetMap Nominatim / Photon, cálculo de rutas vía OSRM y botón directo para **enviar el destino** a Android Auto / app GPS externa (`google.navigation:` / `geo:`).
- **Cronómetro de vueltas GPS**: fija punto de salida y meta con geocerca de **25 m**, resuelve el nombre real de la calle por geocodificación inversa nativa (`Geocoder`) y sincroniza sesiones completas hacia Firebase Realtime Database (`track_lap_sessions`).
- **Cronómetro de sprint `0-100 km/h`**: mide lanzamientos con registro intermedio `0-60 km/h` y conservación del mejor tiempo de sesión.

### `GARAGE`: Motor F4R 736, Odómetro y Bitácora

- **Parámetros configurables del vehículo**: nombre, placa o identificador, umbral térmico en frío, límite RPM en frío, activación VVT, Shift-Light, corte de inyección y capacidad del depósito (`VehicleEngineConfig`).
- **Odómetro automático y alertas de servicio**: prioridad de fuente `ECU 01A6` -> `ECU 0131` -> `OBD2 010D` -> `Manual` (sin conteo por GPS en el odómetro total), sincronizable con el cuadro físico y con notificaciones locales Android para **Aceite 5W40**, **Bujías** y **Distribución + Polea VVT**.
- **Mantenimiento y combustible a ancho completo**: bitácora de servicios y cálculo manual de rendimiento en **Fuel & Efficiency** (kilómetros recorridos del viaje y litros repostados para calcular `km/L`, `L/100 km` y costo por kilómetro), dispuestos uno debajo del otro ocupando todo el ancho disponible.

### `ECU`: Enlace OBD-II ELM327 / USB Serial y Diagnóstico Sirius 34

- **Selector de transporte OBD-II (`USB` / `Bluetooth` / `Wi-Fi` próximo)**: cambia al instante entre adaptadores Bluetooth Classic RFCOMM y adaptadores **USB Host Serial** (**Vgate vLinker FS USB FTDI**, **OBDLink SX**, **CH340**, **CP210x**, **PL2303** vía `usb-serial-for-android`) con detección automática de *baud rate* (`115200` bps por defecto y selector manual en modal) y filtrado de teléfonos CDC/ACM para convivir con Open Headunit USB (recomendado agregar el VID:PID del escáner, p. ej. `0403`, en *USB Blacklist* de Open Headunit).
- **Modo Turbo USB / STN y optimización FTDI**: baja la latencia FTDI a `1 ms`, omite drenajes redundantes en puerto limpio, eleva dinámicamente el enlace UART de chips STN/vLinker a `500000` bps (`STSBR` volátil post-`ATZ`), calibra de forma segura el intervalo `P3` KWP2000 (`STPTRQ` `20 ms` / `12 ms` con respaldo automático a `56 ms`) y muestra la tasa real en `HZ` sobre el monitor serial.
- **Motor y escáner de bloques nativos Renault (KWP2000 Servicio `21 xx`)**: identifica ECUs vía `21 80`, permite escanear bloques `21 xx` (con respaldo de encabezado físico `81 7A F1` y copia del reporte) y habilita lectura agrupada únicamente cuando los valores coinciden contra OBD-II Modo 01.
- **Recuperación automática al despertar ECU y arranque USB tardío**: reintento automático de `ATZ` / despertar `115200` bps para adaptadores en reposo (*BatterySaver*), pausa de estabilización de `120 ms` al abrir puertos USB seriales (sin purgas redundantes durante el sondeo de *baud rate*), reinicio seguro de `BUS INIT` (`ATPC` / `ATST64` / `ATAT1` / `ATSP5`->`ATSP4`->`ATSP0`) en estado de espera, inicialización temprana al abrir la app y vigilancia periódica de presencia USB cuando el hub del estéreo enumera el escáner después del arranque.
- **Protocolo KWP2000 optimizado**: negociación automática K-Line ISO 14230-4 a 10.4 kbps (`ATSP5` -> `ATSP4` -> `ATSP0`) y perfiles dinámicos de sondeo (`rpmOnly`, `engineParameters`, `rsMonitorFast`, `backgroundMinimal`), manteniendo telemetría continua `rsMonitorFast` en todas las pestañas sobre **USB Serial** y reservando `backgroundMinimal` únicamente para coexistencia A2DP sobre **Bluetooth**.
- **Fuente global de velocidad (`OBD-II` / `GPS`)**: configurable en **Ajustes -> OBD-II y Conexión** y aplicada de forma unificada en Cockpit, R.S. Monitor, marchas JC5, Driving Eco², `0-100 km/h`, viaje, odómetro, Track y GALA.
- **Telemetría, DTCs y terminal**: lectura de PIDs Modo 01 (`010C`, `010D`, `0105`, `010F`, `0111`, `010B`, `010E`, `0104`, `0142` / `ATRV`, `01A6`, `0131`), lectura y borrado de códigos de falla (Modos 03 y 04), monitor serial KWP2000 en vivo y Simulador **F4R 736**.

### `BLACKBOX`: Historial de Sesiones en Nube y Local

- **Registro automático o manual de picos**: almacena `Peak RPM`, velocidad máxima, temperatura máxima de refrigerante, mejor `0-100 km/h` y conteo de DTCs en **Firebase Realtime Database** (`blackbox_sessions/$uid`) con respaldo offline en `SharedPreferences`.

### `AJUSTES` y Experiencia de Cabina

- **Menú unificado en 6 categorías**: *Cuenta, Nube y App*, *Pantalla y Rendimiento*, *Tarjetas del Cockpit*, *Vehículo y Motor*, *OBD-II y Conexión* y *Audio y Car Launcher*, con vista maestro-detalle en pantallas anchas y navegación paso a paso mediante el botón Atrás de Android.
- **Cuenta opcional en la nube**: inicio de sesión con correo/contraseña (incluye verificación de correo), Google Sign-In y GitHub OAuth mediante Firebase Auth, más foto de perfil en Firebase Storage.
- **Alertas audibles y sonidos táctiles**: aviso Shift-Beep sintetizado, alertas por voz TTS para sobrecalentamiento y bajo voltaje y sonidos táctiles globales de baja latencia vía `SoundPool` (`soft`, `lcd`, `chime` interceptando `SystemSound.play` en toda la aplicación y al soltar sliders mediante `onChangeEnd`).
- **Car Launcher renovado**: soporte multi-actividad (`pkg/activity`) para pantallas Android automotrices, pestañas `FAVORITAS` y `TODAS` con scroll continuo (`CustomScrollView` + `Scrollbar`), hasta **24 favoritas** reordenables (`ORDENAR`), barra de **recientes** (hasta 6), filtros rápidos (`Todas`, `Audio / DSP`, `Navegación`, `Recientes`), alternancia cuadrícula/lista, búsqueda global instantánea y menú por pulsación prolongada para fijar al inicio, pantalla dividida o vincular al botón DSP de Multimedia.

## Arquitectura

```mermaid
flowchart TD
    UI["Capa UI Flutter y Riverpod (lib/features/)"] --> BIND["RsCockpitWidgetsFlutterBinding + TactileClickBinaryMessenger"]
    UI --> CH1["MethodChannel launcher (com.renaultsport.clio172/launcher)"]
    UI --> CH2["MethodChannel rfcomm (com.renaultsport.clio172/rfcomm)"]
    UI --> CH3["MethodChannel obd_usb (com.renaultsport.clio172/obd_usb)"]
    UI --> CH4["MethodChannel app_update (com.rs.digital.cockpit/app_update)"]
    UI --> CH5["MethodChannel open_headunit (com.rs.digital.cockpit/open_headunit)"]
    UI --> IMU["sensors_plus (Acelerometro y Giroscopio)"]
    UI --> CLOUD["Firebase (Auth, Realtime Database, Storage, FCM)"]
    UI --> MAPS["Google Maps SDK + Nominatim / Photon / OSRM"]
    UI --> OTA["GitHubUpdateService (GitHub Releases API)"]

    CH1 --> AND1["MainActivity.kt: Car Launcher, MediaSessionManager, Volumen MCU/FYT, Geocoder, SensorManager, AudioTrack, TTS"]
    CH2 --> AND2["MainActivity.kt: Socket Bluetooth Classic RFCOMM SPP hacia ELM327 / Sirius 34"]
    CH3 --> AND3["ObdUsbSerialBridge.kt: Puerto USB Host Serial (FTDI, CH340, CP210x, PL2303) hacia vLinker FS / ELM327"]
    CH4 --> AND4["MainActivity.kt: Version instalada y permiso de paquetes desconocidos"]
    CH5 --> AND5["MainActivity.kt: AutomationReceiver, SESSION_STATE, NAVIGATION_UPDATE y ACTION_MEDIA_KEYPRESS hacia Open Headunit"]
```

### Stack técnico

| Capa | Implementación |
| :--- | :--- |
| **Framework y lenguaje** | Flutter 3 / Dart 3 + Kotlin nativo (`MainActivity.kt`, `ObdUsbSerialBridge.kt`) |
| **Estado** | Flutter Riverpod (`Notifier`, `AsyncNotifier`, `Provider`) |
| **OBD-II / K-Line** | USB Host Serial (`usb-serial-for-android`: FTDI, CH340, CP210x, PL2303) + Bluetooth Classic RFCOMM SPP, ISO 14230-4 KWP2000 (10.4 kbps) |
| **Multimedia y audio** | `MediaSessionManager`, `NotificationListenerService`, `AudioManager`, servicio FYT MCU (`com.syu.ms`), `AudioTrack` y `TextToSpeech` |
| **Mapas y rutas** | `google_maps_flutter`, `geolocator`, Android `Geocoder`, OpenStreetMap Nominatim / Photon y OSRM |
| **Nube Firebase** | Firebase Auth, Realtime Database (`blackbox_sessions/$uid`, `track_lap_sessions/$uid`, `user_preferences/$uid/rs_monitor_custom_preset`), Storage y Messaging |
| **Paquete Android** | `com.rs.digital.cockpit` |

### Estructura del repositorio

```text
├── android/
│   ├── app/
│   │   ├── build.gradle.kts
│   │   ├── google-services.json
│   │   └── src/main/
│   │       ├── AndroidManifest.xml
│   │       ├── kotlin/com/rs/digital/cockpit/MainActivity.kt
│   │       ├── kotlin/com/rs/digital/cockpit/ObdUsbSerialBridge.kt
│   │       ├── res/mipmap-xxxhdpi/ic_launcher.png
│   │       └── res/xml/usb_device_filter.xml
│   └── key.properties.example
├── assets/
│   └── fonts/
│       ├── vehicle-lcd-matrix.ttf
│       └── vehicle-lcd-segments.ttf
├── lib/
│   ├── core/
│   │   ├── l10n/                 # Traducciones ES / EN (AppL10n)
│   │   ├── launcher/             # Servicio Car Launcher y apps instaladas
│   │   └── theme/                # Temas RS Moderno, R.S. Monitor y preset en nube
│   ├── features/
│   │   ├── android_auto/         # Integración externa Open Headunit y HUD Turn-by-Turn
│   │   ├── app_update/           # Actualizador OTA desde GitHub Releases
│   │   ├── auth_profile/         # Firebase Auth, perfil y recuperación
│   │   ├── cloud_sync_fcm/       # Blackbox RTDB, FCM y odómetro/alertas
│   │   ├── cockpit_dashboard/    # Shell principal, dock, DTCs y tarjetas modulares
│   │   ├── map_track/            # Mapa GPS, filtros, rutas y lap timer
│   │   ├── multimedia/           # Control multimedia y volumen multi-backend
│   │   ├── onboarding/           # Introducción inicial y acceso de cuenta
│   │   ├── rs_monitor/           # R.S. Monitor, Driving Eco², trip y sonidos táctiles
│   │   ├── sensors/              # Fuerzas G y calibración IMU
│   │   ├── settings/             # Menú unificado de Ajustes y perfiles de hardware
│   │   ├── splash/               # Pantalla de arranque
│   │   ├── telemetry/            # ELM327, parser Sirius 34, tacómetro y alertas
│   │   └── vehicle_garage/       # Bitácora de mantenimiento, combustible y F4R
│   ├── firebase_options.dart
│   └── main.dart
└── test/
    ├── github_update_service_test.dart
    └── rs_cockpit_core_test.dart
```

## Actualizaciones in-app (OTA)

`GitHubUpdateService` gestiona las actualizaciones de APK en Android directamente desde GitHub Releases sin requerir permisos amplios de almacenamiento externo:

1. **Comprobación automática y manual**: realiza una consulta silenciosa una vez al iniciar la aplicación y ofrece verificación manual desde **Ajustes -> Cuenta, Nube y App** contra `https://api.github.com/repos/MidKnight458/RS-Digital-Cockpit/releases/latest`, ignorando versiones `draft` y `prerelease`.
2. **Validación estricta de red**: usa `HttpClient` de `dart:io` con lista blanca HTTPS limitada a `github.com`, `api.github.com` y `*.githubusercontent.com` (sin `userInfo`, puerto 443 y hasta 5 redirecciones validadas manualmente).
3. **Descarga atómica e integridad**: escribe en `<tempDir>/app_updates/*.part` antes de renombrar el APK, limpia descargas anteriores, impone un límite de **250 MB** y valida que los bytes recibidos coincidan exactamente con `asset.size`.
4. **Permiso de instalación**: verifica `REQUEST_INSTALL_PACKAGES` vía `MethodChannel("com.rs.digital.cockpit/app_update")` y lanza el instalador con `open_filex` (`application/vnd.android.package-archive`), conservando el APK descargado si el usuario debe habilitar antes el permiso en Android.

## Requisitos

- **Entorno de desarrollo**:
  - Flutter `>=3.22.0` y Dart `>=3.4.0 <4.0.0`
  - JDK 17 (`JavaVersion.VERSION_17`)
  - Android SDK con `compileSdk 36`, `targetSdk 36` y `minSdk 26` (Android 8.0+)
- **Dispositivo y hardware**:
  - Teléfono, tablet o pantalla Android automotriz (APK universal `arm64-v8a` + `armeabi-v7a` de 32 y 64 bits)
  - Adaptador Bluetooth Classic OBD-II ELM327 compatible con K-Line ISO 14230-4 KWP2000 (opcional si se utiliza el simulador F4R 736)

> [!IMPORTANT]
> Si compilas un *fork* o despliegue propio con tus cuentas de servicios en la nube y mapas, sustituye `android/app/google-services.json`, `lib/firebase_options.dart` y la clave `com.google.android.geo.API_KEY` en `android/app/src/main/AndroidManifest.xml` por tus credenciales correspondientes.

## Instalación y desarrollo local

```bash
# 1. Clonar el repositorio
git clone https://github.com/MidKnight458/RS-Digital-Cockpit.git
cd RS-Digital-Cockpit

# 2. Instalar dependencias de Flutter
flutter pub get

# 3. Ejecutar en un dispositivo o pantalla Android conectada por ADB
flutter run
```

### Formato, análisis estático y pruebas

```bash
# Verificar formato de código Dart
dart format --output=none --set-exit-if-changed lib/ test/

# Análisis estático estricto
flutter analyze

# Suite de pruebas unitarias y de widget (85 pruebas: parser KWP2000, filtro embrague JC5, Driving Eco², fuente global OBD/GPS, odómetro solo OBD2/manual, GALA/SDVC, espectro/gestos multimedia, botón DSP/App multi-actividad, Car Launcher scrolleable, Turn-by-Turn animado Open Headunit con ángulo/calle/segundos, conexión no_ui, voz, overlay de llamadas, envío de destinos, tarjeta TBT en Cockpit y auto-ocultado de banner, sondeo continuo USB vs BT, recuperación automática ECU/ATZ/watcher USB tardío, filtrado/reconexión USB OBD2, guardado Blackbox silencioso, cooldown táctil, bloques nativos Renault 21xx, Turbo STN/USB, Auth, Garage, Ajustes, L10n, RFCOMM/USB y OTA GitHub)
flutter test
```

### Compilación de artefactos Android

```bash
# APK de depuración
flutter build apk --debug

# APK release universal para pantallas Android y teléfonos ARM (32-bit armeabi-v7a + 64-bit arm64-v8a)
flutter build apk --release --target-platform android-arm,android-arm64

# Android App Bundle (AAB) para distribución
flutter build appbundle --release --target-platform android-arm,android-arm64
```

### Firma de compilaciones release

1. Copia `android/key.properties.example` como `android/key.properties` (ignorado por `android/.gitignore`).
2. Completa `storePassword`, `keyPassword`, `keyAlias` y la ruta `storeFile` hacia tu keystore `.jks`.
3. `android/app/build.gradle.kts` detecta automáticamente `android/key.properties` para firmar las variantes `release` con minificación (`isMinifyEnabled = true`) y reducción de recursos (`isShrinkResources = true`). Si el archivo no existe, utiliza la firma `debug` como respaldo.

## Configuración recomendada en el dispositivo

- **Acceso a notificaciones**: habilita el servicio **RS Digital Cockpit Media** en Android para leer metadatos, carátulas y progreso del reproductor activo en **Multimedia**.
- **Bluetooth y ubicación**: concede permisos de dispositivos cercanos y ubicación precisa (`ACCESS_FINE_LOCATION`) para conectar con el adaptador ELM327, trazar rutas en **Track**, registrar vueltas GPS y actualizar el odómetro automático.
- **Instalar aplicaciones desconocidas**: autoriza este permiso cuando descargues una actualización OTA desde GitHub Releases dentro de la app.
- **Uso como Car Launcher**: la actividad principal declara las categorías `HOME`, `CAR_DOCK` y `CAR_MODE`; puedes establecer **RS Digital Cockpit** como pantalla de inicio predeterminada desde **Ajustes -> Audio y Car Launcher**.

> [!TIP]
> Si deseas explorar el tablero, **Driving Eco²**, las alertas sonoras y el guardado en **Blackbox** sin conectarte todavía al automóvil, abre la pestaña **ECU** y activa el simulador **F4R 736**.
