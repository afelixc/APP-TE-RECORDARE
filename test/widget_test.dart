import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'package:recordame/app.dart';
import 'package:recordame/core/settings.dart';
import 'package:recordame/features/ai/ai_provider.dart';
import 'package:recordame/data/memory_reminder_repository.dart';
import 'package:recordame/data/recurrence.dart';
import 'package:recordame/data/usage.dart';
import 'package:recordame/data/reminder.dart';
import 'package:recordame/core/palette.dart';
import 'package:recordame/features/reminders/reminders_screen.dart';

void main() {
  setUpAll(() => initializeDateFormatting('es_AR'));

  Future<MemoryReminderRepository> pumpApp(
    WidgetTester tester, [
    List<Reminder> initial = const [],
  ]) async {
    final repo = MemoryReminderRepository(initial);
    final settings = AppSettings(MemorySettingsStore(), MemoryKeyStore());
    await tester.pumpWidget(RecordameApp(reminders: repo, settings: settings));
    await tester.pumpAndSettle();
    return repo;
  }

  testWidgets('Muestra las cinco pestañas, en orden', (tester) async {
    await pumpApp(tester);
    expect(find.text('ALERTA YA'), findsOneWidget);
    final labels = ['Mensaje', 'Almanaque', 'Listado', 'Notas', 'Tareas'];
    final xs = [
      for (final l in labels) tester.getCenter(find.byKey(Key('tab-$l'))).dx,
    ];
    for (var i = 1; i < xs.length; i++) {
      expect(xs[i], greaterThan(xs[i - 1]));
    }
  });

  testWidgets('Modo de uso: se puede pasar a Con IA', (tester) async {
    final settings = AppSettings(MemorySettingsStore(), MemoryKeyStore());
    await tester.pumpWidget(
      RecordameApp(reminders: MemoryReminderRepository(), settings: settings),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('top-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Configuración'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modo de uso'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mode-ai')), findsOneWidget);
    await tester.tap(find.byKey(const Key('mode-ai')));
    await tester.pumpAndSettle();
    expect(settings.mode, UsageMode.ai);
    await tester.tap(find.byKey(const Key('mode-free')));
    await tester.pumpAndSettle();
    expect(settings.mode, UsageMode.free);
  });

  testWidgets('el menú ⋮ abre Configuración (con Chat completo) y Ejemplos', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('top-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Configuración'));
    await tester.pumpAndSettle();
    expect(find.text('Modo de uso'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Chat completo'), 200);
    await tester.tap(find.text('Chat completo'));
    await tester.pumpAndSettle();
    expect(find.text('Todavía no hablamos.'), findsOneWidget);
    await tester.tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('top-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ejemplos'));
    await tester.pumpAndSettle();
    expect(find.text('Una sola vez'), findsOneWidget);
  });

  testWidgets('Carga un recordatorio desde el chat y aparece en el listado', (
    tester,
  ) async {
    final repo = await pumpApp(tester);

    await tester.enterText(
      find.byKey(const Key('reminder-title')),
      'Lavar el auto',
    );
    await tester.ensureVisible(find.text('Guardar recordatorio'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar recordatorio'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Guardado ✓ "Lavar el auto"'), findsOneWidget);
    expect((await repo.watchAll().first).single.title, 'Lavar el auto');

    await tester.tap(find.text('Listado'));
    await tester.pumpAndSettle();
    // Cerca de la medianoche la hora que viene por defecto cae mañana y no
    // está en "Hoy": se mira en Pendientes › Todos.
    if (find.text('Lavar el auto').evaluate().isEmpty) {
      await tester.tap(find.textContaining('Todos ('));
      await tester.pumpAndSettle();
    }
    expect(find.text('Lavar el auto'), findsOneWidget);
  });

  testWidgets('No deja guardar sin título', (tester) async {
    final repo = await pumpApp(tester);
    await tester.ensureVisible(find.text('Guardar recordatorio'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar recordatorio'));
    await tester.pumpAndSettle();
    expect(find.text('Escribí qué recordar'), findsOneWidget);
    expect(await repo.watchAll().first, isEmpty);
  });

  testWidgets('Marca como hecho y borra desde el listado', (tester) async {
    final due = DateTime.now().add(const Duration(days: 1));
    final repo = await pumpApp(tester, [
      Reminder(title: 'Pagar la luz', dueAt: due),
      Reminder(
        title: 'Sacar la basura',
        dueAt: due.add(const Duration(hours: 1)),
      ),
    ]);
    await tester.tap(find.text('Listado'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Todos ('));
    await tester.pumpAndSettle();

    // Marcar "Pagar la luz" como hecho: sale de Pendientes y aparece en Hechos.
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    expect(find.text('Pagar la luz'), findsNothing);
    await tester.tap(find.text('Hechos'));
    await tester.pumpAndSettle();
    expect(find.text('Pagar la luz'), findsOneWidget);

    // Borrar "Sacar la basura".
    await tester.tap(find.text('Pendientes'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Borrar'));
    await tester.pumpAndSettle();
    expect(find.text('Sacar la basura'), findsNothing);
    expect((await repo.watchAll().first).length, 1);
  });

  testWidgets('Edita un recordatorio', (tester) async {
    final repo = await pumpApp(tester, [
      Reminder(
        title: 'Turno',
        dueAt: DateTime.now().add(const Duration(days: 2)),
      ),
    ]);
    await tester.tap(find.text('Listado'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Todos ('));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Editar'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('reminder-title')),
      'Turno con el dentista',
    );
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Turno con el dentista'), findsOneWidget);
    expect((await repo.watchAll().first).single.title, 'Turno con el dentista');
  });

  testWidgets('Carga un recordatorio que se repite varios días por semana', (
    tester,
  ) async {
    final repo = await pumpApp(tester);
    await tester.enterText(find.byKey(const Key('reminder-title')), 'Gimnasio');

    await tester.tap(find.byKey(const Key('reminder-repeat')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Todas las semanas').last);
    await tester.pumpAndSettle();

    // Viene marcado el día elegido; sumar lunes y jueves (si no estaban).
    for (final day in ['Lu', 'Ju']) {
      final chip = tester.widget<FilterChip>(
        find.widgetWithText(FilterChip, day),
      );
      if (!chip.selected) {
        await tester.tap(find.widgetWithText(FilterChip, day));
        await tester.pumpAndSettle();
      }
    }
    await tester.ensureVisible(find.text('Guardar recordatorio'));
    await tester.ensureVisible(find.text('Guardar recordatorio'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar recordatorio'));
    await tester.pumpAndSettle();

    final saved = (await repo.watchAll().first).single;
    expect(saved.recurrence.kind, RepeatKind.weekly);
    expect(
      saved.recurrence.weekdays,
      containsAll([DateTime.monday, DateTime.thursday]),
    );
    expect(
      find.textContaining('Guardado ✓ "Gimnasio", Todos los'),
      findsOneWidget,
    );
  });

  testWidgets('El almanaque muestra los recordatorios del día elegido', (
    tester,
  ) async {
    final now = DateTime.now();
    await pumpApp(tester, [
      Reminder(
        title: 'Turno médico',
        dueAt: DateTime(now.year, now.month, now.day, 23, 30),
      ),
    ]);
    await tester.tap(find.text('Calend.'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Turno médico'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Turno médico'), findsOneWidget);
    expect(find.text('23:30'), findsOneWidget);
  });

  testWidgets('Modo IA: escribe, la IA arma el recordatorio y queda activo', (
    tester,
  ) async {
    final repo = MemoryReminderRepository();
    final store = MemorySettingsStore();
    final settings = AppSettings(
      store,
      MemoryKeyStore({'claude': 'sk-ant-prueba'}),
    );
    await settings.load(['claude']);
    await settings.setMode(UsageMode.ai);
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final date =
        '${tomorrow.year}-${tomorrow.month.toString().padLeft(2, '0')}-${tomorrow.day.toString().padLeft(2, '0')}';
    final fake = _FakeProvider(
      '{"ok":true,"title":"Lavar el auto","date":"$date","time":"09:00",'
      '"repeat":"none","weekdays":[],"dates":[],"message":"Listo"}',
    );
    final usage = MemoryUsageRepository();
    await tester.pumpWidget(
      RecordameApp(
        reminders: repo,
        settings: settings,
        usage: usage,
        aiProviderOverride: fake,
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('chat-input')),
      'Recordame mañana a las 9 lavar el auto',
    );
    await tester.tap(find.byTooltip('Enviar'));
    await tester.pumpAndSettle();

    expect(fake.lastUser, 'Recordame mañana a las 9 lavar el auto');
    final used = (await usage.watchSince(DateTime(2000)).first).single;
    expect(used.inputTokens, 1000);
    expect(used.outputTokens, 200);
    // Queda guardado y activo sin confirmar, con Modificar y Cancelar.
    expect(find.text('Activo'), findsOneWidget);
    expect(find.text('Modificar'), findsOneWidget);
    final saved = (await repo.watchAll().first).single;
    expect(saved.title, 'Lavar el auto');
    expect(
      saved.dueAt,
      DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 9),
    );

    // Prioridad y "sonar en silencio", debajo de los botones.
    expect(saved.priority, ReminderPriority.normal);
    await tester.ensureVisible(find.byKey(const Key('priority-alta')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('priority-alta')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('priority-loud')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('priority-loud')));
    await tester.pumpAndSettle();
    final changed = (await repo.watchAll().first).single;
    expect(changed.priority, ReminderPriority.alta);
    expect(changed.loud, isTrue);

    // Cancelar lo borra; "Volver a activarlo" lo recupera.
    await tester.ensureVisible(find.text('Cancelar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(await repo.watchAll().first, isEmpty);
    expect(find.text('Cancelado'), findsOneWidget);
    await tester.ensureVisible(find.text('Volver a activarlo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Volver a activarlo'));
    await tester.pumpAndSettle();
    expect((await repo.watchAll().first).single.title, 'Lavar el auto');

    // Salir de la app y volver: Mensaje queda listo para uno nuevo.
    for (final st in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(st);
    }
    await tester.pumpAndSettle();
    expect(find.text('Volver a activarlo'), findsNothing);
    expect(find.byKey(const Key('big-mic')), findsOneWidget);
    // El último sigue en el botón de arriba.
    await tester.tap(find.byKey(const Key('show-last')));
    await tester.pumpAndSettle();
    expect(find.text('Lavar el auto'), findsWidgets);

    // En Configuración → "Chat completo" está toda la conversación.
    await tester.tap(find.byKey(const Key('top-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Configuración'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Chat completo'), 200);
    await tester.tap(find.text('Chat completo'));
    await tester.pumpAndSettle();
    expect(
      find.text('Recordame mañana a las 9 lavar el auto', skipOffstage: false),
      findsOneWidget,
    );

    // El chat queda guardado: al volver a abrir la app sigue estando.
    final reopened = AppSettings(store, MemoryKeyStore());
    await reopened.load(['claude']);
    expect(
      reopened.chatHistory.map((e) => e.text),
      contains('Recordame mañana a las 9 lavar el auto'),
    );
    expect(reopened.chatHistory.first.mine, isTrue);
  });

  testWidgets('dos recordatorios en un mensaje: guarda el completo y '
      'pregunta por el otro', (tester) async {
    final repo = MemoryReminderRepository();
    final settings = AppSettings(
      MemorySettingsStore(),
      MemoryKeyStore({'claude': 'sk-ant-prueba'}),
    );
    await settings.load(['claude']);
    await settings.setMode(UsageMode.ai);
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final date =
        '${tomorrow.year}-${tomorrow.month.toString().padLeft(2, '0')}-${tomorrow.day.toString().padLeft(2, '0')}';
    String item(String title, {bool ok = true, String time = '09:00'}) =>
        '{"ok":$ok,"title":"$title","date":"${ok ? date : ''}",'
        '"time":"$time","repeat":"none","weekdays":[],"dates":[],'
        '"in_minutes":0,"message":"${ok ? 'Listo' : '¿Cuándo lo de la pelota?'}"}';
    final fake = _FakeProvider(
      '{"reminders":[${item('Lente')},${item('Pelota', ok: false)}],'
      '"message":"Listo"}',
      [
        // Al responder, la IA vuelve a mandar los dos: Lente no se repite.
        '{"reminders":[${item('Lente')},${item('Pelota', time: '18:00')}],'
            '"message":"Listo"}',
      ],
    );
    await tester.pumpWidget(
      RecordameApp(
        reminders: repo,
        settings: settings,
        aiProviderOverride: fake,
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('chat-input')),
      'Mañana a las 9 lente, y pelota',
    );
    await tester.tap(find.byTooltip('Enviar'));
    await tester.pumpAndSettle();
    expect((await repo.watchAll().first).single.title, 'Lente');
    expect(find.text('Activo'), findsOneWidget);
    expect(find.text('¿Cuándo lo de la pelota?'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('chat-input')), 'a las 18');
    await tester.tap(find.byTooltip('Enviar'));
    await tester.pumpAndSettle();
    expect(fake.lastUser, contains('no los vuelvas a crear: lente'));
    final all = await repo.watchAll().first;
    expect(all.map((r) => r.title), unorderedEquals(['Lente', 'Pelota']));
    expect(all.firstWhere((r) => r.title == 'Pelota').dueAt.hour, 18);
  });

  testWidgets('Chat: "Empezar de nuevo" olvida la pregunta pendiente', (
    tester,
  ) async {
    final repo = MemoryReminderRepository();
    final settings = AppSettings(
      MemorySettingsStore(),
      MemoryKeyStore({'claude': 'sk-ant-prueba'}),
    );
    await settings.load(['claude']);
    await settings.setMode(UsageMode.ai);
    const ask =
        '{"reminders":[{"ok":false,"title":"","date":"","time":"",'
        '"repeat":"none","weekdays":[],"dates":[],"in_minutes":0,'
        '"message":"¿Cuándo?"}],"message":"¿Cuándo?"}';
    final fake = _FakeProvider(ask, [ask, ask]);
    await tester.pumpWidget(
      RecordameApp(
        reminders: repo,
        settings: settings,
        aiProviderOverride: fake,
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('chat-input')), 'descargar');
    await tester.tap(find.byTooltip('Enviar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('chat-input')), 'eh');
    await tester.tap(find.byTooltip('Enviar'));
    await tester.pumpAndSettle();
    // No se anida "Pedido anterior" dentro de otro.
    await tester.enterText(find.byKey(const Key('chat-input')), 'mmm');
    await tester.tap(find.byTooltip('Enviar'));
    await tester.pumpAndSettle();
    expect('Pedido anterior'.allMatches(fake.lastUser!).length, 1);
    expect(fake.lastUser, contains('Después dijo: eh'));

    await tester.tap(find.byKey(const Key('start-over')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('chat-input')), 'nuevo');
    await tester.tap(find.byTooltip('Enviar'));
    await tester.pumpAndSettle();
    expect(fake.lastUser, 'nuevo');
  });

  testWidgets('Ejemplos: se leen, pero tocarlos no crea nada', (tester) async {
    final repo = MemoryReminderRepository();
    final settings = AppSettings(
      MemorySettingsStore(),
      MemoryKeyStore({'claude': 'sk-ant-prueba'}),
    );
    await settings.load(['claude']);
    await settings.setMode(UsageMode.ai);
    final fake = _FakeProvider('{}');
    await tester.pumpWidget(
      RecordameApp(
        reminders: repo,
        settings: settings,
        aiProviderOverride: fake,
      ),
    );
    await tester.pumpAndSettle();
    // Mensaje: los dos botones de arriba, la campana y el micrófono grande.
    expect(find.text('Último recordatorio'), findsOneWidget);
    expect(find.text('Cargar a mano'), findsOneWidget);
    expect(find.byKey(const Key('big-mic')), findsOneWidget);
    expect(find.byKey(const Key('top-mic')), findsNothing);
    await tester.tap(find.byKey(const Key('top-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ejemplos'));
    await tester.pumpAndSettle();
    expect(find.text('Ejemplos y formas de pedirlo'), findsOneWidget);
    expect(find.text('Una sola vez'), findsOneWidget);
    await tester.tap(find.textContaining('Mañana a las 20 llamar a Juan'));
    await tester.pumpAndSettle();
    expect(fake.lastUser, isNull);
    expect(await repo.watchAll().first, isEmpty);
  });

  testWidgets('Pendientes: filtra los de hoy y los pasados', (tester) async {
    final now = DateTime.now();
    await pumpApp(tester, [
      Reminder(
        title: 'Ayer vencido',
        dueAt: now.subtract(const Duration(days: 1)),
      ),
      Reminder(title: 'Para mañana', dueAt: now.add(const Duration(days: 1))),
      Reminder(
        title: 'Hoy a la noche',
        dueAt: DateTime(now.year, now.month, now.day, 23, 59),
      ),
    ]);
    await tester.tap(find.text('Listado'));
    await tester.pumpAndSettle();
    // Arranca en "Hoy".
    expect(find.text('Hoy (1)'), findsOneWidget);
    expect(find.text('Hoy a la noche'), findsOneWidget);
    expect(find.text('Para mañana'), findsNothing);
    expect(find.text('Todos (3)'), findsOneWidget);

    await tester.tap(find.text('Pasados (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Ayer vencido'), findsOneWidget);
    expect(find.text('Para mañana'), findsNothing);
    expect(find.text('Reprogramar'), findsOneWidget);

    await tester.tap(find.text('Todos (3)'));
    await tester.pumpAndSettle();
    expect(find.text('Hoy a la noche'), findsOneWidget);
    expect(find.text('Para mañana'), findsOneWidget);
  });

  test('buscar: sin tildes, mayúsculas ni orden', () {
    const t = 'Mandar un mensaje a Fabricio Gandini, tema puerta';
    expect(matchesSearch(t, ''), isTrue);
    expect(matchesSearch(t, 'gandini'), isTrue);
    expect(matchesSearch(t, 'PUERTA fabricio'), isTrue);
    expect(matchesSearch('Llamar a Martín', 'martin'), isTrue);
    expect(matchesSearch(t, 'ventana'), isFalse);
  });

  testWidgets('Listado: buscador y colores de Todos', (tester) async {
    final now = DateTime.now();
    await pumpApp(tester, [
      Reminder(
        title: 'Mensaje a Fabricio Gandini, tema puerta',
        dueAt: now.add(const Duration(days: 2)),
      ),
      Reminder(title: 'Pagar la luz', dueAt: now.add(const Duration(days: 3))),
    ]);
    await tester.tap(find.text('Listado'));
    await tester.pumpAndSettle();

    // En Pendientes → Hoy no está: ofrece buscar en Todos.
    await tester.enterText(find.byKey(const Key('search')), 'gandini');
    await tester.pumpAndSettle();
    expect(find.textContaining('Acá no hay nada'), findsOneWidget);
    expect(find.text('Todos (1)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('search-all')));
    await tester.pumpAndSettle();
    expect(
      find.text('Mensaje a Fabricio Gandini, tema puerta'),
      findsOneWidget,
    );
    expect(find.text('Pagar la luz'), findsNothing);

    // Borrar la búsqueda vuelve a mostrar todo.
    await tester.tap(find.byTooltip('Borrar búsqueda'));
    await tester.pumpAndSettle();
    expect(find.text('Pagar la luz'), findsOneWidget);

    // Colores: el botón lleva a Configuración → Colores; verde para los
    // pendientes de día.
    await tester.tap(find.byKey(const Key('list-colors')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('ESTÁS PINTANDO LOS COLORES DE DÍA'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('ESTÁS PINTANDO LOS COLORES DE DÍA'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('pend-verde')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pend-verde')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    final card = tester.widget<Card>(
      find
          .ancestor(of: find.text('Pagar la luz'), matching: find.byType(Card))
          .first,
    );
    expect(card.color, softColor('verde').dayFill);
  });

  testWidgets('Colores: día y noche por separado, fondo y almanaque', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = AppSettings(MemorySettingsStore(), MemoryKeyStore());
    await tester.pumpWidget(
      RecordameApp(reminders: MemoryReminderRepository(), settings: settings),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('top-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Configuración'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Colores'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Siempre noche'));
    // Siempre noche: la app pasa a oscuro y se pinta la solapa de noche.
    await tester.tap(find.text('Siempre noche'));
    await tester.pumpAndSettle();
    expect(settings.dayNight, DayNight.night);
    expect(find.text('ESTÁS PINTANDO LOS COLORES DE NOCHE'), findsOneWidget);
    await tester.tap(find.byKey(const Key('bg-lavanda')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('main-bordo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('main-bordo')));
    await tester.pumpAndSettle();
    expect(settings.nightColors.background, 'lavanda');
    expect(settings.nightColors.main, 'bordo');
    // Los de día no se tocaron.
    expect(settings.dayColors, const ColorSet());

    // Ícono: se guarda la elección (en la prueba no hay Android).
    await tester.ensureVisible(find.byKey(const Key('icon-rojo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('icon-rojo')));
    await tester.pumpAndSettle();
    expect(settings.appIconId, 'rojo');
  });

  test('Colores: se guardan y se leen; migra los del listado viejo', () async {
    final store = MemorySettingsStore();
    await store.write('color_pending', 'verde');
    await store.write('color_done', 'rosa');
    final a = AppSettings(store, MemoryKeyStore());
    await a.load(const []);
    expect(a.dayColors.pending, 'verde');
    expect(a.nightColors.done, 'rosa');

    await a.setColors(
      a.dayColors.copyWith(background: 'cremita', today: 'rojo'),
      night: false,
    );
    await a.setDayNight(DayNight.day);
    final b = AppSettings(store, MemoryKeyStore());
    await b.load(const []);
    expect(b.dayColors.background, 'cremita');
    // El formato viejo (fondo sí/no) se entiende como cremita.
    expect(ColorSet.decode('{"fondo":true}').background, 'cremita');
    expect(b.dayColors.today, 'rojo');
    expect(b.dayColors.pending, 'verde');
    expect(b.dayNight, DayNight.day);
    expect(b.exportPrefs(const []).keys, contains('colores_noche'));
  });

  testWidgets('deslizar cambia de solapa y da la vuelta; el mes queda', (
    tester,
  ) async {
    await pumpApp(tester);
    final now = DateTime.now();
    String title(DateTime m) {
      final t = DateFormat('MMMM yyyy', 'es_AR').format(m);
      return t[0].toUpperCase() + t.substring(1);
    }

    final area = find.byKey(const Key('tab-swipe'));
    // Chat → Almanaque.
    await tester.flingFrom(
      tester.getTopLeft(area) + const Offset(400, 30),
      const Offset(-300, 0),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining(title(now)), findsOneWidget);
    // En el almanaque, deslizar no cambia el mes: pasa a Listado.
    await tester.flingFrom(
      tester.getTopLeft(area) + const Offset(400, 30),
      const Offset(-300, 0),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining(title(now)), findsNothing);
    // Listado → Notas → Tareas → vuelve a Mensaje.
    Future<void> fling(double dx, [double y = 30]) async {
      await tester.flingFrom(
        tester.getTopLeft(area) + Offset(400, y),
        Offset(dx, 0),
        1000,
      );
      await tester.pumpAndSettle();
    }

    await fling(-300);
    expect(find.byKey(const Key('notes-add')), findsOneWidget);
    await fling(-300, 200);
    expect(find.byKey(const Key('tasks-new-folder')), findsOneWidget);
    await fling(-300, 200);
    expect(find.byKey(const Key('tasks-new-folder')), findsNothing);
    expect(find.byKey(const Key('reminder-title')), findsOneWidget);
    // Para el otro lado: Mensaje → Tareas.
    await fling(300, 200);
    expect(find.byKey(const Key('tasks-new-folder')), findsOneWidget);
  });

  testWidgets('En modo IA se pueden elegir los modelos de Claude', (
    tester,
  ) async {
    // Pantalla alta para que toda la configuración entre sin deslizar.
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = AppSettings(MemorySettingsStore(), MemoryKeyStore());
    await settings.load(['claude']);
    await settings.setMode(UsageMode.ai);
    await tester.pumpWidget(
      RecordameApp(reminders: MemoryReminderRepository(), settings: settings),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('top-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Configuración'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Inteligencia artificial'));
    await tester.pumpAndSettle();
    // Los tres modelos se ven con su explicación; tocar uno lo elige al toque.
    expect(find.text('Haiku 5.5'), findsOneWidget);
    expect(find.text('Sonnet 5.5'), findsOneWidget);
    await tester.tap(find.text('Opus 5.5'));
    await tester.pumpAndSettle();
    expect(settings.modelFor('claude'), 'claude-opus-5-5');
    expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);
  });

  testWidgets('Borrar la clave pide confirmación', (tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = AppSettings(
      MemorySettingsStore(),
      MemoryKeyStore({'claude': 'sk-ant-prueba'}),
    );
    await settings.load(['claude']);
    await settings.setMode(UsageMode.ai);
    await tester.pumpWidget(
      RecordameApp(
        reminders: MemoryReminderRepository(),
        settings: settings,
        aiProviderOverride: _FakeProvider('{}'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('top-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Configuración'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Inteligencia artificial'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Borrar'));
    await tester.pumpAndSettle();
    expect(find.text('¿Borrar la clave?'), findsOneWidget);
    await tester.tap(find.text('No, dejarla'));
    await tester.pumpAndSettle();
    expect(settings.hasKey('claude'), isTrue);
    await tester.tap(find.text('Borrar'));
    await tester.pumpAndSettle();
    // Pide la huella o el bloqueo del teléfono: si no se confirma, queda.
    var allow = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('recordame/identidad'),
      (call) async => allow,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('recordame/identidad'),
        null,
      ),
    );
    await tester.tap(find.text('Sí, borrar'));
    await tester.pumpAndSettle();
    expect(settings.hasKey('claude'), isTrue);
    expect(find.text('No se borró la clave.'), findsOneWidget);
    allow = true;
    await tester.tap(find.text('Borrar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sí, borrar'));
    await tester.pumpAndSettle();
    expect(settings.hasKey('claude'), isFalse);
  });

  testWidgets('Listado: elegir varios y borrarlos juntos, con un Deshacer', (
    tester,
  ) async {
    final due = DateTime.now().add(const Duration(days: 1));
    final repo = await pumpApp(tester, [
      Reminder(title: 'Uno', dueAt: due),
      Reminder(title: 'Dos', dueAt: due),
      Reminder(title: 'Tres', dueAt: due),
    ]);
    await tester.tap(find.text('Listado'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Todos (').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick-many')));
    await tester.pumpAndSettle();
    expect(find.text('Borrar varios'), findsOneWidget);
    expect(find.text('Listo'), findsNothing);
    // Cancelar y Borrar a la misma altura.
    expect(
      tester.getSize(find.byKey(const Key('pick-cancel'))).height,
      tester.getSize(find.byKey(const Key('pick-delete'))).height,
    );
    await tester.tap(find.text('Uno'));
    await tester.tap(find.text('Dos'));
    await tester.pumpAndSettle();
    expect(find.text('2 elegidos'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pick-delete')));
    await tester.pumpAndSettle();
    expect((await repo.watchAll().first).map((r) => r.title), ['Tres']);
    expect(find.text('Borrados: 2'), findsOneWidget);
    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    expect((await repo.watchAll().first).length, 3);
  });

  testWidgets('arriba, fuera del Chat: micrófono (sin "Nuevo")', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.byKey(const Key('top-mic')), findsNothing);
    await tester.tap(find.text('Calend.'));
    await tester.pumpAndSettle();
    expect(find.text('Nuevo'), findsNothing);
    expect(find.byKey(const Key('top-mic')), findsOneWidget);
    // Sin IA, abre la carga a mano.
    await tester.tap(find.byKey(const Key('top-mic')));
    await tester.pumpAndSettle();
    expect(find.text('Guardar'), findsWidgets);
  });
  testWidgets('Chat: si cae a la misma hora que otro, primero pregunta', (
    tester,
  ) async {
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final at = DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 16);
    final repo = MemoryReminderRepository([
      Reminder(id: 1, title: 'Turno con el masajista', dueAt: at),
    ]);
    final settings = AppSettings(
      MemorySettingsStore(),
      MemoryKeyStore({'claude': 'sk-ant-prueba'}),
    );
    await settings.load(['claude']);
    await settings.setMode(UsageMode.ai);
    final date =
        '${at.year}-${at.month.toString().padLeft(2, '0')}-${at.day.toString().padLeft(2, '0')}';
    final answer =
        '{"ok":true,"title":"Ir al masajista","date":"$date","time":"16:00",'
        '"repeat":"none","weekdays":[],"dates":[],"message":"Listo"}';
    await tester.pumpWidget(
      RecordameApp(
        reminders: repo,
        settings: settings,
        aiProviderOverride: _FakeProvider(answer),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('chat-input')),
      'recordame mañana a las 4 de la tarde ir al masajista',
    );
    await tester.tap(find.byTooltip('Enviar'));
    await tester.pumpAndSettle();

    // Primero el cartel, sin la prioridad.
    expect(find.text('Ya tenés uno a la misma hora'), findsOneWidget);
    expect(find.text('Turno con el masajista'), findsOneWidget);
    expect(find.byKey(const Key('priority-alta')), findsNothing);

    await tester.ensureVisible(find.byKey(const Key('same-time-shift')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('same-time-shift')));
    await tester.pumpAndSettle();
    final moved = (await repo.watchAll().first).firstWhere(
      (r) => r.title == 'Ir al masajista',
    );
    expect(moved.dueAt, at.add(const Duration(minutes: 1)));
    expect(settings.isShifted(moved), isTrue);
    expect(find.text('Ya tenés uno a la misma hora'), findsNothing);
    // Después, la prioridad.
    expect(find.byKey(const Key('priority-alta')), findsOneWidget);

    // Deshacer vuelve a la hora de antes y a la pregunta.
    await tester.tap(find.byKey(const Key('undo')));
    await tester.pumpAndSettle();
    final back = (await repo.watchAll().first).firstWhere(
      (r) => r.title == 'Ir al masajista',
    );
    expect(back.dueAt, at);
    expect(find.text('Ya tenés uno a la misma hora'), findsOneWidget);

    // "Dejar los dos" no cambia la hora.
    await tester.ensureVisible(find.byKey(const Key('same-time-keep')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('same-time-keep')));
    await tester.pumpAndSettle();
    expect(
      (await repo.watchAll().first)
          .where((r) => r.dueAt == at)
          .map((r) => r.title),
      containsAll(['Turno con el masajista', 'Ir al masajista']),
    );
    expect(find.byKey(const Key('priority-alta')), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });
}

class _FakeProvider implements AiProvider {
  _FakeProvider(this.answer, [this.later = const []]);

  final String answer;

  /// Respuestas para las consultas siguientes, en orden.
  final List<String> later;
  int _calls = 0;
  String? lastUser;

  @override
  String get id => 'claude';
  @override
  String get name => 'Prueba';
  @override
  String get defaultModel => 'modelo';
  @override
  List<(String, String)> get suggestedModels => const [];
  @override
  String get keyPrefix => '';
  @override
  String get keysUrl => '';
  @override
  String get billingUrl => '';
  @override
  List<String> get guideSteps => const [];

  @override
  Future<List<String>> listModels(String apiKey) async => ['modelo'];

  @override
  Future<AiResult> completeJson({
    required String apiKey,
    required String model,
    required String system,
    required String user,
    required Map<String, dynamic> schema,
  }) async {
    lastUser = user;
    final i = _calls++;
    final text = i == 0 || later.isEmpty
        ? answer
        : later[(i - 1).clamp(0, later.length - 1)];
    return AiResult(text, inputTokens: 1000, outputTokens: 200);
  }
}
