import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/chat/dictation.dart';
import '../features/notebook/notes.dart';
import '../data/reminder.dart';
import '../features/notes/boxes.dart';
import 'palette.dart';

enum UsageMode { free, ai }

/// Idiomas para las respuestas de la IA y el dictado por voz.
const appLanguages = <(String, String)>[
  ('es-AR', 'Español (Argentina)'),
  ('es-ES', 'Español neutro'),
  ('en-US', 'English'),
  ('it-IT', 'Italiano'),
];

/// Dónde se guardan las preferencias (no secretas).
abstract class SettingsStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class PrefsSettingsStore implements SettingsStore {
  @override
  Future<String?> read(String key) async =>
      (await SharedPreferences.getInstance()).getString(key);

  @override
  Future<void> write(String key, String value) async =>
      (await SharedPreferences.getInstance()).setString(key, value);
}

class MemorySettingsStore implements SettingsStore {
  final _values = <String, String>{};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async => _values[key] = value;
}

/// Dónde se guardan las claves de API: cifradas, solo en el teléfono.
abstract class KeyStore {
  Future<String?> read(String providerId);
  Future<void> write(String providerId, String apiKey);
  Future<void> delete(String providerId);
}

class SecureKeyStore implements KeyStore {
  static const _storage = FlutterSecureStorage();
  static String _k(String id) => 'api_key_$id';

  @override
  Future<String?> read(String providerId) => _storage.read(key: _k(providerId));

  @override
  Future<void> write(String providerId, String apiKey) =>
      _storage.write(key: _k(providerId), value: apiKey);

  @override
  Future<void> delete(String providerId) =>
      _storage.delete(key: _k(providerId));
}

class MemoryKeyStore implements KeyStore {
  MemoryKeyStore([Map<String, String>? initial]) : _keys = {...?initial};

  final Map<String, String> _keys;

  @override
  Future<String?> read(String providerId) async => _keys[providerId];

  @override
  Future<void> write(String providerId, String apiKey) async =>
      _keys[providerId] = apiKey;

  @override
  Future<void> delete(String providerId) async => _keys.remove(providerId);
}

/// Configuración de la app. Avisa a las pantallas cuando cambia.
/// Un mensaje del chat con la IA (se guarda en el teléfono).
class ChatEntry {
  const ChatEntry(
    this.text, {
    this.mine = false,
    this.error = false,
    required this.at,
  });

  final String text;
  final bool mine;
  final bool error;
  final DateTime at;

  Map<String, dynamic> toJson() => {
    't': text,
    if (mine) 'm': true,
    if (error) 'e': true,
    'a': at.toIso8601String(),
  };

  static ChatEntry? fromJson(Object? j) {
    if (j is! Map) return null;
    final text = j['t'];
    final at = DateTime.tryParse('${j['a']}');
    if (text is! String || at == null) return null;
    return ChatEntry(text, mine: j['m'] == true, error: j['e'] == true, at: at);
  }
}

class AppSettings extends ChangeNotifier {
  AppSettings(this._store, this.keys);

  final SettingsStore _store;
  final KeyStore keys;

  UsageMode mode = UsageMode.free;
  String providerId = 'claude';
  String language = 'es-AR';
  final Map<String, String> _models = {};

  /// Proveedores que tienen una clave guardada.
  final Set<String> _withKey = {};

  bool hasKey(String providerId) => _withKey.contains(providerId);

  /// Modo IA con clave cargada: se puede usar el chat inteligente.
  bool get aiReady => mode == UsageMode.ai && hasKey(providerId);

  String? modelFor(String providerId) => _models[providerId];

  final Map<String, (double, DateTime)> _balances = {};

  /// Saldo que el usuario anotó que cargó y cuándo, o null.
  (double, DateTime)? balanceFor(String providerId) => _balances[providerId];

  Future<void> setBalance(String providerId, double amountUsd) async {
    final now = DateTime.now();
    _balances[providerId] = (amountUsd, now);
    notifyListeners();
    await _store.write(
      'balance_$providerId',
      '$amountUsd|${now.toIso8601String()}',
    );
  }

  /// Lo hablado con la IA (los últimos [maxChat] mensajes).
  final List<ChatEntry> chatHistory = [];
  static const maxChat = 300;

  Future<void> addChat(ChatEntry entry) async {
    chatHistory.add(entry);
    if (chatHistory.length > maxChat) {
      chatHistory.removeRange(0, chatHistory.length - maxChat);
    }
    await _saveChat();
  }

  Future<void> clearChat() async {
    chatHistory.clear();
    notifyListeners();
    await _saveChat();
  }

  // --- Corridos un minuto (dos a la misma hora, versión 4.7) ---

  /// Recordatorios que se corrieron para no sonar junto con otro: título y
  /// hora. Si después se les cambia el título o la hora, la marquita
  /// "corrido 1 min" se va sola.
  final List<String> _shifted = [];

  static String _shiftKey(Reminder r) =>
      '${r.title}|${r.dueAt.millisecondsSinceEpoch}';

  bool isShifted(Reminder r) => _shifted.contains(_shiftKey(r));

  Future<void> markShifted(Reminder r, {bool on = true}) async {
    _shifted.remove(_shiftKey(r));
    if (on) _shifted.add(_shiftKey(r));
    if (_shifted.length > 200) _shifted.removeRange(0, _shifted.length - 200);
    notifyListeners();
    await _store.write('corridos', jsonEncode(_shifted));
  }

  // --- Notas y Tareas (reemplazan a la Libreta) ---

  /// Carpetas y notas de la solapa Notas.
  final List<NoteBox> notes = [];

  /// Carpetas y tareas de la solapa Tareas (en el orden del usuario).
  final List<TaskFolder> taskFolders = [];
  final List<TaskItem> tasks = [];

  /// Colores de los botones de Notas y Tareas en la barra de abajo
  /// (Configuración → Colores).
  static const defaultNotesColor = Color(0xFFD99A00);
  static const defaultTasksColor = Color(0xFF2E8B57);
  Color notesColor = defaultNotesColor;
  Color tasksColor = defaultTasksColor;

  Future<void> setTabColors({Color? notes, Color? tasks}) async {
    if (notes != null) notesColor = notes;
    if (tasks != null) tasksColor = tasks;
    _tabColorsRaw = jsonEncode({
      'notas': notesColor.toARGB32(),
      'tareas': tasksColor.toARGB32(),
    });
    notifyListeners();
    await _store.write('colores_barra', _tabColorsRaw!);
  }

  Future<void> resetTabColors() =>
      setTabColors(notes: defaultNotesColor, tasks: defaultTasksColor);

  /// Tareas sin hacer (el número rojo de Tareas).
  int get tasksToDo => tasks.where((t) => !t.done).length;

  Future<void> saveNoteBoxes() async {
    notifyListeners();
    await _store.write('notas', NoteBox.encodeAll(notes));
  }

  Future<void> saveTasks() async {
    notifyListeners();
    await _store.write('tareas', encodeTasks(taskFolders, tasks));
  }

  /// Borra una carpeta o nota con todo lo de adentro.
  Future<void> deleteNoteBox(NoteBox n) async {
    final ids = {n.id, for (final x in notesInside(notes, n.id)) x.id};
    notes.removeWhere((x) => ids.contains(x.id));
    await saveNoteBoxes();
  }

  /// Borra una carpeta de Tareas con sus tareas. Devuelve los recordatorios
  /// que tenían programados (para borrarlos).
  Future<List<int>> deleteTaskFolder(TaskFolder f) async {
    final gone = tasks.where((t) => t.folder == f.id).toList();
    tasks.removeWhere((t) => t.folder == f.id);
    taskFolders.remove(f);
    await saveTasks();
    return [for (final t in gone) ?t.reminderId];
  }

  /// Suma tareas al final de las que hay para hacer.
  Future<void> addTasks(TaskFolder f, Iterable<String> names) async {
    final now = DateTime.now();
    tasks.addAll([
      for (final n in names) TaskItem(name: n, folder: f.id, created: now),
    ]);
    await saveTasks();
  }

  /// Sube (-1) o baja (+1) entre las de su carpeta y su lista.
  Future<void> moveTask(TaskItem t, int dir) async {
    final same = tasks
        .where((x) => x.folder == t.folder && x.done == t.done)
        .toList();
    final i = same.indexOf(t);
    final j = i + dir;
    if (i < 0 || j < 0 || j >= same.length) return;
    final a = tasks.indexOf(t);
    final b = tasks.indexOf(same[j]);
    tasks[a] = same[j];
    tasks[b] = t;
    await saveTasks();
  }

  /// La Libreta vieja: solo se lee para pasarla a Notas y Tareas.
  final List<NoteFolder> folders = [];

  Future<void> _saveChat() => _store.write(
    'chat_history',
    jsonEncode([for (final e in chatHistory) e.toJson()]),
  );

  // --- Google Calendar (el calendario del teléfono) ---

  String? calendarId;
  String? calendarName;

  /// Dictado con pausas largas (prueba): pide a Android que espere más antes
  /// de cortar cuando uno hace una pausa.
  bool longPauseDictation = false;

  /// De Alerta Ya → al calendario.
  bool calendarSend = false;

  /// Del calendario → a Alerta Ya, automático.
  bool calendarAuto = false;

  /// Eventos que ya se vieron (para traer solo los nuevos).
  final Set<String> calendarKnown = {};

  /// Colores (Configuración → Colores): día/noche y lo elegido en cada uno.
  DayNight dayNight = DayNight.auto;
  ColorSet dayColors = const ColorSet();
  ColorSet nightColors = const ColorSet();

  /// Ícono del teléfono (id de `appIcons`).
  String appIconId = 'clasico';

  ColorSet colorsFor({required bool night}) => night ? nightColors : dayColors;

  Future<void> setDayNight(DayNight value) async {
    dayNight = value;
    notifyListeners();
    await _store.write('dia_noche', value.name);
  }

  Future<void> setColors(ColorSet value, {required bool night}) async {
    if (night) {
      nightColors = value;
    } else {
      dayColors = value;
    }
    notifyListeners();
    await _store.write(night ? 'colores_noche' : 'colores_dia', value.encode());
  }

  Future<void> setAppIcon(String id) async {
    appIconId = id;
    notifyListeners();
    await _store.write('icono', id);
  }

  Future<void> setCalendar(String id, String name) async {
    calendarId = id;
    calendarName = name;
    notifyListeners();
    await _store.write('cal_id', id);
    await _store.write('cal_name', name);
  }

  Future<void> setLongPauseDictation(bool value) async {
    longPauseDictation = value;
    Dictation.longPause = value;
    notifyListeners();
    await _store.write('dictado_pausas_largas', '$value');
  }

  Future<void> setCalendarSend(bool value) async {
    calendarSend = value;
    notifyListeners();
    await _store.write('cal_send', '$value');
  }

  Future<void> setCalendarAuto(
    bool value, {
    Iterable<String> known = const [],
  }) async {
    calendarAuto = value;
    calendarKnown
      ..clear()
      ..addAll(known);
    notifyListeners();
    await _store.write('cal_auto', '$value');
    await _saveKnown();
  }

  /// Link privado (iCal) de un calendario de Google: Alerta Ya lo lee
  /// directo de Google. Se guarda cifrado, como las claves (es secreto) y
  /// no va en la copia.
  String? icalUrl;

  Future<void> setIcalUrl(String? url) async {
    icalUrl = url;
    if (url == null) {
      await keys.delete(_icalKey);
    } else {
      await keys.write(_icalKey, url);
    }
    notifyListeners();
  }

  static const _icalKey = 'ical_google';

  Future<void> addCalendarKnown(Iterable<String> ids) async {
    calendarKnown.addAll(ids);
    await _saveKnown();
  }

  Future<void> _saveKnown() =>
      _store.write('cal_known', jsonEncode(calendarKnown.toList()));

  // --- Copia de seguridad ---

  /// Archivo elegido para la copia (dirección de Android) y su nombre.
  String? backupUri;
  String? backupName;
  DateTime? backupLast;

  /// Por qué falló la última copia automática (null si anduvo).
  String? backupError;

  Future<void> setBackupTarget(String uri, String name) async {
    backupUri = uri;
    backupName = name;
    notifyListeners();
    await _store.write('backup_uri', uri);
    await _store.write('backup_name', name);
  }

  Future<void> setBackupResult({DateTime? at, String? error}) async {
    if (at != null) backupLast = at;
    backupError = error;
    notifyListeners();
    if (at != null) await _store.write('backup_last', at.toIso8601String());
    await _store.write('backup_error', error ?? '');
  }

  /// Las preferencias que viajan en la copia (sin claves de API).
  Map<String, String> exportPrefs(Iterable<String> providerIds) => {
    'mode': mode.name,
    'provider': providerId,
    'language': language,
    'dia_noche': dayNight.name,
    'colores_dia': dayColors.encode(),
    'colores_noche': nightColors.encode(),
    'notas': NoteBox.encodeAll(notes),
    'tareas': encodeTasks(taskFolders, tasks),
    'colores_barra': ?_tabColorsRaw,
    'prioridades': ?prioritiesRaw,
    for (final id in providerIds)
      if (_models[id] != null) 'model_$id': _models[id]!,
    for (final id in providerIds)
      if (_balances[id] != null)
        'balance_$id':
            '${_balances[id]!.$1}|${_balances[id]!.$2.toIso8601String()}',
  };

  /// Restaura preferencias y chat de una copia.
  Future<void> importPrefs(
    Map<String, String> prefs,
    List<ChatEntry> chat,
    Iterable<String> providerIds,
  ) async {
    for (final e in prefs.entries) {
      if (e.key == 'mode' ||
          e.key == 'provider' ||
          e.key == 'language' ||
          e.key == 'dia_noche' ||
          e.key == 'colores_dia' ||
          e.key == 'colores_noche' ||
          e.key == 'color_pending' ||
          e.key == 'color_done' ||
          e.key == 'libreta' ||
          e.key == 'notas' ||
          e.key == 'tareas' ||
          e.key == 'colores_barra' ||
          e.key == 'prioridades' ||
          e.key.startsWith('model_') ||
          e.key.startsWith('balance_')) {
        await _store.write(e.key, e.value);
      }
    }
    // Una copia vieja (de antes de Notas y Tareas) trae solo la Libreta:
    // se pasa de nuevo a Notas y Tareas al cargar.
    if (prefs.containsKey('libreta') && !prefs.containsKey('tareas')) {
      await _store.write('notas', '');
      await _store.write('tareas', '');
    }
    chatHistory
      ..clear()
      ..addAll(
        chat.length > maxChat ? chat.sublist(chat.length - maxChat) : chat,
      );
    await _saveChat();
    await load(providerIds);
  }

  /// Lo que hace cada prioridad de aviso (JSON de `PriorityConfig`; lo
  /// guarda `NotificationService.setPriorities`). Solo para la copia.
  String? prioritiesRaw;

  Future<void> load(Iterable<String> providerIds) async {
    prioritiesRaw = await _store.read('prioridades');
    try {
      final loaded = NoteFolder.decodeAll(await _store.read('libreta'));
      folders
        ..clear()
        ..addAll(loaded);
    } catch (_) {}
    await _loadNotesAndTasks();
    calendarId = await _store.read('cal_id');
    calendarName = await _store.read('cal_name');
    longPauseDictation = await _store.read('dictado_pausas_largas') == 'true';
    Dictation.longPause = longPauseDictation;
    calendarSend = await _store.read('cal_send') == 'true';
    calendarAuto = await _store.read('cal_auto') == 'true';
    try {
      icalUrl = await keys.read(_icalKey);
    } catch (_) {}
    try {
      calendarKnown
        ..clear()
        ..addAll(
          ((jsonDecode(await _store.read('cal_known') ?? '[]') as List)).map(
            (e) => '$e',
          ),
        );
    } catch (_) {}
    dayNight =
        DayNight.values.asNameMap()[await _store.read('dia_noche')] ??
        DayNight.auto;
    appIconId = await _store.read('icono') ?? appIconId;
    final savedDay = await _store.read('colores_dia');
    final savedNight = await _store.read('colores_noche');
    dayColors = ColorSet.decode(savedDay);
    nightColors = ColorSet.decode(savedNight);
    // Versión anterior: solo los colores del Listado (pendientes y hechos).
    final oldPending = await _store.read('color_pending');
    final oldDone = await _store.read('color_done');
    if (savedDay == null && (oldPending != null || oldDone != null)) {
      dayColors = dayColors.copyWith(pending: oldPending, done: oldDone);
      nightColors = nightColors.copyWith(pending: oldPending, done: oldDone);
    }
    backupUri = await _store.read('backup_uri');
    backupName = await _store.read('backup_name');
    backupLast = DateTime.tryParse(await _store.read('backup_last') ?? '');
    final backupErr = await _store.read('backup_error');
    backupError = (backupErr?.isEmpty ?? true) ? null : backupErr;
    try {
      _shifted
        ..clear()
        ..addAll(
          (jsonDecode(await _store.read('corridos') ?? '[]') as List)
              .cast<String>(),
        );
    } catch (_) {}
    final chat = await _store.read('chat_history');
    if (chat != null) {
      try {
        chatHistory
          ..clear()
          ..addAll((jsonDecode(chat) as List).map(ChatEntry.fromJson).nonNulls);
      } catch (_) {
        // Si quedó algo roto, se empieza un chat nuevo.
      }
    }
    mode =
        UsageMode.values.asNameMap()[await _store.read('mode')] ??
        UsageMode.free;
    providerId = await _store.read('provider') ?? providerId;
    final savedLanguage = await _store.read('language');
    // Si quedó guardado un idioma que ya no se ofrece, se vuelve al de Argentina.
    if (appLanguages.any((l) => l.$1 == savedLanguage)) {
      language = savedLanguage!;
    }
    for (final id in providerIds) {
      final model = await _store.read('model_$id');
      if (model != null) _models[id] = model;
      final balance = (await _store.read('balance_$id'))?.split('|');
      if (balance != null && balance.length == 2) {
        final amount = double.tryParse(balance[0]);
        final at = DateTime.tryParse(balance[1]);
        if (amount != null && at != null) _balances[id] = (amount, at);
      }
      if ((await keys.read(id))?.isNotEmpty ?? false) _withKey.add(id);
    }
    notifyListeners();
  }

  String? _tabColorsRaw;

  Future<void> _loadNotesAndTasks() async {
    final rawNotes = await _store.read('notas');
    final rawTasks = await _store.read('tareas');
    notes.clear();
    taskFolders.clear();
    tasks.clear();
    if ((rawNotes ?? '').isEmpty && (rawTasks ?? '').isEmpty) {
      // Primera vez con Notas y Tareas: se pasa lo que había en la Libreta.
      if (folders.isNotEmpty) {
        final (n, f, t) = migrateNotebook(folders);
        notes.addAll(n);
        taskFolders.addAll(f);
        tasks.addAll(t);
        await _store.write('notas', NoteBox.encodeAll(notes));
        await _store.write('tareas', encodeTasks(taskFolders, tasks));
      }
    } else {
      try {
        notes.addAll(NoteBox.decodeAll(rawNotes));
      } catch (_) {}
      try {
        final (f, t) = decodeTasks(rawTasks);
        taskFolders.addAll(f);
        tasks.addAll(t);
      } catch (_) {}
    }
    _tabColorsRaw = await _store.read('colores_barra');
    try {
      final j = jsonDecode(_tabColorsRaw ?? '{}') as Map<String, dynamic>;
      notesColor = j['notas'] is int
          ? Color(j['notas'] as int)
          : defaultNotesColor;
      tasksColor = j['tareas'] is int
          ? Color(j['tareas'] as int)
          : defaultTasksColor;
    } catch (_) {}
  }

  Future<void> setMode(UsageMode value) async {
    mode = value;
    notifyListeners();
    await _store.write('mode', value.name);
  }

  Future<void> setProvider(String id) async {
    providerId = id;
    notifyListeners();
    await _store.write('provider', id);
  }

  Future<void> setLanguage(String code) async {
    language = code;
    notifyListeners();
    await _store.write('language', code);
  }

  Future<void> setModel(String providerId, String model) async {
    _models[providerId] = model;
    notifyListeners();
    await _store.write('model_$providerId', model);
  }

  Future<void> saveKey(String providerId, String apiKey) async {
    await keys.write(providerId, apiKey.trim());
    _withKey.add(providerId);
    notifyListeners();
  }

  Future<void> deleteKey(String providerId) async {
    await keys.delete(providerId);
    _withKey.remove(providerId);
    notifyListeners();
  }
}
