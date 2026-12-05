import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:ota_update/ota_update.dart';
import 'package:url_launcher/url_launcher.dart';

import 'update_service.dart';

/// Al abrir la app (y al volver a ella), si hay una versión nueva en GitHub,
/// pregunta si se quiere actualizar. Si el usuario acepta, baja el APK y abre
/// el instalador de Android.
///
/// Antes buscaba solo al arrancar de cero; como Android deja la app abierta
/// en segundo plano, a veces nunca buscaba (pedido del usuario: "no se
/// actualiza"). Ahora busca también al volver, como mucho cada 30 minutos.
class UpdatePrompt extends StatefulWidget {
  const UpdatePrompt({super.key, required this.child, this.service});

  final Widget child;
  final UpdateService? service;

  @override
  State<UpdatePrompt> createState() => _UpdatePromptState();
}

class _UpdatePromptState extends State<UpdatePrompt> {
  AppLifecycleListener? _lifecycle;
  DateTime? _lastCheck;
  bool _asking = false;

  bool get _onPhone =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    if (_onPhone) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _check());
      _lifecycle = AppLifecycleListener(onResume: _check);
    }
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final now = DateTime.now();
    if (_asking ||
        (_lastCheck != null &&
            now.difference(_lastCheck!) < const Duration(minutes: 30))) {
      return;
    }
    _lastCheck = now;
    final release = await (widget.service ?? UpdateService()).checkForUpdate();
    if (release == null || !mounted) return;
    _asking = true;
    await offerUpdate(context, release);
    _asking = false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Botón "Buscar actualización" de Configuración: busca y siempre dice algo.
Future<void> checkForUpdateNow(
  BuildContext context, {
  UpdateService? service,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(
    const SnackBar(content: Text('Buscando una versión nueva…')),
  );
  final result = await (service ?? UpdateService()).check();
  if (!context.mounted) return;
  messenger.hideCurrentSnackBar();
  if (result.release != null) {
    await offerUpdate(context, result.release!);
  } else if (result.error == null) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Ya tenés la última: versión ${versionFor(result.installed)} ✓',
        ),
      ),
    );
  } else {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.wifi_off),
        title: const Text('No se pudo buscar'),
        content: Text(
          '${result.error}\n\n'
          'Probá de nuevo en un rato, o bajala con el navegador: '
          'se instala encima y no se pierde nada.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
          FilledButton(
            key: const Key('update-browser'),
            onPressed: () {
              Navigator.pop(context);
              _openInBrowser();
            },
            child: const Text('Abrir navegador'),
          ),
        ],
      ),
    );
  }
}

void _openInBrowser() => launchUrl(
  Uri.parse(UpdateService.browserUrl),
  mode: LaunchMode.externalApplication,
);

/// Cartel «Hay una versión nueva» con Ahora no / Actualizar.
Future<void> offerUpdate(BuildContext context, AppRelease release) async {
  final accepted = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.system_update),
      title: Text('Hay una versión nueva: ${release.shown}'),
      content: const Text(
        'Se bajó una versión nueva de Alerta Ya. '
        'Tus recordatorios no se pierden al actualizar.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Ahora no'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Actualizar'),
        ),
      ],
    ),
  );
  if (accepted == true && context.mounted) _install(context, release);
}

void _install(BuildContext context, AppRelease release) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(
    const SnackBar(content: Text('Bajando la versión nueva…')),
  );
  void failed(String text) => messenger.showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 8),
      content: Text(text),
      action: SnackBarAction(label: 'Navegador', onPressed: _openInBrowser),
    ),
  );
  OtaUpdate()
      .execute(release.apkUrl, destinationFilename: UpdateService.apkName)
      .listen(
        (event) {
          if (event.status == OtaStatus.INSTALLING) {
            messenger.showSnackBar(
              const SnackBar(
                content: Text('Tocá "Actualizar" en la ventana de Android.'),
              ),
            );
          } else if (event.status != OtaStatus.DOWNLOADING &&
              event.status != OtaStatus.INSTALLATION_DONE) {
            failed(
              event.status == OtaStatus.PERMISSION_NOT_GRANTED_ERROR
                  ? 'Permití que Alerta Ya instale apps y probá de nuevo.'
                  : 'No se pudo bajar la actualización.',
            );
          }
        },
        onError: (_) => failed('No se pudo bajar la actualización.'),
      );
}
