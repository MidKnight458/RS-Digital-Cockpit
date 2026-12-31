import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../rs_monitor/services/tactile_sound_service.dart';
import '../../telemetry/providers/telemetry_providers.dart';
import '../../telemetry/services/elm327_service.dart';

/// Selector compartido de transporte OBD-II (`USB`, `Bluetooth`, `Wi-Fi pronto`).
class ObdTransportModeSelector extends ConsumerWidget {
  const ObdTransportModeSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final adapterState = ref.watch(obdConnectionModeProvider);
    final obdNotifier = ref.read(obdConnectionModeProvider.notifier);
    final retro = RsRetroPalette.maybeOf(context);
    final primary = retro?.ink ?? Theme.of(context).colorScheme.primary;
    final subtle = retro?.muted ?? RenaultSportPalette.subtleText(context);

    Widget buildOption({
      required IconData icon,
      required String label,
      required bool selected,
      String? badge,
      required VoidCallback onTap,
    }) {
      final bgColor = retro != null
          ? (selected ? retro.inverseBg : retro.panel)
          : (selected
              ? primary.withValues(alpha: 0.16)
              : RenaultSportPalette.cardInsetBg(context));
      final borderColor = retro != null
          ? (selected ? retro.ink : retro.line)
          : (selected ? primary : RenaultSportPalette.cardInsetBorder(context));
      final fgColor = retro != null
          ? (selected ? retro.inverseFg : (badge != null ? subtle : retro.ink))
          : (selected
              ? primary
              : (badge != null
                  ? subtle
                  : Theme.of(context).colorScheme.onSurface));

      return Expanded(
        child: InkWell(
          onTap: () {
            TactileSoundHook.playTap();
            onTap();
          },
          borderRadius:
              retro != null ? BorderRadius.zero : BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius:
                  retro != null ? BorderRadius.zero : BorderRadius.circular(10),
              border: Border.all(
                color: borderColor,
                width: selected ? 1.8 : 1.0,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 17, color: fgColor),
                    const SizedBox(width: 5),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          style: AppTheme.telemetryNumericStyle(
                            fontSize: 12,
                            color: fgColor,
                            fontWeight:
                                selected ? FontWeight.w800 : FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (badge != null) ...[
                  const SizedBox(height: 3),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: retro != null
                          ? BorderRadius.zero
                          : BorderRadius.circular(4),
                      border: Border.all(
                        color: (retro?.line ?? subtle).withValues(alpha: 0.6),
                      ),
                    ),
                    child: Text(
                      badge,
                      style: AppTheme.telemetryNumericStyle(
                        fontSize: 8.5,
                        color: subtle,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.pick('TIPO DE CONEXIÓN OBD2', 'OBD2 CONNECTION TYPE'),
          style: AppTheme.telemetryNumericStyle(
            fontSize: 10.5,
            color: subtle,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            buildOption(
              icon: Icons.usb_rounded,
              label: 'USB',
              selected: adapterState.transportType == ObdTransportType.usb,
              onTap: () => obdNotifier.setTransportType(ObdTransportType.usb),
            ),
            const SizedBox(width: 8),
            buildOption(
              icon: Icons.bluetooth_rounded,
              label: 'BLUETOOTH',
              selected:
                  adapterState.transportType == ObdTransportType.bluetooth,
              onTap: () =>
                  obdNotifier.setTransportType(ObdTransportType.bluetooth),
            ),
            const SizedBox(width: 8),
            buildOption(
              icon: Icons.wifi_rounded,
              label: 'WI-FI',
              badge: l10n.pick('PRONTO', 'SOON'),
              selected: false,
              onTap: () {
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      duration: const Duration(seconds: 2),
                      behavior: SnackBarBehavior.floating,
                      content: Text(
                        l10n.pick(
                          'Soporte OBD-II por Wi-Fi TCP disponible en una próxima actualización.',
                          'Wi-Fi TCP OBD-II support coming in a future update.',
                        ),
                      ),
                    ),
                  );
              },
            ),
          ],
        ),
      ],
    );
  }
}

/// Apartado **ECU**:
/// 1) Switch Maestro ON/OFF para activar o apagar el enlace OBD2 (USB / Bluetooth).
/// 2) Selector de transporte (USB / Bluetooth / Wi-Fi próximo) y adaptador OBD-II.
/// 3) Diagnóstico y borrado de códigos de falla DTC (Modo 03 / Modo 04 Sirius 34).
/// 4) Monitor serial de tramas K-Line (10.4 kbps).
class DtcDiagnosticSheet extends ConsumerWidget {
  const DtcDiagnosticSheet({super.key});

  void _openBluetoothDevicesSheet(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(obdConnectionModeProvider.notifier);
    if (ref.read(obdConnectionModeProvider).pairedDevices.isEmpty) {
      notifier.scanPairedBluetoothDevices();
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const _BluetoothDevicesModalSheet(),
    );
  }

  void _openUsbDevicesSheet(BuildContext context, WidgetRef ref) {
    ref.read(obdConnectionModeProvider.notifier).scanUsbDevices();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const _UsbDevicesModalSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final adapterState = ref.watch(obdConnectionModeProvider);
    final obdNotifier = ref.read(obdConnectionModeProvider.notifier);
    final dtcAsync = ref.watch(sirius34DtcProvider);
    final terminalLogsAsync = ref.watch(obdTerminalLogsProvider);
    final primary = Theme.of(context).colorScheme.primary;
    final shiftGreen = RenaultSportPalette.shiftGreen(context);
    final isSimulator = adapterState.mode == ObdConnectionMode.trackSimulator;
    final isUsb = adapterState.isUsbTransport;
    final hasSelectedBtDevice =
        adapterState.selectedDeviceName != null && !isSimulator;
    final activeUsbDevice = adapterState.selectedUsbDeviceId != null
        ? (adapterState.usbDevices
                .where((d) => d.deviceId == adapterState.selectedUsbDeviceId)
                .firstOrNull ??
            adapterState.usbDevices.firstOrNull)
        : adapterState.usbDevices.firstOrNull;
    final hasSelectedUsbDevice = !isSimulator &&
        (adapterState.selectedUsbDeviceName != null || activeUsbDevice != null);
    final usbBaudLabel = adapterState.activeUsbBaudRate != null
        ? '${adapterState.activeUsbBaudRate} bps'
        : (adapterState.preferredUsbBaudRate != null
            ? '${adapterState.preferredUsbBaudRate} bps'
            : 'AUTO baud');

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Tarjeta Maestra de Control ECU Bluetooth (ON / OFF) + Selector ELM327 desplegable
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Encabezado con Switch Maestro ON/OFF
                      Row(
                        children: [
                          Icon(
                            !adapterState.ecuEnabled
                                ? (isUsb
                                    ? Icons.usb_off_rounded
                                    : Icons.bluetooth_disabled_rounded)
                                : (isUsb
                                    ? Icons.usb_rounded
                                    : (adapterState.isConnected
                                        ? Icons.bluetooth_connected_rounded
                                        : Icons.bluetooth_searching_rounded)),
                            color: !adapterState.ecuEnabled
                                ? Colors.grey
                                : (adapterState.isConnected
                                    ? shiftGreen
                                    : primary),
                            size: 26,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.pick(
                                    'CONEXIÓN ECU OBD2 (ELM327)',
                                    'ECU OBD2 CONNECTION (ELM327)',
                                  ),
                                  style: AppTheme.renaultSportHeaderStyle(
                                    fontSize: 16,
                                    color: adapterState.ecuEnabled
                                        ? primary
                                        : Colors.grey,
                                  ),
                                ),
                                Text(
                                  adapterState.statusText,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Builder(
                            builder: (ctx) {
                              final retro = RsRetroPalette.maybeOf(ctx);
                              final statusTextColor = retro != null
                                  ? (adapterState.ecuEnabled
                                      ? retro.ink
                                      : retro.muted)
                                  : (adapterState.ecuEnabled
                                      ? shiftGreen
                                      : Colors.grey);
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: retro != null
                                      ? retro.panel
                                      : (adapterState.ecuEnabled
                                              ? shiftGreen
                                              : Colors.grey)
                                          .withValues(alpha: 0.14),
                                  borderRadius: retro != null
                                      ? BorderRadius.zero
                                      : BorderRadius.circular(12),
                                  border: Border.all(
                                    color: retro != null
                                        ? (adapterState.ecuEnabled
                                            ? retro.ink
                                            : retro.line)
                                        : (adapterState.ecuEnabled
                                            ? shiftGreen
                                            : Colors.grey),
                                    width: retro != null ? 1.4 : 1.0,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      adapterState.ecuEnabled
                                          ? 'ECU ON'
                                          : 'ECU OFF',
                                      style: AppTheme.telemetryNumericStyle(
                                        fontSize: 11,
                                        color: statusTextColor,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Switch(
                                      materialTapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      value: adapterState.ecuEnabled,
                                      activeThumbColor:
                                          retro == null ? shiftGreen : null,
                                      onChanged: (val) {
                                        TactileSoundHook.playTap();
                                        obdNotifier.setEcuEnabled(val);
                                      },
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                      ),

                      if (!adapterState.ecuEnabled) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: RenaultSportPalette.cardInsetBg(context),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color:
                                  RenaultSportPalette.cardInsetBorder(context),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.headphones_rounded, size: 20),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  isUsb
                                      ? l10n.pick(
                                          'Módulo ECU OBD2 apagado. El puerto USB Serial está desconectado.',
                                          'OBD2 ECU module disabled. USB Serial port is disconnected.',
                                        )
                                      : l10n.pick(
                                          'Módulo ECU OBD2 apagado. El enlace Bluetooth está desconectado para evitar interferencias de audio.',
                                          'OBD2 ECU module disabled. Bluetooth link is disconnected to avoid audio interference.',
                                        ),
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ] else ...[
                        const SizedBox(height: 14),

                        // Selector USB / Bluetooth / Wi-Fi (próximo)
                        const ObdTransportModeSelector(),

                        const SizedBox(height: 12),

                        // Selector desplegable compacto según transporte activo (USB Serial o Bluetooth)
                        InkWell(
                          onTap: () => isUsb
                              ? _openUsbDevicesSheet(context, ref)
                              : _openBluetoothDevicesSheet(context, ref),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: adapterState.isConnected && !isSimulator
                                  ? shiftGreen.withValues(alpha: 0.12)
                                  : RenaultSportPalette.cardInsetBg(context),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: adapterState.isConnected && !isSimulator
                                    ? shiftGreen
                                    : primary.withValues(alpha: 0.5),
                                width: 1.3,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isUsb
                                      ? Icons.usb_rounded
                                      : (hasSelectedBtDevice
                                          ? Icons.directions_car_filled_rounded
                                          : Icons.bluetooth_searching_rounded),
                                  color:
                                      adapterState.isConnected && !isSimulator
                                          ? shiftGreen
                                          : primary,
                                  size: 22,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        isUsb
                                            ? (hasSelectedUsbDevice
                                                ? (adapterState
                                                        .selectedUsbDeviceName ??
                                                    activeUsbDevice!
                                                        .displayName)
                                                : l10n.pick(
                                                    'Seleccionar adaptador OBD2 USB',
                                                    'Select USB OBD2 adapter',
                                                  ))
                                            : (hasSelectedBtDevice
                                                ? adapterState
                                                    .selectedDeviceName!
                                                : l10n.pick(
                                                    'Seleccionar adaptador OBD2 Bluetooth',
                                                    'Select Bluetooth OBD2 adapter',
                                                  )),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      Text(
                                        isUsb
                                            ? (activeUsbDevice != null
                                                ? '${activeUsbDevice.driverName} · ${activeUsbDevice.vidPidHex} · $usbBaudLabel · ${adapterState.usbDevices.length} ${l10n.pick('conectado(s)', 'detected')}'
                                                : l10n.pick(
                                                    'FTDI (vLinker FS), CH340, CP210x · $usbBaudLabel',
                                                    'FTDI (vLinker FS), CH340, CP210x · $usbBaudLabel',
                                                  ))
                                            : (hasSelectedBtDevice &&
                                                    adapterState
                                                            .selectedMacAddress !=
                                                        null
                                                ? l10n.pick(
                                                    '${adapterState.selectedMacAddress} • ${adapterState.pairedDevices.length} vinculados',
                                                    '${adapterState.selectedMacAddress} • ${adapterState.pairedDevices.length} paired',
                                                  )
                                                : l10n.pick(
                                                    '${adapterState.pairedDevices.length} dispositivos Bluetooth vinculados',
                                                    '${adapterState.pairedDevices.length} paired Bluetooth devices',
                                                  )),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTheme.telemetryNumericStyle(
                                          fontSize: 11,
                                          color: RenaultSportPalette.subtleText(
                                            context,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (adapterState.isConnecting)
                                  SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: primary,
                                    ),
                                  )
                                else if (adapterState.linkStatus ==
                                        ObdLinkStatus.reconnecting &&
                                    !isSimulator)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: RenaultSportPalette.accentGold(
                                              context)
                                          .withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      adapterState.reconnectAttempt > 0
                                          ? l10n.pick(
                                              'REINTENTO #${adapterState.reconnectAttempt}',
                                              'RETRY #${adapterState.reconnectAttempt}',
                                            )
                                          : l10n.pick('REINTENTO', 'RETRY'),
                                      style: AppTheme.telemetryNumericStyle(
                                        fontSize: 10,
                                        color: RenaultSportPalette.accentGold(
                                            context),
                                      ),
                                    ),
                                  )
                                else if (adapterState.linkStatus ==
                                        ObdLinkStatus.connectedEcuReady &&
                                    !isSimulator)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: shiftGreen.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      'OK',
                                      style: AppTheme.telemetryNumericStyle(
                                        fontSize: 10.5,
                                        color: shiftGreen,
                                      ),
                                    ),
                                  )
                                else if (adapterState.linkStatus ==
                                        ObdLinkStatus
                                            .adapterConnectedEcuWaiting &&
                                    !isSimulator)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: RenaultSportPalette.accentGold(
                                              context)
                                          .withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      l10n.pick('ESPERANDO ECU', 'WAITING ECU'),
                                      style: AppTheme.telemetryNumericStyle(
                                        fontSize: 10,
                                        color: RenaultSportPalette.accentGold(
                                            context),
                                      ),
                                    ),
                                  )
                                else if (!isSimulator)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.grey.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      'OFF',
                                      style: AppTheme.telemetryNumericStyle(
                                        fontSize: 10,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: primary.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: primary.withValues(alpha: 0.55),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        (isUsb
                                                ? hasSelectedUsbDevice
                                                : hasSelectedBtDevice)
                                            ? l10n.pick('CAMBIAR', 'CHANGE')
                                            : l10n.pick('ELEGIR', 'SELECT'),
                                        style: AppTheme.telemetryNumericStyle(
                                          fontSize: 11,
                                          color: primary,
                                        ),
                                      ),
                                      const SizedBox(width: 2),
                                      Icon(
                                        Icons.keyboard_arrow_down_rounded,
                                        size: 16,
                                        color: primary,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        if (!isSimulator &&
                            (isUsb ||
                                adapterState.selectedMacAddress != null) &&
                            !adapterState.isConnected) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              OutlinedButton.icon(
                                onPressed: adapterState.isConnecting
                                    ? null
                                    : obdNotifier.reconnectNow,
                                icon: Icon(
                                  isUsb
                                      ? Icons.usb_rounded
                                      : Icons.sync_rounded,
                                  size: 17,
                                ),
                                label: Text(
                                  adapterState.isConnecting
                                      ? l10n.pick(
                                          'CONECTANDO...',
                                          'CONNECTING...',
                                        )
                                      : (isUsb
                                          ? l10n.pick(
                                              'CONECTAR USB',
                                              'CONNECT USB',
                                            )
                                          : l10n.pick(
                                              'RECONECTAR AHORA',
                                              'RECONNECT NOW',
                                            )),
                                ),
                              ),
                              if (isUsb)
                                OutlinedButton.icon(
                                  onPressed: adapterState.isConnecting
                                      ? null
                                      : obdNotifier.scanUsbDevices,
                                  icon: const Icon(
                                    Icons.refresh_rounded,
                                    size: 17,
                                  ),
                                  label: Text(
                                    l10n.pick('BUSCAR USB', 'SCAN USB'),
                                  ),
                                ),
                              if (adapterState.isConnecting ||
                                  adapterState.linkStatus ==
                                      ObdLinkStatus.reconnecting)
                                TextButton.icon(
                                  onPressed: obdNotifier.cancelConnecting,
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 17,
                                  ),
                                  label: Text(l10n.pick('CANCELAR', 'CANCEL')),
                                ),
                            ],
                          ),
                        ],

                        const Divider(height: 22),

                        // Switch opcional de Simulador F4R
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            l10n.pick(
                              'Simulador de Telemetría F4R (Pruebas sin auto)',
                              'F4R Telemetry Simulator (Off-vehicle testing)',
                            ),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          value: isSimulator,
                          onChanged: (val) {
                            TactileSoundHook.playTap();
                            obdNotifier.setConnectionMode(
                              val
                                  ? ObdConnectionMode.trackSimulator
                                  : (isUsb
                                      ? ObdConnectionMode.realElm327Usb
                                      : ObdConnectionMode.realElm327Bluetooth),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 14),

              if (adapterState.ecuEnabled) ...[
                const _TurboAndRenaultNativeCard(),
                const SizedBox(height: 14),
              ],

              // 2. Diagnóstico DTC Sirius 34 + Monitor K-Line
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 780;
                  final dtcCard = Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                l10n.pick(
                                  'CÓDIGOS DE FALLA DTC (SIRIUS 34)',
                                  'DTC FAULT CODES (SIRIUS 34)',
                                ),
                                style: AppTheme.renaultSportHeaderStyle(
                                  fontSize: 15,
                                  color: primary,
                                ),
                              ),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: adapterState.ecuEnabled
                                        ? () => ref
                                            .read(sirius34DtcProvider.notifier)
                                            .scanDtcCodes()
                                        : null,
                                    icon: const Icon(Icons.radar_rounded,
                                        size: 16),
                                    label: Text(
                                      l10n.pick('LEER DTC', 'READ DTC'),
                                    ),
                                  ),
                                  ElevatedButton.icon(
                                    onPressed: adapterState.ecuEnabled
                                        ? () async {
                                            final confirmed =
                                                await showDialog<bool>(
                                              context: context,
                                              builder: (dialogCtx) =>
                                                  AlertDialog(
                                                title: Text(
                                                  l10n.pick(
                                                    '¿Borrar códigos DTC de la ECU?',
                                                    'Clear ECU DTC fault codes?',
                                                  ),
                                                ),
                                                content: Text(
                                                  l10n.pick(
                                                    'Se enviará el comando OBD-II Modo 04 para limpiar la memoria de fallas y apagar el testigo MIL.',
                                                    'This will send OBD-II Mode 04 to clear fault memory and turn off the MIL warning light.',
                                                  ),
                                                ),
                                                actions: [
                                                  TextButton(
                                                    onPressed: () =>
                                                        Navigator.of(dialogCtx)
                                                            .pop(false),
                                                    child: Text(
                                                      l10n.pick(
                                                        'CANCELAR',
                                                        'CANCEL',
                                                      ),
                                                    ),
                                                  ),
                                                  ElevatedButton(
                                                    onPressed: () =>
                                                        Navigator.of(dialogCtx)
                                                            .pop(true),
                                                    child: Text(
                                                      l10n.pick(
                                                        'BORRAR',
                                                        'CLEAR',
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            );
                                            if (confirmed == true) {
                                              await ref
                                                  .read(
                                                    sirius34DtcProvider
                                                        .notifier,
                                                  )
                                                  .clearAllDtcCodes();
                                            }
                                          }
                                        : null,
                                    icon: const Icon(
                                      Icons.delete_sweep_rounded,
                                      size: 16,
                                    ),
                                    label: Text(
                                      l10n.pick('BORRAR DTC', 'CLEAR DTC'),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          dtcAsync.when(
                            data: (dtcs) {
                              if (dtcs.isEmpty) {
                                return Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 28),
                                  child: Center(
                                    child: Column(
                                      children: [
                                        Icon(
                                          Icons.check_circle_outline_rounded,
                                          size: 40,
                                          color: shiftGreen,
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          l10n.pick(
                                            'ECU sin códigos de falla registrados',
                                            'No fault codes stored in ECU',
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }
                              return Column(
                                children: dtcs.map((fault) {
                                  return ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .error
                                            .withValues(alpha: 0.18),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .error,
                                        ),
                                      ),
                                      child: Text(
                                        fault.code,
                                        style: AppTheme.telemetryNumericStyle(
                                          fontSize: 12,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .error,
                                        ),
                                      ),
                                    ),
                                    title: Text(
                                      '${fault.renaultDfCode} • ${fault.subsystem}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                    subtitle: Text(
                                      fault.description,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  );
                                }).toList(),
                              );
                            },
                            loading: () => const Padding(
                              padding: EdgeInsets.all(24),
                              child: Center(child: CircularProgressIndicator()),
                            ),
                            error: (e, _) => Text(
                              l10n.pick('Error K-Line: $e', 'K-Line error: $e'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );

                  final serialMonitor = Container(
                    height: 260,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF090B0E),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF28303D)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                l10n.pick(
                                  'MONITOR SERIAL KWP2000 (10.4 KBPS)',
                                  'KWP2000 SERIAL MONITOR (10.4 KBPS)',
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.telemetryNumericStyle(
                                  fontSize: 11.5,
                                  color:
                                      RenaultSportPalette.shiftGreen(context),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            const _SerialMonitorHzBadge(),
                          ],
                        ),
                        const Divider(color: Colors.white24),
                        Expanded(
                          child: terminalLogsAsync.when(
                            data: (logs) => logs.isEmpty
                                ? Center(
                                    child: Text(
                                      l10n.pick(
                                        'Esperando tramas del adaptador OBD2...',
                                        'Waiting for OBD2 adapter frames...',
                                      ),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.white54,
                                      ),
                                    ),
                                  )
                                : ListView.builder(
                                    itemCount: logs.length,
                                    itemBuilder: (_, idx) => Padding(
                                      padding: const EdgeInsets.only(bottom: 4),
                                      child: Text(
                                        logs[idx],
                                        style: AppTheme.telemetryNumericStyle(
                                          fontSize: 11,
                                          color: const Color(0xFFA7F3D0),
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ),
                            loading: () => Center(
                              child: Text(
                                l10n.pick(
                                  'Inicializando bus K-Line...',
                                  'Initializing K-Line bus...',
                                ),
                              ),
                            ),
                            error: (e, _) => Text(
                              l10n.pick(
                                'Error serial: $e',
                                'Serial error: $e',
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );

                  if (isWide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 6, child: dtcCard),
                        const SizedBox(width: 14),
                        Expanded(flex: 4, child: serialMonitor),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      dtcCard,
                      const SizedBox(height: 14),
                      serialMonitor,
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Menú desplegable modal de dispositivos Bluetooth vinculados para OBD2 ELM327
class _BluetoothDevicesModalSheet extends ConsumerWidget {
  const _BluetoothDevicesModalSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final adapterState = ref.watch(obdConnectionModeProvider);
    final obdNotifier = ref.read(obdConnectionModeProvider.notifier);
    final primary = Theme.of(context).colorScheme.primary;
    final shiftGreen = RenaultSportPalette.shiftGreen(context);
    final isSimulator = adapterState.mode == ObdConnectionMode.trackSimulator;
    final devices = adapterState.pairedDevices;

    return DraggableScrollableSheet(
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Icon(Icons.bluetooth_searching_rounded, color: primary),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            l10n.pick(
                              'DISPOSITIVOS BLUETOOTH (${devices.length})',
                              'BLUETOOTH DEVICES (${devices.length})',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.renaultSportHeaderStyle(
                              fontSize: 16,
                              color: primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: l10n.pick(
                          'Actualizar vinculados',
                          'Refresh paired devices',
                        ),
                        onPressed: obdNotifier.scanPairedBluetoothDevices,
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ],
              ),
              Text(
                l10n.pick(
                  'Elige tu adaptador OBD2 ELM327 vinculado para conectarlo por KWP2000 (10.4 kbps).',
                  'Choose your paired ELM327 OBD2 adapter to connect over KWP2000 (10.4 kbps).',
                ),
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: obdNotifier.openSystemBluetoothSettings,
                  icon: const Icon(Icons.settings_bluetooth_rounded, size: 17),
                  label: Text(
                    l10n.pick(
                      'EMPAREJAR NUEVO EN ANDROID',
                      'PAIR NEW IN ANDROID',
                    ),
                  ),
                ),
              ),
              const Divider(height: 18),
              Expanded(
                child: devices.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.bluetooth_disabled_rounded,
                              size: 40,
                              color: RenaultSportPalette.subtleText(context),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              l10n.pick(
                                'No se encontraron adaptadores Bluetooth vinculados.\nToca "Emparejar nuevo en Android" (PIN: 1234 o 0000) y luego refresca esta lista.',
                                'No paired Bluetooth adapters found.\nTap "Pair new in Android" (PIN: 1234 or 0000) and refresh this list.',
                              ),
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 12.5),
                            ),
                            const SizedBox(height: 12),
                            ElevatedButton.icon(
                              onPressed:
                                  obdNotifier.openSystemBluetoothSettings,
                              icon: const Icon(Icons.settings_bluetooth_rounded,
                                  size: 18),
                              label: Text(
                                l10n.pick(
                                  'ABRIR AJUSTES BLUETOOTH',
                                  'OPEN BLUETOOTH SETTINGS',
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        controller: scrollController,
                        itemCount: devices.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, idx) {
                          final device = devices[idx];
                          final isSelected = device.macAddress ==
                                  adapterState.selectedMacAddress &&
                              !isSimulator;
                          final isSelectedAndReady =
                              isSelected && adapterState.isConnected;
                          return InkWell(
                            onTap: () {
                              Navigator.of(context).pop();
                              obdNotifier.connectToBluetoothAdapter(
                                macAddress: device.macAddress,
                                deviceName: device.name,
                              );
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: isSelectedAndReady
                                    ? shiftGreen.withValues(alpha: 0.14)
                                    : (isSelected
                                        ? primary.withValues(alpha: 0.12)
                                        : RenaultSportPalette.cardInsetBg(
                                            context)),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isSelectedAndReady
                                      ? shiftGreen
                                      : (isSelected ||
                                              device.looksLikeObdAdapter
                                          ? primary
                                          : RenaultSportPalette.cardInsetBorder(
                                              context)),
                                  width: isSelected ? 1.8 : 1.0,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    device.looksLikeObdAdapter
                                        ? Icons.directions_car_filled_rounded
                                        : Icons.bluetooth_rounded,
                                    color: isSelectedAndReady
                                        ? shiftGreen
                                        : primary,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                device.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 13.5,
                                                ),
                                              ),
                                            ),
                                            if (device.looksLikeObdAdapter) ...[
                                              const SizedBox(width: 6),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: primary.withValues(
                                                      alpha: 0.18),
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                ),
                                                child: Text(
                                                  'OBD2',
                                                  style: AppTheme
                                                      .telemetryNumericStyle(
                                                    fontSize: 9.5,
                                                    color: primary,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          device.macAddress,
                                          style: AppTheme.telemetryNumericStyle(
                                            fontSize: 11.5,
                                            color:
                                                RenaultSportPalette.subtleText(
                                              context,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (isSelected && adapterState.isConnecting)
                                    SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: primary,
                                      ),
                                    )
                                  else if (isSelected &&
                                      adapterState.isConnected)
                                    Icon(
                                      Icons.check_circle_rounded,
                                      color: shiftGreen,
                                      size: 20,
                                    )
                                  else
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      color: RenaultSportPalette.subtleText(
                                        context,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Menú desplegable modal de adaptadores USB Serial (Vgate vLinker FS FTDI, CH340, CP210x, PL2303)
class _UsbDevicesModalSheet extends ConsumerWidget {
  const _UsbDevicesModalSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final adapterState = ref.watch(obdConnectionModeProvider);
    final obdNotifier = ref.read(obdConnectionModeProvider.notifier);
    final retro = RsRetroPalette.maybeOf(context);
    final primary = retro?.ink ?? Theme.of(context).colorScheme.primary;
    final shiftGreen = retro?.ink ?? RenaultSportPalette.shiftGreen(context);
    final subtle = retro?.muted ?? RenaultSportPalette.subtleText(context);
    final isSimulator = adapterState.mode == ObdConnectionMode.trackSimulator;
    final devices = adapterState.usbDevices;
    const baudOptions = <int?>[null, 115200, 38400, 500000, 230400];

    return DraggableScrollableSheet(
      initialChildSize: 0.70,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) {
        return Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Icon(Icons.usb_rounded, color: primary),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            l10n.pick(
                              'ADAPTADORES USB SERIAL (${devices.length})',
                              'USB SERIAL ADAPTERS (${devices.length})',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.renaultSportHeaderStyle(
                              fontSize: 16,
                              color: primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: l10n.pick(
                          'Buscar dispositivos USB',
                          'Scan USB devices',
                        ),
                        onPressed: obdNotifier.scanUsbDevices,
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ],
              ),
              Text(
                l10n.pick(
                  'Compatible con Vgate vLinker FS USB (FTDI), OBDLink SX, CH340, CP210x y PL2303 vía USB Host / OTG.',
                  'Compatible with Vgate vLinker FS USB (FTDI), OBDLink SX, CH340, CP210x & PL2303 over USB Host / OTG.',
                ),
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: retro != null
                      ? retro.panel
                      : primary.withValues(alpha: 0.10),
                  borderRadius: retro != null
                      ? BorderRadius.zero
                      : BorderRadius.circular(10),
                  border: Border.all(
                    color: retro?.line ?? primary.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.usb_rounded,
                      size: 16,
                      color: primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.pick(
                          'Si usas Open Headunit por USB al mismo tiempo, agrega el VID:PID de tu escáner (ej. FTDI 0403) en Ajustes -> USB Blacklist de Open Headunit para evitar que intercepte el cable OBD2.',
                          'If using Open Headunit over USB at the same time, add your scanner VID:PID (e.g. FTDI 0403) to Open Headunit Settings -> USB Blacklist so it does not intercept the OBD2 adapter.',
                        ),
                        style: TextStyle(
                          fontSize: 11,
                          color: retro?.ink ??
                              Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.pick('VELOCIDAD SERIAL (BAUD RATE)', 'SERIAL BAUD RATE'),
                style: AppTheme.telemetryNumericStyle(
                  fontSize: 10.5,
                  color: subtle,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: baudOptions.map((baud) {
                  final selected = adapterState.preferredUsbBaudRate == baud;
                  final label = baud == null ? 'AUTO (115200)' : '$baud bps';
                  return InkWell(
                    onTap: () {
                      TactileSoundHook.playTap();
                      obdNotifier.setPreferredUsbBaudRate(baud);
                    },
                    borderRadius: retro != null
                        ? BorderRadius.zero
                        : BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: retro != null
                            ? (selected ? retro.inverseBg : retro.panel)
                            : (selected
                                ? primary.withValues(alpha: 0.18)
                                : RenaultSportPalette.cardInsetBg(context)),
                        borderRadius: retro != null
                            ? BorderRadius.zero
                            : BorderRadius.circular(8),
                        border: Border.all(
                          color: retro != null
                              ? (selected ? retro.ink : retro.line)
                              : (selected
                                  ? primary
                                  : RenaultSportPalette.cardInsetBorder(
                                      context,
                                    )),
                          width: selected ? 1.6 : 1.0,
                        ),
                      ),
                      child: Text(
                        label,
                        style: AppTheme.telemetryNumericStyle(
                          fontSize: 11,
                          color: retro != null
                              ? (selected ? retro.inverseFg : retro.ink)
                              : (selected
                                  ? primary
                                  : Theme.of(context).colorScheme.onSurface),
                          fontWeight:
                              selected ? FontWeight.w800 : FontWeight.w600,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const Divider(height: 18),
              Expanded(
                child: devices.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.usb_off_rounded,
                              size: 40,
                              color: subtle,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              l10n.pick(
                                'No se detectaron adaptadores USB Serial.\nConecta el cable USB del vLinker FS al puerto USB Host/OTG de tu pantalla y presiona Actualizar.',
                                'No USB Serial adapters detected.\nPlug your vLinker FS USB cable into your head unit USB Host/OTG port and tap Refresh.',
                              ),
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 12.5),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: obdNotifier.scanUsbDevices,
                                  icon: const Icon(Icons.refresh_rounded,
                                      size: 18),
                                  label: Text(
                                    l10n.pick('BUSCAR USB', 'SCAN USB'),
                                  ),
                                ),
                                ElevatedButton.icon(
                                  onPressed: () {
                                    Navigator.of(context).pop();
                                    obdNotifier.connectToUsbAdapter(
                                      baudRate:
                                          adapterState.preferredUsbBaudRate,
                                    );
                                  },
                                  icon: const Icon(Icons.usb_rounded, size: 18),
                                  label: Text(
                                    l10n.pick(
                                      'INTENTAR CONEXIÓN USB',
                                      'TRY USB CONNECT',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        controller: scrollController,
                        itemCount: devices.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, idx) {
                          final device = devices[idx];
                          final isSelected = device.deviceId ==
                                  adapterState.selectedUsbDeviceId &&
                              adapterState.isUsbTransport &&
                              !isSimulator;
                          final isSelectedAndReady =
                              isSelected && adapterState.isConnected;
                          return InkWell(
                            onTap: () {
                              Navigator.of(context).pop();
                              obdNotifier.connectToUsbAdapter(
                                deviceId: device.deviceId,
                                deviceName: device.displayName,
                                baudRate: adapterState.preferredUsbBaudRate,
                              );
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: isSelectedAndReady
                                    ? shiftGreen.withValues(alpha: 0.14)
                                    : (isSelected
                                        ? primary.withValues(alpha: 0.12)
                                        : RenaultSportPalette.cardInsetBg(
                                            context)),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isSelectedAndReady
                                      ? shiftGreen
                                      : (isSelected ||
                                              device.looksLikeObdAdapter
                                          ? primary
                                          : RenaultSportPalette.cardInsetBorder(
                                              context)),
                                  width: isSelected ? 1.8 : 1.0,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.usb_rounded,
                                    color: isSelectedAndReady
                                        ? shiftGreen
                                        : primary,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                device.displayName,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 13.5,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: primary.withValues(
                                                    alpha: 0.18),
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                device.driverName,
                                                style: AppTheme
                                                    .telemetryNumericStyle(
                                                  fontSize: 9.5,
                                                  color: primary,
                                                ),
                                              ),
                                            ),
                                            if (device.looksLikeObdAdapter) ...[
                                              const SizedBox(width: 4),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: shiftGreen.withValues(
                                                      alpha: 0.18),
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                ),
                                                child: Text(
                                                  'OBD2',
                                                  style: AppTheme
                                                      .telemetryNumericStyle(
                                                    fontSize: 9.5,
                                                    color: shiftGreen,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${device.vidPidHex} · ${device.hasPermission ? l10n.pick('Permiso USB OK', 'USB Permission OK') : l10n.pick('Pedirá permiso al conectar', 'Will request permission')}',
                                          style: AppTheme.telemetryNumericStyle(
                                            fontSize: 11,
                                            color: subtle,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (isSelected && adapterState.isConnecting)
                                    SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: primary,
                                      ),
                                    )
                                  else if (isSelected &&
                                      adapterState.isConnected)
                                    Icon(
                                      Icons.check_circle_rounded,
                                      color: shiftGreen,
                                      size: 20,
                                    )
                                  else
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      color: subtle,
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SerialMonitorHzBadge extends ConsumerWidget {
  const _SerialMonitorHzBadge();

  Widget _pill(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Text(
        label,
        style: AppTheme.telemetryNumericStyle(
          fontSize: 9.5,
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hz = ref.watch(
      obdTelemetryStreamProvider.select((v) => v.value?.kLineHz ?? 0),
    );
    final diag = ref.watch(
      obdConnectionModeProvider.select(
        (s) => (
          isUsb: s.isUsbTransport,
          baud: s.activeUsbBaudRate,
          p3: s.activeStnP3Ms,
          nativeOn: s.renaultNativeActive,
          sim: s.mode == ObdConnectionMode.trackSimulator,
        ),
      ),
    );
    final hzColor =
        hz > 0 ? const Color(0xFF34D399) : Colors.white.withValues(alpha: 0.55);

    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        _pill('$hz HZ', hzColor),
        if (!diag.sim && diag.isUsb && diag.baud != null)
          _pill(
            'USB ${(diag.baud! / 1000).round()}K',
            const Color(0xFF38BDF8),
          ),
        if (!diag.sim && diag.p3 != null)
          _pill('P3 ${diag.p3}MS', const Color(0xFFFBBF24)),
        if (!diag.sim && diag.nativeOn) _pill('21XX', const Color(0xFFC084FC)),
      ],
    );
  }
}

class _TurboAndRenaultNativeCard extends ConsumerWidget {
  const _TurboAndRenaultNativeCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final adapterState = ref.watch(obdConnectionModeProvider);
    final obdNotifier = ref.read(obdConnectionModeProvider.notifier);
    final retro = RsRetroPalette.maybeOf(context);
    final primary = retro?.ink ?? Theme.of(context).colorScheme.primary;
    final subtle = retro?.muted ?? RenaultSportPalette.subtleText(context);
    final shiftGreen = retro?.ink ?? RenaultSportPalette.shiftGreen(context);
    final isSimulator = adapterState.mode == ObdConnectionMode.trackSimulator;
    final canScan = adapterState.isConnected ||
        adapterState.linkStatus == ObdLinkStatus.adapterConnectedEcuWaiting;
    final scanResult = adapterState.renaultScanResult;

    final diagChips = <String>[
      if (!isSimulator && adapterState.adapterChipId != null)
        adapterState.isStnAdapter ? 'STN / vLinker' : 'ELM327',
      if (!isSimulator && adapterState.activeUsbBaudRate != null)
        '${adapterState.activeUsbBaudRate} bps',
      if (!isSimulator && adapterState.activeStnP3Ms != null)
        'P3 ${adapterState.activeStnP3Ms}ms',
      if (!isSimulator && adapterState.renaultNativeActive)
        '21xx ${adapterState.renaultActiveBlockId ?? 'OK'}',
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  l10n.pick(
                    'TURBO USB / STN Y BLOQUES RENAULT 21XX',
                    'USB / STN TURBO & RENAULT 21XX BLOCKS',
                  ),
                  style: AppTheme.renaultSportHeaderStyle(
                    fontSize: 14.5,
                    color: primary,
                  ),
                ),
                if (diagChips.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: retro != null
                          ? retro.panel
                          : shiftGreen.withValues(alpha: 0.14),
                      borderRadius: retro != null
                          ? BorderRadius.zero
                          : BorderRadius.circular(8),
                      border: Border.all(
                        color: retro?.line ?? shiftGreen.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Text(
                      diagChips.join(' · '),
                      style: AppTheme.telemetryNumericStyle(
                        fontSize: 10.5,
                        color: shiftGreen,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                l10n.pick(
                  'Modo Turbo USB / STN',
                  'USB / STN Turbo mode',
                ),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                l10n.pick(
                  'Latencia FTDI 1ms, baud UART 500k en vLinker/STN y ajuste P3 K-Line con respaldo.',
                  'FTDI 1ms latency, 500k UART baud on vLinker/STN and safe K-Line P3 tuning.',
                ),
                style: TextStyle(fontSize: 11.5, color: subtle),
              ),
              value: adapterState.usbTurboModeEnabled,
              onChanged: (v) {
                TactileSoundHook.playTap();
                obdNotifier.setUsbTurboModeEnabled(v);
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                l10n.pick(
                  'Bloques nativos Renault (KWP2000 21xx)',
                  'Renault native blocks (KWP2000 21xx)',
                ),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                l10n.pick(
                  'Usa lectura agrupada 21xx solo si coincide con OBD-II Modo 01 (vuelve a 01xx si falla).',
                  'Polls grouped 21xx block only when matched to OBD-II Mode 01 (auto-fallback).',
                ),
                style: TextStyle(fontSize: 11.5, color: subtle),
              ),
              value: adapterState.renaultNativeBlocksEnabled,
              onChanged: (v) {
                TactileSoundHook.playTap();
                obdNotifier.setRenaultNativeBlocksEnabled(v);
              },
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: canScan && !adapterState.isScanningRenaultBlocks
                      ? () async {
                          TactileSoundHook.playTap();
                          await obdNotifier.scanRenaultNativeBlocks();
                        }
                      : null,
                  icon: adapterState.isScanningRenaultBlocks
                      ? SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: primary,
                          ),
                        )
                      : const Icon(Icons.troubleshoot_rounded, size: 17),
                  label: Text(
                    adapterState.isScanningRenaultBlocks
                        ? l10n.pick('ESCANEANDO 21XX...', 'SCANNING 21XX...')
                        : l10n.pick(
                            'ESCANEAR BLOQUES 21XX',
                            'SCAN 21XX BLOCKS',
                          ),
                  ),
                ),
                if (scanResult != null && scanResult.hasAnyBlocks)
                  TextButton.icon(
                    onPressed: () async {
                      TactileSoundHook.playTap();
                      await Clipboard.setData(
                        ClipboardData(text: scanResult.toShareableReport()),
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          SnackBar(
                            duration: const Duration(seconds: 2),
                            behavior: SnackBarBehavior.floating,
                            content: Text(
                              l10n.pick(
                                'Dump KWP2000 21xx copiado al portapapeles.',
                                'KWP2000 21xx dump copied to clipboard.',
                              ),
                            ),
                          ),
                        );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: Text(l10n.pick('COPIAR DUMP', 'COPY DUMP')),
                  ),
              ],
            ),
            if (scanResult != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color:
                      retro?.panel ?? RenaultSportPalette.cardInsetBg(context),
                  borderRadius: retro != null
                      ? BorderRadius.zero
                      : BorderRadius.circular(10),
                  border: Border.all(
                    color: retro?.line ??
                        RenaultSportPalette.cardInsetBorder(context),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      scanResult.summaryText,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: retro?.ink,
                      ),
                    ),
                    if (scanResult.ecuIdentity != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        '21 80 ID: ${scanResult.ecuIdentity!.displayLabel}',
                        style: AppTheme.telemetryNumericStyle(
                          fontSize: 11,
                          color: shiftGreen,
                        ),
                      ),
                    ],
                    if (scanResult.discoveredBlocks.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      ...scanResult.discoveredBlocks.map(
                        (b) => Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            '21 ${b.localIdentifier} [${b.headerUsed} · ${b.byteCount}B]: ${b.previewHex}',
                            style: AppTheme.telemetryNumericStyle(
                              fontSize: 10.5,
                              color: subtle,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
