import 'package:flutter_test/flutter_test.dart';

import 'package:recordame/data/recurrence.dart';
import 'package:recordame/data/reminder.dart';
import 'package:recordame/data/same_time.dart';

void main() {
  final now = DateTime(2026, 11, 30, 9);
  final turno = Reminder(
    id: 1,
    title: 'Turno con el masajista',
    dueAt: DateTime(2026, 11, 30, 16),
  );

  test('avisa solo por la hora, no por el nombre', () {
    final nuevo = Reminder(
      title: 'Llamar al banco',
      dueAt: DateTime(2026, 11, 30, 16),
    );
    expect(sameTimeAs(nuevo, [turno], now: now)?.id, 1);
    final otraHora = nuevo.copyWith(dueAt: DateTime(2026, 11, 30, 16, 30));
    expect(sameTimeAs(otraHora, [turno], now: now), isNull);
  });

  test('no se compara consigo mismo ni con los hechos', () {
    expect(sameTimeAs(turno, [turno], now: now), isNull);
    final nuevo = Reminder(title: 'x', dueAt: DateTime(2026, 11, 30, 16));
    expect(sameTimeAs(nuevo, [turno.copyWith(done: true)], now: now), isNull);
  });

  test('ve a los que se repiten', () {
    final diario = Reminder(
      id: 2,
      title: 'Pastilla',
      dueAt: DateTime(2026, 11, 1, 16),
      recurrence: const Recurrence.daily(),
    );
    final nuevo = Reminder(title: 'x', dueAt: DateTime(2026, 11, 30, 16));
    expect(sameTimeAs(nuevo, [diario], now: now)?.id, 2);
  });

  test('se corre al primer minuto libre', () {
    final nuevo = Reminder(title: 'x', dueAt: DateTime(2026, 11, 30, 16));
    expect(
      shiftedFree(nuevo, [turno], now: now).dueAt,
      DateTime(2026, 11, 30, 16, 1),
    );
    final otro = Reminder(
      id: 3,
      title: 'y',
      dueAt: DateTime(2026, 11, 30, 16, 1),
    );
    expect(
      shiftedFree(nuevo, [turno, otro], now: now).dueAt,
      DateTime(2026, 11, 30, 16, 2),
    );
  });
}
