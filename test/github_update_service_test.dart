import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_filex/open_filex.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/app_update/models/app_update_models.dart';
import 'package:clio_rs_172_cockpit_telemetry_hub/features/app_update/services/github_update_service.dart';

void main() {
  group('1. AppVersion: parser y comparación semántica', () {
    test('Soporta tags vX.Y.Z y versiones X.Y.Z+build', () {
      final vTag = AppVersion.parse('v2.3.0');
      final vInstalled = AppVersion.parse('2.2.0+177');
      final vSameNoBuild = AppVersion.parse('2.3.0+178');
      final vHigherBuild = AppVersion.parse('2.3.0+179');

      expect(vTag > vInstalled, isTrue);
      expect(vTag.compareTo(vSameNoBuild), equals(0));
      expect(vHigherBuild > vSameNoBuild, isTrue);
      expect(
          AppVersion.parse('1.2') ==
              const AppVersion(major: 1, minor: 2, patch: 0),
          isTrue);
      expect(AppVersion.tryParse('v2.3.0-beta.1'), isNull);
      expect(AppVersion.tryParse('invalid'), isNull);
    });
  });

  group('2. Lista blanca HTTPS de GitHub y sanitización de nombres', () {
    test('Permite únicamente hosts HTTPS oficiales de GitHub sin userInfo', () {
      expect(
        GitHubUpdateService.isAllowedGitHubUri(
          Uri.parse(
              'https://api.github.com/repos/MidKnight458/RS-Digital-Cockpit/releases/latest'),
        ),
        isTrue,
      );
      expect(
        GitHubUpdateService.isAllowedGitHubUri(
          Uri.parse(
              'https://github.com/MidKnight458/RS-Digital-Cockpit/releases/download/v2.3.0/RS-Digital-Cockpit.apk'),
        ),
        isTrue,
      );
      expect(
        GitHubUpdateService.isAllowedGitHubUri(
          Uri.parse(
              'https://objects.githubusercontent.com/github-production-release-asset/12345'),
        ),
        isTrue,
      );
      expect(
        GitHubUpdateService.isAllowedGitHubUri(
          Uri.parse('https://release-assets.githubusercontent.com/file.apk'),
        ),
        isTrue,
      );

      expect(
        GitHubUpdateService.isAllowedGitHubUri(
          Uri.parse('http://github.com/MidKnight458/RS-Digital-Cockpit'),
        ),
        isFalse,
      );
      expect(
        GitHubUpdateService.isAllowedGitHubUri(
          Uri.parse('https://user:pass@github.com/file.apk'),
        ),
        isFalse,
      );
      expect(
        GitHubUpdateService.isAllowedGitHubUri(
          Uri.parse('https://evilgithub.com/file.apk'),
        ),
        isFalse,
      );
      expect(
        GitHubUpdateService.isAllowedGitHubUri(
          Uri.parse('https://github.com.evil.com/file.apk'),
        ),
        isFalse,
      );
      expect(
        GitHubUpdateService.isAllowedGitHubUri(
          Uri.parse('https://githubusercontent.com/file.apk'),
        ),
        isFalse,
      );
      expect(
        GitHubUpdateService.isAllowedGitHubUri(
          Uri.parse('https://github.com:8443/file.apk'),
        ),
        isFalse,
      );
    });

    test('Sanitiza secuencias de path traversal en nombres de APK', () {
      expect(
        GitHubUpdateService.sanitizeApkFileName('../../RS-Digital-Cockpit.apk'),
        equals('RS-Digital-Cockpit.apk'),
      );
      expect(
        GitHubUpdateService.sanitizeApkFileName(r'..\evil\payload.apk'),
        equals('payload.apk'),
      );
      expect(
        GitHubUpdateService.sanitizeApkFileName('...'),
        equals('rs-digital-cockpit-update.apk'),
      );
    });
  });

  group('3. Parseo de /releases/latest', () {
    final service = GitHubUpdateService();

    test('Ignora draft y prerelease y selecciona el primer asset .apk válido',
        () {
      final validPayload = <String, dynamic>{
        'tag_name': 'v2.3.0',
        'name': 'RS Digital Cockpit v2.3.0',
        'body': 'Notas de prueba',
        'draft': false,
        'prerelease': false,
        'html_url':
            'https://github.com/MidKnight458/RS-Digital-Cockpit/releases/tag/v2.3.0',
        'assets': <Map<String, dynamic>>[
          <String, dynamic>{
            'name': 'RS-Digital-Cockpit.aab',
            'state': 'uploaded',
            'size': 50000000,
            'browser_download_url':
                'https://github.com/MidKnight458/RS-Digital-Cockpit/releases/download/v2.3.0/RS-Digital-Cockpit.aab',
          },
          <String, dynamic>{
            'name': 'evil.apk',
            'state': 'uploaded',
            'size': 1024,
            'browser_download_url': 'https://untrusted.example.com/evil.apk',
          },
          <String, dynamic>{
            'name': 'RS-Digital-Cockpit.apk',
            'state': 'uploaded',
            'size': 1024000,
            'browser_download_url':
                'https://github.com/MidKnight458/RS-Digital-Cockpit/releases/download/v2.3.0/RS-Digital-Cockpit.apk',
          },
        ],
      };

      final release = service.parseLatestReleaseMap(validPayload);
      expect(release, isNotNull);
      expect(release!.version,
          equals(const AppVersion(major: 2, minor: 3, patch: 0)));
      expect(release.apkAsset.name, equals('RS-Digital-Cockpit.apk'));
      expect(release.apkAsset.sizeBytes, equals(1024000));

      expect(
        service.parseLatestReleaseMap(
            <String, dynamic>{...validPayload, 'draft': true}),
        isNull,
      );
      expect(
        service.parseLatestReleaseMap(
            <String, dynamic>{...validPayload, 'prerelease': true}),
        isNull,
      );
    });
  });

  group(
      '4. Servidor HTTP local (127.0.0.1): descarga, tamaño y permiso Android',
      () {
    late Directory tempRoot;
    late HttpServer server;
    late Uri baseUri;
    late Uint8List validApkBytes;
    bool serveBadSize = false;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('rs_update_test_');
      validApkBytes =
          Uint8List.fromList(List<int>.generate(16384, (i) => i % 251));
      serveBadSize = false;

      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      baseUri = Uri.parse('http://127.0.0.1:${server.port}');

      server.listen((HttpRequest request) async {
        final path = request.uri.path;
        if (path == '/repos/MidKnight458/RS-Digital-Cockpit/releases/latest') {
          final jsonBody = jsonEncode(<String, dynamic>{
            'tag_name': 'v2.4.0',
            'name': 'RS Digital Cockpit v2.4.0',
            'body': '- Mejora de actualización',
            'draft': false,
            'prerelease': false,
            'html_url': '$baseUri/release',
            'assets': <Map<String, dynamic>>[
              <String, dynamic>{
                'name': '../../RS-Digital-Cockpit.apk',
                'state': 'uploaded',
                'size': validApkBytes.length,
                'browser_download_url':
                    '$baseUri/download/RS-Digital-Cockpit.apk',
              },
            ],
          });
          request.response.statusCode = HttpStatus.ok;
          request.response.headers.contentType = ContentType.json;
          request.response.write(jsonBody);
          await request.response.close();
          return;
        }

        if (path == '/download/RS-Digital-Cockpit.apk') {
          request.response.statusCode = HttpStatus.found;
          request.response.headers.set(
            HttpHeaders.locationHeader,
            '/cdn/RS-Digital-Cockpit.apk',
          );
          await request.response.close();
          return;
        }

        if (path == '/cdn/RS-Digital-Cockpit.apk') {
          final payload = serveBadSize
              ? validApkBytes.sublist(0, validApkBytes.length - 512)
              : validApkBytes;
          request.response.statusCode = HttpStatus.ok;
          request.response.headers.contentLength = payload.length;
          request.response.add(payload);
          await request.response.close();
          return;
        }

        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test(
        'Descarga con redirección, limpia caché previa, reporta progreso y bloquea sin permiso',
        () async {
      final updatesDir =
          Directory('${tempRoot.path}${Platform.pathSeparator}app_updates');
      await updatesDir.create(recursive: true);
      final staleFile =
          File('${updatesDir.path}${Platform.pathSeparator}stale.apk');
      await staleFile.writeAsString('old');

      var installAllowed = false;
      String? openedPath;

      final service = GitHubUpdateService(
        latestReleaseEndpoint: Uri.parse(
          '$baseUri/repos/MidKnight458/RS-Digital-Cockpit/releases/latest',
        ),
        allowLoopbackHttpForTesting: true,
        tempDirectoryProvider: () async => tempRoot,
        installedVersionReader: () async => '2.3.0+178',
        canRequestInstallsChecker: () async => installAllowed,
        openApkFile: (filePath) async {
          openedPath = filePath;
          return OpenResult(type: ResultType.done);
        },
      );

      final check = await service.checkForUpdate();
      expect(check.hasUpdate, isTrue);
      expect(check.latestRelease!.version.displayTag, equals('v2.4.0'));

      final progressEvents = <(int, int)>[];
      final apkFile = await service.downloadApk(
        check.latestRelease!.apkAsset,
        onProgress: (received, total) => progressEvents.add((received, total)),
      );

      expect(await staleFile.exists(), isFalse);
      expect(await apkFile.exists(), isTrue);
      expect(apkFile.path.endsWith('RS-Digital-Cockpit.apk'), isTrue);
      expect(await apkFile.length(), equals(validApkBytes.length));
      expect(progressEvents, isNotEmpty);
      expect(progressEvents.last,
          equals((validApkBytes.length, validApkBytes.length)));

      // Sin permiso de orígenes desconocidos: bloquea sin borrar el APK descargado
      final blockedResult = await service.installDownloadedApk(apkFile.path);
      expect(blockedResult.status,
          equals(ApkInstallStatus.needsUnknownSourcesPermission));
      expect(openedPath, isNull);
      expect(await apkFile.exists(), isTrue);

      // Con permiso concedido: reutiliza el mismo archivo y lanza el instalador
      installAllowed = true;
      final launchedResult = await service.installDownloadedApk(apkFile.path);
      expect(launchedResult.status, equals(ApkInstallStatus.launched));
      expect(openedPath, equals(apkFile.path));
    });

    test(
        'Rechaza descarga si el tamaño real no coincide con asset.size y borra .part',
        () async {
      serveBadSize = true;

      final service = GitHubUpdateService(
        latestReleaseEndpoint: Uri.parse(
          '$baseUri/repos/MidKnight458/RS-Digital-Cockpit/releases/latest',
        ),
        allowLoopbackHttpForTesting: true,
        tempDirectoryProvider: () async => tempRoot,
        installedVersionReader: () async => '2.3.0',
      );

      final check = await service.checkForUpdate();
      await expectLater(
        service.downloadApk(check.latestRelease!.apkAsset),
        throwsA(isA<AppUpdateException>()),
      );

      final updatesDir =
          Directory('${tempRoot.path}${Platform.pathSeparator}app_updates');
      final remaining = updatesDir.existsSync()
          ? updatesDir.listSync()
          : <FileSystemEntity>[];
      expect(remaining, isEmpty);
    });
  });
}
