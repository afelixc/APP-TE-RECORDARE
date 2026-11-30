import 'reminder.dart';

/// Dos recordatorios a la misma hora (pedido del usuario, versión 4.7): al
/// crear uno se avisa "Ya tenés uno a la misma hora" y se ofrece correrlo
/// un minuto. Solo mira la hora, no el nombre.

bool _sameMinute(DateTime a, DateTime b) =>
    a.year == b.year &&
    a.month == b.month &&
    a.day == b.day &&
    a.hour == b.hour &&
    a.minute == b.minute;

/// ¿[o] suena justo en [t] (al minuto)?
bool _ringsAt(Reminder o, DateTime t) {
  if (o.done) return false;
  if (o.snoozedUntil != null && _sameMinute(o.snoozedUntil!, t)) return true;
  final at = o.recurrence.nextAfter(
    o.dueAt,
    t.subtract(const Duration(seconds: 1)),
  );
  return at != null && _sameMinute(at, t);
}

/// Otro recordatorio pendiente que suena a la misma hora que la próxima vez
/// de [r], o null.
Reminder? sameTimeAs(Reminder r, Iterable<Reminder> all, {DateTime? now}) {
  final t = r.nextOccurrence(now ?? DateTime.now());
  if (t == null) return null;
  for (final o in all) {
    if (r.id != null && o.id == r.id) continue;
    if (_ringsAt(o, t)) return o;
  }
  return null;
}

/// [r] corrido al primer minuto libre después de su hora (normalmente uno).
Reminder shiftedFree(Reminder r, Iterable<Reminder> all, {DateTime? now}) {
  var moved = r;
  for (var i = 0; i < 30; i++) {
    moved = moved.copyWith(dueAt: moved.dueAt.add(const Duration(minutes: 1)));
    if (sameTimeAs(moved, all, now: now) == null) break;
  }
  return moved;
}
