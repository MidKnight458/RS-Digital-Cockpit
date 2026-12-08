import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/launcher/car_launcher_service.dart';
import '../../../core/theme/app_theme.dart';

/// Abre el cajón modal de Apps Favoritas / Car Launcher Android.
Future<void> showCabinAppsDrawerSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => const _CabinAppsDrawerSheet(),
  );
}

class _CabinAppsDrawerSheet extends ConsumerStatefulWidget {
  const _CabinAppsDrawerSheet();

  @override
  ConsumerState<_CabinAppsDrawerSheet> createState() =>
      _CabinAppsDrawerSheetState();
}

class _CabinAppsDrawerSheetState extends ConsumerState<_CabinAppsDrawerSheet> {
  final TextEditingController _searchController = TextEditingController();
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
    super.dispose();
  }

  Widget _buildAppIcon(InstalledCabinApp app, Color fallbackColor) {
    if (app.iconBytes != null && app.iconBytes!.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.memory(
          app.iconBytes!,
          width: 38,
          height: 38,
          fit: BoxFit.cover,
        ),
      );
    }
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: (app.fallbackColor ?? fallbackColor).withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(
        app.fallbackIcon ?? Icons.apps_rounded,
        color: app.fallbackColor ?? fallbackColor,
        size: 22,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final launcherState = ref.watch(cabinLauncherProvider);
    final launcherNotifier = ref.read(cabinLauncherProvider.notifier);
    final launcherService = ref.read(carLauncherServiceProvider);
    final primary = Theme.of(context).colorScheme.primary;
    final favorites = launcherState.favoriteApps;
    final filteredInstalled = launcherState.installedApps.where((app) {
      if (_query.isEmpty) return true;
      return app.label.toLowerCase().contains(_query) ||
          app.packageName.toLowerCase().contains(_query);
    }).toList();

    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.5,
        maxChildSize: 0.92,
        builder: (context, scrollController) {
          final isWide = MediaQuery.sizeOf(context).width >= 600;
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      l10n.pick(
                        'CAR LAUNCHER • APPS FAVORITAS',
                        'CAR LAUNCHER • FAVORITE APPS',
                      ),
                      style: AppTheme.renaultSportHeaderStyle(
                        fontSize: 16,
                        color: primary,
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed:
                          launcherService.openAndroid17DefaultLauncherSelector,
                      icon: const Icon(Icons.home_rounded, size: 16),
                      label: Text(
                        l10n.pick(
                            'CONFIGURAR LAUNCHER', 'SET DEFAULT LAUNCHER'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (favorites.isNotEmpty) ...[
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: favorites.map((app) {
                      return Container(
                        width: isWide ? 168 : 148,
                        decoration: BoxDecoration(
                          color: Theme.of(context).cardTheme.color,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: primary.withValues(alpha: 0.3),
                          ),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            Navigator.of(context).pop();
                            launcherService.launchPackage(
                              app.packageName,
                              fallbackWebUrl: app.fallbackWebUrl,
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                _buildAppIcon(app, primary),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    app.label,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (isWide)
                                  IconButton(
                                    tooltip: l10n.pick(
                                      'Abrir en pantalla dividida',
                                      'Open in split screen',
                                    ),
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                      minWidth: 26,
                                      minHeight: 26,
                                    ),
                                    onPressed: () {
                                      Navigator.of(context).pop();
                                      launcherService.launchPackage(
                                        app.packageName,
                                        fallbackWebUrl: app.fallbackWebUrl,
                                        splitScreen: true,
                                      );
                                    },
                                    icon: Icon(
                                      Icons.splitscreen_rounded,
                                      size: 16,
                                      color: primary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const Divider(height: 22),
                ] else ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: primary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.star_outline_rounded,
                          size: 18,
                          color: primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.pick(
                              'Sin apps favoritas aún. Toca la estrella ★ en tus aplicaciones instaladas abajo para fijarlas aquí.',
                              'No favorite apps yet. Tap the star ★ on your installed apps below to pin them here.',
                            ),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: _searchController,
                  onChanged: (v) =>
                      setState(() => _query = v.trim().toLowerCase()),
                  decoration: InputDecoration(
                    hintText: l10n.pick(
                      'Buscar aplicación instalada en Android...',
                      'Search installed Android app...',
                    ),
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                            icon: const Icon(Icons.clear_rounded),
                          )
                        : IconButton(
                            tooltip: l10n.pick(
                              'Actualizar lista',
                              'Refresh list',
                            ),
                            onPressed: () => launcherNotifier.loadInstalledApps(
                              forceRefresh: true,
                            ),
                            icon: const Icon(Icons.refresh_rounded),
                          ),
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: launcherState.isLoadingApps
                      ? const Center(child: CircularProgressIndicator())
                      : filteredInstalled.isEmpty
                          ? Center(
                              child: Text(
                                l10n.pick(
                                  'No se encontraron aplicaciones instaladas.',
                                  'No installed apps found.',
                                ),
                                style: const TextStyle(fontSize: 13),
                              ),
                            )
                          : ListView.builder(
                              controller: scrollController,
                              itemCount: filteredInstalled.length,
                              itemBuilder: (context, index) {
                                final app = filteredInstalled[index];
                                final isFav = launcherState.favoritePackages
                                    .contains(app.packageName);
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: _buildAppIcon(app, primary),
                                  title: Text(
                                    app.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    app.packageName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  trailing: IconButton(
                                    tooltip: isFav
                                        ? l10n.pick(
                                            'Quitar de favoritas',
                                            'Remove from favorites',
                                          )
                                        : l10n.pick(
                                            'Agregar a favoritas',
                                            'Add to favorites',
                                          ),
                                    onPressed: () => launcherNotifier
                                        .toggleFavorite(app.packageName),
                                    icon: Icon(
                                      isFav
                                          ? Icons.star_rounded
                                          : Icons.star_border_rounded,
                                      color: isFav
                                          ? RenaultSportPalette
                                              .siriusLiquidYellow
                                          : null,
                                    ),
                                  ),
                                  onTap: () {
                                    Navigator.of(context).pop();
                                    launcherService
                                        .launchPackage(app.packageName);
                                  },
                                );
                              },
                            ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
