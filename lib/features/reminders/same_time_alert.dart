import 'package:flutter/material.dart';

import '../../core/app_scope.dart';
import '../../core/formatting.dart';
import '../../data/reminder.dart';
import '../../data/same_time.dart';

/// Cartel amarillo "Ya tenés uno a la misma hora" (maqueta
/// `docs/maqueta-misma-hora.html`): muestra el que ya estaba y dos botones,
/// "Que suene 1 minuto después" y "Dejar los dos a las HH:MM".
class SameTimeAlert extends StatelessWidget {
  const SameTimeAlert({
    super.key,
    required this.other,
    required this.at,
    required this.shiftedTo,
    required this.onShift,
    required this.onKeep,
  });

  /// El que ya estaba a esa hora.
  final Reminder other;

  /// La hora en que coinciden.
  final DateTime at;

  /// Hora a la que quedaría el nuevo si se corre.
  final DateTime shiftedTo;
  final VoidCallback onShift;
  final VoidCallback onKeep;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final bg = dark ? const Color(0xFF3A3112) : const Color(0xFFFFF4C2);
    final border = dark ? const Color(0xFFE0B437) : const Color(0xFFD4A017);
    final head = dark ? const Color(0xFFFFE08A) : const Color(0xFF6B4E00);
    final minutes = shiftedTo.difference(at).inMinutes;
    return Container(
      key: const Key('same-time'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: border, width: 2),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.schedule, color: head),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Ya tenés uno a la misma hora',
                  style: TextStyle(
                    color: head,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: dark ? 0.25 : 0.06),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Text(
                  Fmt.time(at),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    other.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '¿Querés que este suene '
            '${minutes == 1 ? 'un minuto' : '$minutes minutos'} después, '
            'o dejamos los dos a las ${Fmt.time(at)}?',
            style: TextStyle(fontSize: 13.5, color: scheme.onSurface),
          ),
          const SizedBox(height: 10),
          _Option(
            key: const Key('same-time-shift'),
            main: true,
            icon: Icons.more_time,
            title: minutes == 1
                ? 'Que suene 1 minuto después'
                : 'Que suene $minutes minutos después',
            detail:
                'Queda a las ${Fmt.time(shiftedTo)}: vas a escuchar los dos',
            onTap: onShift,
          ),
          const SizedBox(height: 8),
          _Option(
            key: const Key('same-time-keep'),
            icon: Icons.done_all,
            title: 'Dejar los dos a las ${Fmt.time(at)}',
            detail: 'Suenan juntos (se escucha una sola vez)',
            onTap: onKeep,
          ),
        ],
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    super.key,
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
    this.main = false,
  });

  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;
  final bool main;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: main ? scheme.primaryContainer : scheme.surface,
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color: main ? scheme.primary : scheme.outlineVariant,
          width: main ? 2 : 1,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Icon(icon, color: scheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      detail,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Al guardar desde el formulario (Cargar a mano, Modificar): si cae a la
/// misma hora que otro, pregunta antes de guardar. Devuelve el recordatorio
/// a guardar (corrido o no) o null si se cerró el cartel sin elegir.
Future<Reminder?> checkSameTime(BuildContext context, Reminder r) async {
  final scope = AppScope.maybeOf(context);
  if (scope == null) return r;
  final all = await scope.reminders.watchAll().first;
  final other = sameTimeAs(r, all);
  if (other == null || !context.mounted) return r;
  final at = r.nextOccurrence()!;
  final moved = shiftedFree(r, all);
  final settings = scope.settings;
  return showDialog<Reminder>(
    context: context,
    builder: (context) => Dialog(
      insetPadding: const EdgeInsets.all(18),
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: SingleChildScrollView(
        child: SameTimeAlert(
          other: other,
          at: at,
          shiftedTo: moved.nextOccurrence() ?? moved.dueAt,
          onShift: () {
            settings.markShifted(moved);
            Navigator.pop(context, moved);
          },
          onKeep: () => Navigator.pop(context, r),
        ),
      ),
    ),
  );
}

/// Marquita amarilla "corrido 1 min" (Almanaque): este se corrió para no
/// sonar junto con otro.
class ShiftedChip extends StatelessWidget {
  const ShiftedChip({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      key: const Key('shifted-chip'),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF3A3112) : const Color(0xFFFFF4C2),
        border: Border.all(
          color: dark ? const Color(0xFFE0B437) : const Color(0xFFD4A017),
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        'corrido 1 min',
        style: TextStyle(
          fontSize: 11,
          color: dark ? const Color(0xFFFFE08A) : const Color(0xFF6B4E00),
        ),
      ),
    );
  }
}
