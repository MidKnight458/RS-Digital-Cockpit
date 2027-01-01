import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/launcher/car_launcher_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../rs_monitor/services/tactile_sound_service.dart';
import '../../settings/providers/app_settings_provider.dart';

/// Resultado del selector reutilizable de aplicaciones instaladas.
class InstalledAppPickerResult {
  final InstalledCabinApp? app;
  final bool cleared;

  const InstalledAppPickerResult.selected(InstalledCabinApp selectedApp)
      : app = selectedApp,
        cleared = false;

  const InstalledAppPickerResult.cleared()
      : app = null,
        cleared = true;
}

/// Abre el selector reutilizable de cualquier aplicación o actividad instalada.
Future<InstalledAppPickerResult?> showInstalledAppPickerSheet(
  BuildContext context, {
  String? title,
  String? currentAppKey,
  bool allowClear = false,
  bool prioritizeAudioApps = false,
}) async {
  ProviderContainer? container;
  try {
    container = ProviderScope.containerOf(context, listen: false);
    container.read(cabinLauncherProvider.notifier).beginCatalogSession();
  } catch (_) {}
  InstalledAppPickerResult? result;
  try {
    result = await showModalBottomSheet<InstalledAppPickerResult>(
      context: context,
      isScrollControlled: true,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => _InstalledAppPickerSheet(
        title: title,
        currentAppKey: currentAppKey,
        allowClear: allowClear,
        prioritizeAudioApps: prioritizeAudioApps,
      ),
    );
    return result;
  } finally {
    try {
      container?.read(cabinLauncherProvider.notifier).endCatalogSession(
            extraKeepKeys: result?.app != null
                ? <String>[result!.app!.appKey]
                : const <String>[],
          );
    } catch (_) {}
  }
}

/// Abre el cajón renovado de Car Launcher / Apps Favoritas (100% scrolleable).
Future<void> showCabinAppsDrawerSheet(BuildContext context) async {
  ProviderContainer? container;
  try {
    container = ProviderScope.containerOf(context, listen: false);
    container.read(cabinLauncherProvider.notifier).beginCatalogSession();
  } catch (_) {}
  try {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => const _CabinAppsDrawerSheet(),
    );
  } finally {
    try {
      container?.read(cabinLauncherProvider.notifier).endCatalogSession();
    } catch (_) {}
  }
}

Widget _buildCabinAppIcon(
  InstalledCabinApp app,
  Color fallbackColor, {
  double size = 42,
  bool squareRetro = false,
}) {
  final radius = squareRetro ? BorderRadius.zero : BorderRadius.circular(11);
  if (app.iconBytes != null && app.iconBytes!.isNotEmpty) {
    return ClipRRect(
      borderRadius: radius,
      child: Image.memory(
        app.iconBytes!,
        width: size,
        height: size,
        cacheWidth: 96,
        cacheHeight: 96,
        fit: BoxFit.cover,
        gaplessPlayback: true,
      ),
    );
  }
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: (app.fallbackColor ?? fallbackColor).withValues(alpha: 0.16),
      borderRadius: radius,
      border: squareRetro
          ? Border.all(
              color:
                  (app.fallbackColor ?? fallbackColor).withValues(alpha: 0.6),
              width: 1.2,
            )
          : null,
    ),
    child: Icon(
      app.fallbackIcon ?? Icons.apps_rounded,
      color: app.fallbackColor ?? fallbackColor,
      size: size * 0.56,
    ),
  );
}

class _InstalledAppPickerSheet extends ConsumerStatefulWidget {
  final String? title;
  final String? currentAppKey;
  final bool allowClear;
  final bool prioritizeAudioApps;

  const _InstalledAppPickerSheet({
    this.title,
    this.currentAppKey,
    this.allowClear = false,
    this.prioritizeAudioApps = false,
  });

  @override
  ConsumerState<_InstalledAppPickerSheet> createState() =>
      _InstalledAppPickerSheetState();
}

class _InstalledAppPickerSheetState
    extends ConsumerState<_InstalledAppPickerSheet> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(cabinLauncherProvider.notifier).loadInstalledApps(),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final retro = RsRetroPalette.maybeOf(context);
    final primary = retro?.ink ?? Theme.of(context).colorScheme.primary;
    final bgColor = retro?.bg ?? Theme.of(context).scaffoldBackgroundColor;
    final borderColor = retro?.ink ?? primary.withValues(alpha: 0.35);
    final launcherState = ref.watch(cabinLauncherProvider);
    final launcherNotifier = ref.read(cabinLauncherProvider.notifier);

    final filtered = launcherState.installedApps.where((app) {
      if (_query.isEmpty) return true;
      return app.label.toLowerCase().contains(_query) ||
          app.packageName.toLowerCase().contains(_query) ||
          (app.activityName?.toLowerCase().contains(_query) ?? false);
    }).toList();

    if (widget.prioritizeAudioApps) {
      filtered.sort((a, b) {
        final aAudio = a.isAudioOrDspApp;
        final bAudio = b.isAudioOrDspApp;
        if (aAudio && !bAudio) return -1;
        if (!aAudio && bAudio) return 1;
        return a.label.toLowerCase().compareTo(b.label.toLowerCase());
      });
    }

    final radius = retro != null
        ? BorderRadius.zero
        : const BorderRadius.vertical(top: Radius.circular(20));

    return SafeArea(
      child: FractionallySizedBox(
        heightFactor: 0.88,
        child: Material(
          color: bgColor,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: retro != null
                ? BorderSide(color: retro.ink, width: 1.8)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title ??
                            l10n.pick(
                              'SELECCIONAR APLICACIÓN',
                              'SELECT APPLICATION',
                            ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: retro != null
                            ? AppTheme.rsMatrixStyle(
                                fontSize: 15,
                                color: retro.ink,
                              )
                            : AppTheme.renaultSportHeaderStyle(
                                fontSize: 15.5,
                                color: primary,
                              ),
                      ),
                    ),
                    if (widget.allowClear &&
                        widget.currentAppKey != null &&
                        widget.currentAppKey!.isNotEmpty)
                      TextButton.icon(
                        onPressed: () {
                          TactileSoundHook.playTap();
                          Navigator.of(context)
                              .pop(const InstalledAppPickerResult.cleared());
                        },
                        icon: Icon(
                          Icons.link_off_rounded,
                          size: 16,
                          color: retro?.accent ??
                              RenaultSportPalette.revLimiterRed,
                        ),
                        label: Text(
                          l10n.pick('DESVINCULAR', 'CLEAR'),
                          style: retro != null
                              ? AppTheme.rsMatrixStyle(
                                  fontSize: 11,
                                  color: retro.accent,
                                )
                              : const TextStyle(fontSize: 11.5),
                        ),
                      ),
                    IconButton(
                      tooltip: l10n.pick('Actualizar lista', 'Refresh list'),
                      onPressed: () {
                        TactileSoundHook.playTap();
                        launcherNotifier.loadInstalledApps(forceRefresh: true);
                      },
                      icon: Icon(Icons.refresh_rounded, color: retro?.ink),
                    ),
                    IconButton(
                      tooltip: l10n.pick('Cerrar', 'Close'),
                      onPressed: () {
                        TactileSoundHook.playTap();
                        Navigator.of(context).pop();
                      },
                      icon: Icon(Icons.close_rounded, color: retro?.ink),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _searchController,
                  onChanged: (v) =>
                      setState(() => _query = v.trim().toLowerCase()),
                  style: retro != null
                      ? AppTheme.rsMatrixStyle(fontSize: 12.5, color: retro.ink)
                      : null,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: widget.prioritizeAudioApps
                        ? l10n.pick(
                            'Buscar DSP, EQ o cualquier app instalada...',
                            'Search DSP, EQ or any installed app...',
                          )
                        : l10n.pick(
                            'Buscar aplicación instalada...',
                            'Search installed app...',
                          ),
                    prefixIcon: Icon(Icons.search_rounded, color: retro?.ink),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                            icon: Icon(Icons.clear_rounded, color: retro?.ink),
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: launcherState.isLoadingApps
                      ? const Center(child: CircularProgressIndicator())
                      : filtered.isEmpty
                          ? Center(
                              child: Text(
                                l10n.pick(
                                  'No se encontraron aplicaciones instaladas.',
                                  'No installed apps found.',
                                ),
                                style: retro != null
                                    ? AppTheme.rsMatrixStyle(
                                        fontSize: 12.5,
                                        color: retro.muted,
                                      )
                                    : const TextStyle(fontSize: 13),
                              ),
                            )
                          : Scrollbar(
                              controller: _scrollController,
                              thumbVisibility: true,
                              child: ListView.separated(
                                controller: _scrollController,
                                itemCount: filtered.length,
                                separatorBuilder: (_, __) => Divider(
                                  height: 1,
                                  color: retro?.line.withValues(alpha: 0.45),
                                ),
                                itemBuilder: (context, index) {
                                  final app = filtered[index];
                                  final isSelected =
                                      widget.currentAppKey != null &&
                                          app.matchesStoredKey(
                                            widget.currentAppKey!,
                                          );
                                  final subtitle = app.activityName != null &&
                                          app.activityName!.isNotEmpty
                                      ? '${app.packageName} · ${app.activityName!.split('.').last}'
                                      : app.packageName;

                                  return Material(
                                    color: isSelected
                                        ? (retro != null
                                            ? retro.inverseBg
                                            : primary.withValues(alpha: 0.14))
                                        : Colors.transparent,
                                    child: ListTile(
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      leading: _buildCabinAppIcon(
                                        app,
                                        primary,
                                        size: 40,
                                        squareRetro: retro != null,
                                      ),
                                      title: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              retro != null
                                                  ? app.label.toUpperCase()
                                                  : app.label,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: retro != null
                                                  ? AppTheme.rsMatrixStyle(
                                                      fontSize: 12.5,
                                                      color: isSelected
                                                          ? retro.inverseFg
                                                          : retro.ink,
                                                    )
                                                  : const TextStyle(
                                                      fontSize: 13.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                            ),
                                          ),
                                          if (widget.prioritizeAudioApps &&
                                              app.isAudioOrDspApp) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: isSelected &&
                                                        retro != null
                                                    ? retro.bg
                                                    : (retro != null
                                                        ? retro.panel
                                                        : primary.withValues(
                                                            alpha: 0.16,
                                                          )),
                                                borderRadius: retro != null
                                                    ? BorderRadius.zero
                                                    : BorderRadius.circular(6),
                                                border: Border.all(
                                                  color: borderColor,
                                                  width:
                                                      retro != null ? 1.0 : 0.8,
                                                ),
                                              ),
                                              child: Text(
                                                'DSP / AUDIO',
                                                style: retro != null
                                                    ? AppTheme.rsMatrixStyle(
                                                        fontSize: 9.0,
                                                        color: retro.ink,
                                                      )
                                                    : TextStyle(
                                                        fontSize: 9.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: primary,
                                                      ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      subtitle: Text(
                                        subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: retro != null
                                            ? AppTheme.rsMatrixStyle(
                                                fontSize: 10,
                                                color: isSelected
                                                    ? retro.inverseFg
                                                    : retro.muted,
                                              )
                                            : const TextStyle(fontSize: 11),
                                      ),
                                      trailing: isSelected
                                          ? Icon(
                                              Icons.check_rounded,
                                              color: retro != null
                                                  ? retro.inverseFg
                                                  : primary,
                                            )
                                          : null,
                                      onTap: () {
                                        TactileSoundHook.playTap();
                                        Navigator.of(context).pop(
                                          InstalledAppPickerResult.selected(
                                              app),
                                        );
                                      },
                                    ),
                                  );
                                },
                              ),
                            ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _LauncherTab { favorites, all }

enum _AllAppsFilter { all, audioDsp, navigation, recent }

class _CabinAppsDrawerSheet extends ConsumerStatefulWidget {
  const _CabinAppsDrawerSheet();

  @override
  ConsumerState<_CabinAppsDrawerSheet> createState() =>
      _CabinAppsDrawerSheetState();
}

class _CabinAppsDrawerSheetState extends ConsumerState<_CabinAppsDrawerSheet> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  late _LauncherTab _activeTab;
  _AllAppsFilter _filter = _AllAppsFilter.all;
  bool _userChangedTab = false;
  bool _gridView = true;
  bool _editMode = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    final hasFavs = ref.read(cabinLauncherProvider).favoritePackages.isNotEmpty;
    _activeTab = hasFavs ? _LauncherTab.favorites : _LauncherTab.all;
    Future.microtask(
      () => ref.read(cabinLauncherProvider.notifier).loadInstalledApps(),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _launchAndClose(
    InstalledCabinApp app, {
    bool splitScreen = false,
  }) {
    TactileSoundHook.playTap();
    Navigator.of(context).pop();
    unawaited(
      ref.read(cabinLauncherProvider.notifier).launchApp(
            app,
            splitScreen: splitScreen,
          ),
    );
  }

  Future<void> _showAppContextSheet(
    BuildContext parentContext,
    InstalledCabinApp app, {
    required bool isWide,
  }) async {
    HapticFeedback.mediumImpact();
    TactileSoundHook.playTap();
    final l10n = parentContext.l10n;
    final retro = RsRetroPalette.maybeOf(parentContext);
    final launcherState = ref.read(cabinLauncherProvider);
    final launcherNotifier = ref.read(cabinLauncherProvider.notifier);
    final isFav = launcherState.isFavorite(app);
    final primary = retro?.ink ?? Theme.of(parentContext).colorScheme.primary;

    await showModalBottomSheet<void>(
      context: parentContext,
      backgroundColor:
          retro?.bg ?? Theme.of(parentContext).scaffoldBackgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: retro != null
            ? BorderRadius.zero
            : const BorderRadius.vertical(top: Radius.circular(18)),
        side: retro != null
            ? BorderSide(color: retro.ink, width: 1.8)
            : BorderSide.none,
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _buildCabinAppIcon(
                      app,
                      primary,
                      size: 38,
                      squareRetro: retro != null,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            retro != null ? app.label.toUpperCase() : app.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: retro != null
                                ? AppTheme.rsMatrixStyle(
                                    fontSize: 13.5,
                                    color: retro.ink,
                                  )
                                : const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                          ),
                          Text(
                            app.packageName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: retro != null
                                ? AppTheme.rsMatrixStyle(
                                    fontSize: 10,
                                    color: retro.muted,
                                  )
                                : const TextStyle(fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 16),
                ListTile(
                  dense: true,
                  leading: Icon(Icons.open_in_new_rounded, color: primary),
                  title: Text(l10n.pick('Abrir aplicación', 'Open app')),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _launchAndClose(app);
                  },
                ),
                if (isWide)
                  ListTile(
                    dense: true,
                    leading: Icon(Icons.splitscreen_rounded, color: primary),
                    title: Text(
                      l10n.pick(
                        'Abrir en pantalla dividida',
                        'Open in split screen',
                      ),
                    ),
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      _launchAndClose(app, splitScreen: true);
                    },
                  ),
                ListTile(
                  dense: true,
                  leading: Icon(
                    isFav ? Icons.star_rounded : Icons.star_border_rounded,
                    color: isFav
                        ? (retro?.accent ??
                            RenaultSportPalette.siriusLiquidYellow)
                        : primary,
                  ),
                  title: Text(
                    isFav
                        ? l10n.pick(
                            'Quitar de favoritas',
                            'Remove from favorites',
                          )
                        : l10n.pick(
                            'Agregar a favoritas',
                            'Add to favorites',
                          ),
                  ),
                  onTap: () {
                    TactileSoundHook.playTap();
                    Navigator.of(sheetCtx).pop();
                    launcherNotifier.toggleFavorite(app.appKey);
                  },
                ),
                if (isFav)
                  ListTile(
                    dense: true,
                    leading: Icon(
                      Icons.vertical_align_top_rounded,
                      color: primary,
                    ),
                    title: Text(l10n.pick('Mover al inicio', 'Move to front')),
                    onTap: () {
                      TactileSoundHook.playTap();
                      Navigator.of(sheetCtx).pop();
                      launcherNotifier.moveFavoriteToFront(app.appKey);
                    },
                  ),
                ListTile(
                  dense: true,
                  leading: Icon(Icons.equalizer_rounded, color: primary),
                  title: Text(
                    l10n.pick(
                      'Usar en botón DSP de Multimedia',
                      'Set as Multimedia DSP button',
                    ),
                  ),
                  onTap: () {
                    TactileSoundHook.playTap();
                    Navigator.of(sheetCtx).pop();
                    ref
                        .read(appSettingsProvider.notifier)
                        .setMultimediaDspShortcutApp(
                          packageName: app.packageName,
                          activityName: app.activityName,
                          appLabel: app.label,
                        );
                    if (mounted) {
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          SnackBar(
                            behavior: SnackBarBehavior.floating,
                            content: Text(
                              l10n.pick(
                                'Botón DSP vinculado a ${app.label}',
                                'DSP button linked to ${app.label}',
                              ),
                            ),
                          ),
                        );
                    }
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  List<InstalledCabinApp> _filteredAllApps(CabinLauncherState state) {
    final Iterable<InstalledCabinApp> base;
    if (_query.isNotEmpty) {
      base = state.installedApps.where(
        (app) =>
            app.label.toLowerCase().contains(_query) ||
            app.packageName.toLowerCase().contains(_query) ||
            (app.activityName?.toLowerCase().contains(_query) ?? false),
      );
    } else {
      base = switch (_filter) {
        _AllAppsFilter.all => state.installedApps,
        _AllAppsFilter.audioDsp =>
          state.installedApps.where((a) => a.isAudioOrDspApp),
        _AllAppsFilter.navigation =>
          state.installedApps.where((a) => a.isNavigationApp),
        _AllAppsFilter.recent => state.recentApps,
      };
    }
    return base.toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final retro = RsRetroPalette.maybeOf(context);
    final primary = retro?.ink ?? Theme.of(context).colorScheme.primary;
    final bgColor = retro?.bg ?? Theme.of(context).scaffoldBackgroundColor;
    ref.listen<List<String>>(
      cabinLauncherProvider.select((s) => s.favoritePackages),
      (prev, next) {
        if (!_userChangedTab &&
            (prev == null || prev.isEmpty) &&
            next.isNotEmpty &&
            _activeTab == _LauncherTab.all &&
            mounted) {
          setState(() => _activeTab = _LauncherTab.favorites);
        }
      },
    );
    final launcherState = ref.watch(cabinLauncherProvider);
    final launcherNotifier = ref.read(cabinLauncherProvider.notifier);
    final launcherService = ref.read(carLauncherServiceProvider);

    final favorites = launcherState.favoriteApps;
    final recents = launcherState.recentApps;
    final filteredAll = _filteredAllApps(launcherState);
    final effectiveEditMode = _editMode &&
        _activeTab == _LauncherTab.favorites &&
        _query.isEmpty &&
        favorites.length >= 2;
    final showFavoritesBody =
        _activeTab == _LauncherTab.favorites && _query.isEmpty;
    final isWide = MediaQuery.sizeOf(context).width >= 600;
    final radius = retro != null
        ? BorderRadius.zero
        : const BorderRadius.vertical(top: Radius.circular(20));

    return SafeArea(
      child: FractionallySizedBox(
        heightFactor: 0.92,
        child: Material(
          color: bgColor,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: retro != null
                ? BorderSide(color: retro.ink, width: 1.8)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Encabezado compacto (1 fila responsive)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'CAR LAUNCHER',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: retro != null
                            ? AppTheme.rsMatrixStyle(
                                fontSize: 16,
                                color: retro.ink,
                              )
                            : AppTheme.renaultSportHeaderStyle(
                                fontSize: 16,
                                color: primary,
                              ),
                      ),
                    ),
                    if (_activeTab == _LauncherTab.favorites &&
                        _query.isEmpty &&
                        favorites.length >= 2)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: OutlinedButton(
                          key: const ValueKey<String>('launcher_sort_toggle'),
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            backgroundColor: effectiveEditMode
                                ? (retro?.inverseBg ??
                                    primary.withValues(alpha: 0.2))
                                : null,
                            shape: retro != null
                                ? const RoundedRectangleBorder(
                                    borderRadius: BorderRadius.zero,
                                  )
                                : null,
                            side: BorderSide(
                              color: retro?.ink ?? primary,
                            ),
                          ),
                          onPressed: () {
                            TactileSoundHook.playTap();
                            setState(() => _editMode = !_editMode);
                          },
                          child: Text(
                            effectiveEditMode
                                ? l10n.pick('LISTO', 'DONE')
                                : l10n.pick('ORDENAR', 'SORT'),
                            style: retro != null
                                ? AppTheme.rsMatrixStyle(
                                    fontSize: 11,
                                    color: effectiveEditMode
                                        ? retro.inverseFg
                                        : retro.ink,
                                  )
                                : const TextStyle(fontSize: 11.5),
                          ),
                        ),
                      ),
                    IconButton(
                      tooltip: l10n.pick(
                        'Establecer como Launcher predeterminado',
                        'Set as default Launcher',
                      ),
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        TactileSoundHook.playTap();
                        launcherService.openAndroid17DefaultLauncherSelector();
                      },
                      icon: Icon(Icons.home_rounded, color: retro?.ink),
                    ),
                    IconButton(
                      tooltip: l10n.pick('Actualizar apps', 'Refresh apps'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        TactileSoundHook.playTap();
                        launcherNotifier.loadInstalledApps(forceRefresh: true);
                      },
                      icon: Icon(Icons.refresh_rounded, color: retro?.ink),
                    ),
                    IconButton(
                      tooltip: l10n.pick('Cerrar', 'Close'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        TactileSoundHook.playTap();
                        Navigator.of(context).pop();
                      },
                      icon: Icon(Icons.close_rounded, color: retro?.ink),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // 2. Pestañas Favoritas / Todas + alternar Cuadrícula / Lista
                Row(
                  children: [
                    Expanded(
                      child: _LauncherTabPill(
                        key: const ValueKey<String>('launcher_tab_favorites'),
                        label:
                            '${l10n.pick('FAVORITAS', 'FAVORITES')} (${favorites.length})',
                        selected: _activeTab == _LauncherTab.favorites &&
                            _query.isEmpty,
                        retro: retro,
                        primary: primary,
                        onTap: () {
                          TactileSoundHook.playTap();
                          setState(() {
                            _userChangedTab = true;
                            _activeTab = _LauncherTab.favorites;
                            if (_query.isNotEmpty) {
                              _searchController.clear();
                              _query = '';
                            }
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _LauncherTabPill(
                        key: const ValueKey<String>('launcher_tab_all'),
                        label:
                            '${l10n.pick('TODAS', 'ALL')} (${launcherState.installedApps.length})',
                        selected:
                            _activeTab == _LauncherTab.all || _query.isNotEmpty,
                        retro: retro,
                        primary: primary,
                        onTap: () {
                          TactileSoundHook.playTap();
                          setState(() {
                            _userChangedTab = true;
                            _activeTab = _LauncherTab.all;
                            _editMode = false;
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      key: const ValueKey<String>('launcher_view_mode_toggle'),
                      tooltip: _gridView
                          ? l10n.pick('Vista de lista', 'List view')
                          : l10n.pick('Vista de cuadrícula', 'Grid view'),
                      style: IconButton.styleFrom(
                        shape: retro != null
                            ? const RoundedRectangleBorder(
                                borderRadius: BorderRadius.zero,
                              )
                            : null,
                        side: BorderSide(
                          color: retro?.line ?? primary.withValues(alpha: 0.35),
                        ),
                      ),
                      onPressed: () {
                        TactileSoundHook.playTap();
                        setState(() => _gridView = !_gridView);
                      },
                      icon: Icon(
                        _gridView
                            ? Icons.view_list_rounded
                            : Icons.grid_view_rounded,
                        color: retro?.ink ?? primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // 3. Buscador global instantáneo
                TextField(
                  controller: _searchController,
                  onChanged: (v) {
                    setState(() {
                      _query = v.trim().toLowerCase();
                      if (_query.isNotEmpty) _editMode = false;
                    });
                  },
                  style: retro != null
                      ? AppTheme.rsMatrixStyle(fontSize: 12.5, color: retro.ink)
                      : null,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: l10n.pick(
                      'Buscar en todas las apps instaladas...',
                      'Search across all installed apps...',
                    ),
                    prefixIcon: Icon(Icons.search_rounded, color: retro?.ink),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                            icon: Icon(Icons.clear_rounded, color: retro?.ink),
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 10),

                // 4. Cuerpo único 100% scrolleable
                Expanded(
                  child: launcherState.isLoadingApps &&
                          launcherState.installedApps.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : Scrollbar(
                          controller: _scrollController,
                          thumbVisibility: true,
                          child: CustomScrollView(
                            controller: _scrollController,
                            physics: const AlwaysScrollableScrollPhysics(),
                            slivers: showFavoritesBody
                                ? _buildFavoritesSlivers(
                                    context,
                                    l10n: l10n,
                                    retro: retro,
                                    primary: primary,
                                    favorites: favorites,
                                    recents: recents,
                                    editMode: effectiveEditMode,
                                    isWide: isWide,
                                    launcherNotifier: launcherNotifier,
                                  )
                                : _buildAllAppsSlivers(
                                    context,
                                    l10n: l10n,
                                    retro: retro,
                                    primary: primary,
                                    apps: filteredAll,
                                    launcherState: launcherState,
                                    launcherNotifier: launcherNotifier,
                                    isWide: isWide,
                                  ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildFavoritesSlivers(
    BuildContext context, {
    required AppL10n l10n,
    required RsRetroPalette? retro,
    required Color primary,
    required List<InstalledCabinApp> favorites,
    required List<InstalledCabinApp> recents,
    required bool editMode,
    required bool isWide,
    required CabinLauncherNotifier launcherNotifier,
  }) {
    final slivers = <Widget>[];

    if (recents.isNotEmpty && !editMode) {
      slivers.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.pick('RECIENTES', 'RECENT'),
                  style: retro != null
                      ? AppTheme.rsMatrixStyle(
                          fontSize: 10.5,
                          color: retro.muted,
                        )
                      : TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: RenaultSportPalette.subtleText(context),
                        ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 50,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: recents.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final app = recents[index];
                      return InkWell(
                        borderRadius: retro != null
                            ? BorderRadius.zero
                            : BorderRadius.circular(10),
                        onTap: () => _launchAndClose(app),
                        onLongPress: () => _showAppContextSheet(
                          context,
                          app,
                          isWide: isWide,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: retro?.panel ??
                                Theme.of(context).cardTheme.color,
                            borderRadius: retro != null
                                ? BorderRadius.zero
                                : BorderRadius.circular(10),
                            border: Border.all(
                              color:
                                  retro?.line ?? primary.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _buildCabinAppIcon(
                                app,
                                primary,
                                size: 30,
                                squareRetro: retro != null,
                              ),
                              const SizedBox(width: 8),
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 110),
                                child: Text(
                                  retro != null
                                      ? app.label.toUpperCase()
                                      : app.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: retro != null
                                      ? AppTheme.rsMatrixStyle(
                                          fontSize: 11,
                                          color: retro.ink,
                                        )
                                      : const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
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
          ),
        ),
      );
    }

    slivers.add(
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Text(
                '${l10n.pick('FAVORITAS', 'FAVORITES')} '
                '${favorites.length}/${CabinLauncherNotifier.maxFavorites}',
                style: retro != null
                    ? AppTheme.rsMatrixStyle(
                        fontSize: 10.5,
                        color: retro.muted,
                      )
                    : TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: RenaultSportPalette.subtleText(context),
                      ),
              ),
              const Spacer(),
              Text(
                editMode
                    ? l10n.pick(
                        'Usa < > para reordenar',
                        'Use < > to reorder',
                      )
                    : l10n.pick(
                        'Mantén pulsado para opciones',
                        'Long press for options',
                      ),
                style: retro != null
                    ? AppTheme.rsMatrixStyle(
                        fontSize: 10,
                        color: retro.muted,
                      )
                    : TextStyle(
                        fontSize: 10.5,
                        color: RenaultSportPalette.subtleText(context),
                      ),
              ),
            ],
          ),
        ),
      ),
    );

    if (favorites.isEmpty) {
      slivers.add(
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.star_outline_rounded,
                  size: 40,
                  color: retro?.muted ?? primary,
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.pick(
                    'Aún no hay apps favoritas.',
                    'No favorite apps yet.',
                  ),
                  style: retro != null
                      ? AppTheme.rsMatrixStyle(fontSize: 13, color: retro.ink)
                      : const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                ),
                const SizedBox(height: 10),
                ElevatedButton.icon(
                  onPressed: () {
                    TactileSoundHook.playTap();
                    setState(() => _activeTab = _LauncherTab.all);
                  },
                  icon: const Icon(Icons.apps_rounded, size: 18),
                  label: Text(l10n.pick('EXPLORAR APPS', 'BROWSE APPS')),
                ),
              ],
            ),
          ),
        ),
      );
      return slivers;
    }

    if (_gridView || editMode) {
      slivers.add(
        SliverPadding(
          padding: const EdgeInsets.only(bottom: 16),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: isWide ? 156 : 132,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: editMode ? 0.88 : 1.05,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final app = favorites[index];
                return _LauncherAppGridTile(
                  key: ValueKey<String>('fav_tile_${app.appKey}_$index'),
                  app: app,
                  retro: retro,
                  primary: primary,
                  editMode: editMode,
                  canMoveLeft: index > 0,
                  canMoveRight: index < favorites.length - 1,
                  onTap: () => _launchAndClose(app),
                  onLongPress: () => _showAppContextSheet(
                    context,
                    app,
                    isWide: isWide,
                  ),
                  onMoveLeft: () {
                    TactileSoundHook.playTap();
                    launcherNotifier.moveFavorite(index, index - 1);
                  },
                  onMoveRight: () {
                    TactileSoundHook.playTap();
                    launcherNotifier.moveFavorite(index, index + 1);
                  },
                  onRemove: () {
                    TactileSoundHook.playTap();
                    launcherNotifier.toggleFavorite(app.appKey);
                  },
                );
              },
              childCount: favorites.length,
            ),
          ),
        ),
      );
    } else {
      slivers.add(
        SliverPadding(
          padding: const EdgeInsets.only(bottom: 16),
          sliver: SliverList.separated(
            itemCount: favorites.length,
            separatorBuilder: (_, __) => Divider(
              height: 1,
              color: retro?.line.withValues(alpha: 0.45),
            ),
            itemBuilder: (context, index) {
              final app = favorites[index];
              return _LauncherAppListTile(
                app: app,
                isFavorite: true,
                retro: retro,
                primary: primary,
                isWide: isWide,
                onTap: () => _launchAndClose(app),
                onLongPress: () => _showAppContextSheet(
                  context,
                  app,
                  isWide: isWide,
                ),
                onToggleFavorite: () {
                  TactileSoundHook.playTap();
                  launcherNotifier.toggleFavorite(app.appKey);
                },
                onSplitScreen: () => _launchAndClose(app, splitScreen: true),
              );
            },
          ),
        ),
      );
    }

    return slivers;
  }

  List<Widget> _buildAllAppsSlivers(
    BuildContext context, {
    required AppL10n l10n,
    required RsRetroPalette? retro,
    required Color primary,
    required List<InstalledCabinApp> apps,
    required CabinLauncherState launcherState,
    required CabinLauncherNotifier launcherNotifier,
    required bool isWide,
  }) {
    final slivers = <Widget>[];

    if (_query.isEmpty) {
      slivers.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _AllAppsFilter.values.map((f) {
                  final selected = _filter == f;
                  final label = switch (f) {
                    _AllAppsFilter.all => l10n.pick('Todas', 'All'),
                    _AllAppsFilter.audioDsp => 'Audio / DSP',
                    _AllAppsFilter.navigation =>
                      l10n.pick('Navegación', 'Navigation'),
                    _AllAppsFilter.recent => l10n.pick('Recientes', 'Recent'),
                  };
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        retro != null ? label.toUpperCase() : label,
                        style: retro != null
                            ? AppTheme.rsMatrixStyle(
                                fontSize: 10.5,
                                color: selected ? retro.inverseFg : retro.ink,
                              )
                            : null,
                      ),
                      selected: selected,
                      onSelected: (_) {
                        TactileSoundHook.playTap();
                        setState(() => _filter = f);
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ),
      );
    }

    if (apps.isEmpty) {
      slivers.add(
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Text(
              l10n.pick(
                'No se encontraron aplicaciones.',
                'No applications found.',
              ),
              style: retro != null
                  ? AppTheme.rsMatrixStyle(fontSize: 12.5, color: retro.muted)
                  : const TextStyle(fontSize: 13),
            ),
          ),
        ),
      );
      return slivers;
    }

    if (_gridView) {
      slivers.add(
        SliverPadding(
          padding: const EdgeInsets.only(bottom: 16),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: isWide ? 156 : 132,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.0,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final app = apps[index];
                final isFav = launcherState.isFavorite(app);
                return _LauncherAppGridTile(
                  app: app,
                  retro: retro,
                  primary: primary,
                  showFavoriteBadge: true,
                  isFavorite: isFav,
                  onToggleFavorite: () {
                    TactileSoundHook.playTap();
                    launcherNotifier.toggleFavorite(app.appKey);
                  },
                  onTap: () => _launchAndClose(app),
                  onLongPress: () => _showAppContextSheet(
                    context,
                    app,
                    isWide: isWide,
                  ),
                );
              },
              childCount: apps.length,
            ),
          ),
        ),
      );
    } else {
      slivers.add(
        SliverPadding(
          padding: const EdgeInsets.only(bottom: 16),
          sliver: SliverList.separated(
            itemCount: apps.length,
            separatorBuilder: (_, __) => Divider(
              height: 1,
              color: retro?.line.withValues(alpha: 0.45),
            ),
            itemBuilder: (context, index) {
              final app = apps[index];
              final isFav = launcherState.isFavorite(app);
              return _LauncherAppListTile(
                app: app,
                isFavorite: isFav,
                retro: retro,
                primary: primary,
                isWide: isWide,
                onTap: () => _launchAndClose(app),
                onLongPress: () => _showAppContextSheet(
                  context,
                  app,
                  isWide: isWide,
                ),
                onToggleFavorite: () {
                  TactileSoundHook.playTap();
                  launcherNotifier.toggleFavorite(app.appKey);
                },
                onSplitScreen: () => _launchAndClose(app, splitScreen: true),
              );
            },
          ),
        ),
      );
    }

    return slivers;
  }
}

class _LauncherTabPill extends StatelessWidget {
  final String label;
  final bool selected;
  final RsRetroPalette? retro;
  final Color primary;
  final VoidCallback onTap;

  const _LauncherTabPill({
    super.key,
    required this.label,
    required this.selected,
    required this.retro,
    required this.primary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = retro != null
        ? (selected ? retro!.inverseBg : retro!.panel)
        : (selected
            ? primary.withValues(alpha: 0.2)
            : Theme.of(context).cardTheme.color);
    final fgColor = retro != null
        ? (selected ? retro!.inverseFg : retro!.ink)
        : (selected ? primary : null);
    final borderColor = retro != null
        ? (selected ? retro!.ink : retro!.line)
        : (selected ? primary : primary.withValues(alpha: 0.25));

    return InkWell(
      onTap: onTap,
      borderRadius:
          retro != null ? BorderRadius.zero : BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius:
              retro != null ? BorderRadius.zero : BorderRadius.circular(10),
          border: Border.all(
            color: borderColor,
            width: selected ? 1.6 : 1.0,
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: retro != null
              ? AppTheme.rsMatrixStyle(
                  fontSize: 11.5,
                  color: selected ? retro!.inverseFg : retro!.ink,
                )
              : TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: fgColor,
                ),
        ),
      ),
    );
  }
}

class _LauncherAppGridTile extends StatelessWidget {
  final InstalledCabinApp app;
  final RsRetroPalette? retro;
  final Color primary;
  final bool showFavoriteBadge;
  final bool isFavorite;
  final bool editMode;
  final bool canMoveLeft;
  final bool canMoveRight;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback? onToggleFavorite;
  final VoidCallback? onMoveLeft;
  final VoidCallback? onMoveRight;
  final VoidCallback? onRemove;

  const _LauncherAppGridTile({
    super.key,
    required this.app,
    required this.retro,
    required this.primary,
    required this.onTap,
    required this.onLongPress,
    this.showFavoriteBadge = false,
    this.isFavorite = false,
    this.editMode = false,
    this.canMoveLeft = false,
    this.canMoveRight = false,
    this.onToggleFavorite,
    this.onMoveLeft,
    this.onMoveRight,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final radius =
        retro != null ? BorderRadius.zero : BorderRadius.circular(14);

    return Material(
      color: retro?.panel ?? Theme.of(context).cardTheme.color,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
          color: editMode
              ? (retro?.accent ?? primary)
              : (retro?.line ?? primary.withValues(alpha: 0.28)),
          width: editMode ? 1.6 : 1.0,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: editMode ? null : onTap,
        onLongPress: onLongPress,
        child: Stack(
          children: [
            Positioned.fill(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  6,
                  editMode ? 6 : 10,
                  6,
                  editMode ? 2 : 8,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _buildCabinAppIcon(
                      app,
                      primary,
                      size: editMode ? 36 : 44,
                      squareRetro: retro != null,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      retro != null ? app.label.toUpperCase() : app.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: retro != null
                          ? AppTheme.rsMatrixStyle(
                              fontSize: 10.5,
                              color: retro!.ink,
                            )
                          : const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              height: 1.15,
                            ),
                    ),
                    if (editMode) ...[
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _TinyOrderButton(
                            icon: Icons.chevron_left_rounded,
                            color: retro?.ink ?? primary,
                            onPressed: canMoveLeft ? onMoveLeft : null,
                          ),
                          _TinyOrderButton(
                            icon: Icons.close_rounded,
                            color: retro?.accent ??
                                RenaultSportPalette.revLimiterRed,
                            onPressed: onRemove,
                          ),
                          _TinyOrderButton(
                            icon: Icons.chevron_right_rounded,
                            color: retro?.ink ?? primary,
                            onPressed: canMoveRight ? onMoveRight : null,
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (showFavoriteBadge && !editMode)
              Positioned(
                top: 2,
                right: 2,
                child: IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 30,
                    minHeight: 30,
                  ),
                  onPressed: onToggleFavorite,
                  icon: Icon(
                    isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
                    size: 19,
                    color: isFavorite
                        ? (retro?.accent ??
                            RenaultSportPalette.siriusLiquidYellow)
                        : (retro?.muted),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TinyOrderButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback? onPressed;

  const _TinyOrderButton({
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPressed,
      child: SizedBox(
        width: 28,
        height: 28,
        child: Icon(
          icon,
          size: 19,
          color: onPressed != null ? color : color.withValues(alpha: 0.28),
        ),
      ),
    );
  }
}

class _LauncherAppListTile extends StatelessWidget {
  final InstalledCabinApp app;
  final bool isFavorite;
  final RsRetroPalette? retro;
  final Color primary;
  final bool isWide;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onToggleFavorite;
  final VoidCallback onSplitScreen;

  const _LauncherAppListTile({
    required this.app,
    required this.isFavorite,
    required this.retro,
    required this.primary,
    required this.isWide,
    required this.onTap,
    required this.onLongPress,
    required this.onToggleFavorite,
    required this.onSplitScreen,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final subtitle = app.activityName != null && app.activityName!.isNotEmpty
        ? '${app.packageName} · ${app.activityName!.split('.').last}'
        : app.packageName;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      leading: _buildCabinAppIcon(
        app,
        primary,
        size: 40,
        squareRetro: retro != null,
      ),
      title: Text(
        retro != null ? app.label.toUpperCase() : app.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: retro != null
            ? AppTheme.rsMatrixStyle(fontSize: 12.5, color: retro!.ink)
            : const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: retro != null
            ? AppTheme.rsMatrixStyle(fontSize: 10, color: retro!.muted)
            : const TextStyle(fontSize: 11),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isWide)
            IconButton(
              tooltip: l10n.pick(
                'Abrir en pantalla dividida',
                'Open in split screen',
              ),
              visualDensity: VisualDensity.compact,
              onPressed: onSplitScreen,
              icon: Icon(
                Icons.splitscreen_rounded,
                size: 18,
                color: retro?.ink ?? primary,
              ),
            ),
          IconButton(
            tooltip: isFavorite
                ? l10n.pick('Quitar de favoritas', 'Remove from favorites')
                : l10n.pick('Agregar a favoritas', 'Add to favorites'),
            visualDensity: VisualDensity.compact,
            onPressed: onToggleFavorite,
            icon: Icon(
              isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
              color: isFavorite
                  ? (retro?.accent ?? RenaultSportPalette.siriusLiquidYellow)
                  : retro?.muted,
            ),
          ),
        ],
      ),
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}
