import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_journal_app/core/db/app_database.dart';
import 'package:habit_journal_app/core/sync/sync_repository.dart';
import 'package:habit_journal_app/domain/models/domain_models.dart';

class _FakePocketBaseServer {
  _FakePocketBaseServer(this._server);

  final HttpServer _server;
  final List<String> requestLog = [];
  final Map<String, Map<String, Map<String, dynamic>>> store = {
    'habits': {},
    'prompt_templates': {},
    'habit_logs': {},
    'journal_entries': {},
  };
  int _seq = 1;

  String get url => 'http://${_server.address.host}:${_server.port}';

  static Future<_FakePocketBaseServer> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final fake = _FakePocketBaseServer(server);
    server.listen(fake._handle);
    return fake;
  }

  Future<void> close() => _server.close(force: true);

  String nextUpdatedStamp() {
    final sec = (_seq++).toString().padLeft(2, '0');
    return '2026-12-30 10:00:$sec.000Z';
  }

  void seedRecord(String collection, Map<String, dynamic> record) {
    final copy = Map<String, dynamic>.from(record);
    copy.putIfAbsent('updated', nextUpdatedStamp);
    copy.putIfAbsent('created', () => copy['updated']);
    store[collection]![copy['id'] as String] = copy;
  }

  Future<void> _handle(HttpRequest req) async {
    final path = req.uri.path;
    final method = req.method;
    requestLog.add('$method $path');

    final bodyText = await utf8.decoder.bind(req).join();
    final bodyJson = bodyText.isEmpty
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(jsonDecode(bodyText) as Map);

    if (method == 'POST' && path == '/api/collections/users/auth-with-password') {
      _writeJson(req.response, 200, {
        'token': 'test_jwt_token',
        'record': {
          'id': 'usr000000000001',
          'email': bodyJson['identity'],
          'collectionId': '_pb_users_auth_',
          'collectionName': 'users',
        },
      });
      return;
    }

    final parts = path.split('/').where((p) => p.isNotEmpty).toList();
    // /api/collections/<col>/records[/<id>]
    if (parts.length >= 4 &&
        parts[0] == 'api' &&
        parts[1] == 'collections' &&
        parts[3] == 'records') {
      final col = parts[2];
      final records = store[col];
      if (records == null) {
        _writeJson(req.response, 404, {'code': 404, 'message': 'Missing collection'});
        return;
      }

      if (parts.length == 4 && method == 'GET') {
        final filter = req.uri.queryParameters['filter'] ?? '';
        var items = records.values.toList();
        items = _applyFilter(items, filter);
        items.sort(
          (a, b) => (a['updated'] as String).compareTo(b['updated'] as String),
        );
        _writeJson(req.response, 200, {
          'page': 1,
          'perPage': 100,
          'totalItems': items.length,
          'totalPages': 1,
          'items': items,
        });
        return;
      }

      if (parts.length == 4 && method == 'POST') {
        if (_hasUniqueCollision(col, bodyJson, excludeId: null)) {
          _writeJson(req.response, 400, {
            'code': 400,
            'message': 'Failed to create record.',
            'data': {'unique': {'code': 'validation_not_unique'}},
          });
          return;
        }
        final saved = Map<String, dynamic>.from(bodyJson)
          ..['updated'] = nextUpdatedStamp();
        saved.putIfAbsent('created', () => saved['updated']);
        records[saved['id'] as String] = saved;
        _writeJson(req.response, 200, saved);
        return;
      }

      if (parts.length == 5 && method == 'PATCH') {
        final id = parts[4];
        if (!records.containsKey(id)) {
          _writeJson(req.response, 404, {'code': 404, 'message': 'Not found'});
          return;
        }
        final updated = Map<String, dynamic>.from(records[id]!)
          ..addAll(bodyJson)
          ..['id'] = id
          ..['updated'] = nextUpdatedStamp();
        records[id] = updated;
        _writeJson(req.response, 200, updated);
        return;
      }
    }

    _writeJson(req.response, 404, {'code': 404, 'message': 'Unhandled $method $path'});
  }

  bool _hasUniqueCollision(
    String col,
    Map<String, dynamic> candidate, {
    required String? excludeId,
  }) {
    for (final rec in store[col]!.values) {
      if (rec['id'] == excludeId) continue;
      if (col == 'habit_logs' &&
          rec['owner'] == candidate['owner'] &&
          rec['habit_id'] == candidate['habit_id'] &&
          rec['log_date'] == candidate['log_date']) {
        return true;
      }
      if (col == 'journal_entries' &&
          rec['owner'] == candidate['owner'] &&
          rec['entry_date'] == candidate['entry_date']) {
        return true;
      }
    }
    return false;
  }

  List<Map<String, dynamic>> _applyFilter(
    List<Map<String, dynamic>> items,
    String filter,
  ) {
    if (filter.isEmpty) return items;
    final updatedMatch = RegExp(r'updated > "([^"]+)"').firstMatch(filter);
    if (updatedMatch != null) {
      final cursor = updatedMatch.group(1)!;
      return items
          .where((r) => (r['updated'] as String).compareTo(cursor) > 0)
          .toList();
    }
    final eqMatches = RegExp(r'(\w+)="([^"]+)"').allMatches(filter).toList();
    if (eqMatches.isNotEmpty) {
      return items.where((r) {
        for (final m in eqMatches) {
          if (r[m.group(1)!]?.toString() != m.group(2)!) return false;
        }
        return true;
      }).toList();
    }
    return items;
  }

  void _writeJson(HttpResponse res, int status, Map<String, dynamic> data) {
    res.statusCode = status;
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(data));
    res.close();
  }
}

void main() {
  late _FakePocketBaseServer server;
  late AppDatabase db;
  String? savedToken;
  late SyncRepository repo;

  setUp(() async {
    server = await _FakePocketBaseServer.start();
    db = AppDatabase(NativeDatabase.memory());
    savedToken = null;
    repo = SyncRepository(
      db,
      readToken: () async => savedToken,
      saveToken: (t) async => savedToken = t,
    );
  });

  tearDown(() async {
    await db.close();
    await server.close();
  });

  test('signIn adopts local owner and pushes in dependency order', () async {
    await db.upsertHabit(const Habit(
      id: 'hab000000000001',
      owner: 'local',
      name: 'Read',
      startDate: '2026-12-01',
      clientUpdatedAt: '2026-12-30T08:00:00Z',
    ));
    await db.upsertTemplate(const PromptTemplate(
      id: 'tpl000000000001',
      owner: 'local',
      title: 'Evening',
      prompts: [PromptField(id: 'p1', label: 'Win')],
      clientUpdatedAt: '2026-12-30T08:00:00Z',
    ));
    await db.upsertHabitLog(const HabitLog(
      id: 'log000000000001',
      owner: 'local',
      habitId: 'hab000000000001',
      logDate: '2026-12-30',
      status: LogStatus.done,
      clientUpdatedAt: '2026-12-30T08:00:00Z',
    ));
    await db.upsertJournalEntry(const JournalEntry(
      id: 'jrn000000000001',
      owner: 'local',
      entryDate: '2026-12-30',
      templateId: 'tpl000000000001',
      bodyMarkdown: 'Good day',
      clientUpdatedAt: '2026-12-30T08:00:00Z',
    ));

    final acct = await repo.signIn(
      serverUrl: server.url,
      email: 'me@example.com',
      password: 'secret',
    );
    expect(acct.isSignedIn, isTrue);
    expect(acct.userId, 'usr000000000001');
    expect(savedToken, 'test_jwt_token');

    final res = await repo.syncNow();
    expect(res.success, isTrue, reason: res.errorMessage);
    expect(res.pushed, 4);
    expect(await db.countDirtyRecords(), 0);

    final createOrder = server.requestLog
        .where((e) => e.startsWith('POST /api/collections/') && e.endsWith('/records'))
        .toList();
    expect(createOrder, [
      'POST /api/collections/habits/records',
      'POST /api/collections/prompt_templates/records',
      'POST /api/collections/habit_logs/records',
      'POST /api/collections/journal_entries/records',
    ]);
  });

  test('unique collision on habit_logs resolves LWW (remote newer wins & replaces id)', () async {
    await repo.signIn(
      serverUrl: server.url,
      email: 'me@example.com',
      password: 'secret',
    );

    server.seedRecord('habit_logs', {
      'id': 'rem000000000001',
      'owner': 'usr000000000001',
      'habit_id': 'hab000000000001',
      'log_date': '2026-12-30',
      'status': 'done',
      'note': 'Remote wins',
      'client_updated_at': '2026-12-30T12:00:00Z',
      'deleted_at': null,
    });

    await db.upsertHabitLog(const HabitLog(
      id: 'loc000000000001',
      owner: 'usr000000000001',
      habitId: 'hab000000000001',
      logDate: '2026-12-30',
      status: LogStatus.missed,
      note: 'Local stale',
      clientUpdatedAt: '2026-12-30T09:00:00Z',
      isDirty: true,
    ));

    final res = await repo.syncNow();
    expect(res.success, isTrue, reason: res.errorMessage);

    final logs = await db.getAllHabitLogs();
    expect(logs, hasLength(1));
    expect(logs.single.id, 'rem000000000001');
    expect(logs.single.status, LogStatus.done);
    expect(logs.single.note, 'Remote wins');
    expect(logs.single.isDirty, isFalse);
  });

  test('unique collision on habit_logs resolves LWW (local newer updates remote)', () async {
    await repo.signIn(
      serverUrl: server.url,
      email: 'me@example.com',
      password: 'secret',
    );

    server.seedRecord('habit_logs', {
      'id': 'rem000000000002',
      'owner': 'usr000000000001',
      'habit_id': 'hab000000000001',
      'log_date': '2026-12-29',
      'status': 'missed',
      'note': 'Remote stale',
      'client_updated_at': '2026-12-29T08:00:00Z',
      'deleted_at': null,
    });

    await db.upsertHabitLog(const HabitLog(
      id: 'loc000000000002',
      owner: 'usr000000000001',
      habitId: 'hab000000000001',
      logDate: '2026-12-29',
      status: LogStatus.done,
      note: 'Local wins',
      clientUpdatedAt: '2026-12-29T18:00:00Z',
      isDirty: true,
    ));

    final res = await repo.syncNow();
    expect(res.success, isTrue, reason: res.errorMessage);

    expect(server.store['habit_logs']!['rem000000000002']!['note'], 'Local wins');
    final logs = await db.getAllHabitLogs();
    expect(logs, hasLength(1));
    expect(logs.single.id, 'rem000000000002');
    expect(logs.single.note, 'Local wins');
  });

  test('incremental pull handles cursor, soft delete, and journal unique id swap', () async {
    await repo.signIn(
      serverUrl: server.url,
      email: 'me@example.com',
      password: 'secret',
    );

    server.seedRecord('habits', {
      'id': 'hab000000000009',
      'owner': 'usr000000000001',
      'name': 'Walk',
      'description': '',
      'color_hex': '#22C55E',
      'icon_name': 'directions_walk',
      'schedule_type': 'daily',
      'schedule_days': [1, 2, 3, 4, 5, 6, 7],
      'target_per_week': 7,
      'start_date': '2026-12-01',
      'archived_at': null,
      'sort_order': 0,
      'reminder_time': null,
      'client_updated_at': '2026-12-30T10:00:00Z',
      'deleted_at': null,
    });

    final first = await repo.syncNow();
    expect(first.success, isTrue, reason: first.errorMessage);
    expect(first.pulled, 1);
    expect((await db.getAllHabits()).map((h) => h.id), ['hab000000000009']);

    // Second sync with no remote changes pulls 0 (cursor works).
    final second = await repo.syncNow();
    expect(second.success, isTrue);
    expect(second.pulled, 0);

    // Remote soft delete propagates and hides habit from default queries.
    server.seedRecord('habits', {
      ...server.store['habits']!['hab000000000009']!,
      'updated': server.nextUpdatedStamp(),
      'client_updated_at': '2026-12-30T11:00:00Z',
      'deleted_at': '2026-12-30T11:00:00Z',
    });

    // Local clean journal entry with old ID replaced cleanly by remote ID on pull.
    await db.upsertJournalEntry(const JournalEntry(
      id: 'jrnloc000000001',
      owner: 'usr000000000001',
      entryDate: '2026-12-28',
      bodyMarkdown: 'Old clean text',
      clientUpdatedAt: '2026-12-28T10:00:00Z',
      isDirty: false,
    ));
    server.seedRecord('journal_entries', {
      'id': 'jrnrem000000001',
      'owner': 'usr000000000001',
      'entry_date': '2026-12-28',
      'template_id': null,
      'prompt_answers_json': {},
      'body_markdown': 'Updated from web',
      'tags_json': ['sync'],
      'client_updated_at': '2026-12-30T11:30:00Z',
      'deleted_at': null,
    });

    final third = await repo.syncNow();
    expect(third.success, isTrue, reason: third.errorMessage);
    expect(await db.getAllHabits(), isEmpty);
    expect(await db.getAllHabits(includeDeleted: true), hasLength(1));

    final entries = await db.getAllJournalEntries();
    expect(entries, hasLength(1));
    expect(entries.single.id, 'jrnrem000000001');
    expect(entries.single.bodyMarkdown, 'Updated from web');
  });
}
