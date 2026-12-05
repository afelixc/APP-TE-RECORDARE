import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

/// Una versión publicada en GitHub Releases.
class AppRelease {
  const AppRelease({
    required this.buildNumber,
    required this.name,
    required this.apkUrl,
  });

  final int buildNumber;
  final String name;
  final String apkUrl;

  /// Cómo la ve el usuario: la ejecución 107 es la "5.2" ((N − 55) / 10).
  String get shown => versionFor(buildNumber);
}

/// Número que ve el usuario para una compilación (pedido del usuario:
/// sube de a una décima, la 72 fue la 1.7).
String versionFor(int build) {
  final v = build - 55;
  return v <= 0 ? '$build' : '${v ~/ 10}.${v % 10}';
}

/// Resultado de buscar: hay una nueva, ya está al día o no se pudo ver.
class UpdateCheck {
  const UpdateCheck._(this.release, this.error, this.installed);
  const UpdateCheck.newer(AppRelease r, int installed) : this._(r, null, installed);
  const UpdateCheck.upToDate(int installed) : this._(null, null, installed);
  const UpdateCheck.failed(String why, int installed) : this._(null, why, installed);

  final AppRelease? release;

  /// Por qué no se pudo ver (sin internet, GitHub no contestó…).
  final String? error;
  final int installed;
}

/// Busca versiones nuevas de la app en GitHub Releases.
///
/// Cada cambio que se sube a `main` publica un release `v1.0.N`, donde N es el
/// número de compilación. Si N es mayor que el de la app instalada, hay versión nueva.
class UpdateService {
  static const repo = 'afelixc/APP-TE-RECORDARE';
  static const apkName = 'Recordame.apk';

  static const browserUrl =
      'https://github.com/$repo/releases/latest/download/$apkName';

  /// Devuelve la versión nueva, o null si no hay (o si no hay internet).
  Future<AppRelease?> checkForUpdate() async => (await check()).release;

  /// Busca y dice qué pasó (para el botón "Buscar actualización").
  Future<UpdateCheck> check() async {
    var installed = 0;
    try {
      final info = await PackageInfo.fromPlatform();
      installed = int.tryParse(info.buildNumber) ?? 0;

      final response = await http
          .get(
            Uri.parse('https://api.github.com/repos/$repo/releases/latest'),
            headers: {'Accept': 'application/vnd.github+json'},
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        return UpdateCheck.failed(
          'GitHub no contestó (código ${response.statusCode}).',
          installed,
        );
      }

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final tag = json['tag_name'] as String? ?? '';
      final latest = int.tryParse(tag.split('.').last) ?? 0;
      if (latest <= installed) return UpdateCheck.upToDate(installed);

      final assets = (json['assets'] as List).cast<Map<String, dynamic>>();
      final apk = assets.where((a) => a['name'] == apkName).firstOrNull;
      if (apk == null) {
        return UpdateCheck.failed('La versión nueva todavía no tiene el archivo.', installed);
      }

      return UpdateCheck.newer(
        AppRelease(
          buildNumber: latest,
          name: tag,
          apkUrl: apk['browser_download_url'] as String,
        ),
        installed,
      );
    } catch (_) {
      return UpdateCheck.failed('No hay internet o tardó demasiado.', installed);
    }
  }
}
