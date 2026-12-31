import 'package:pocketbase/pocketbase.dart';

import '../../domain/dates.dart';
import '../../domain/models/domain_models.dart';
import '../../platform/secure_token_store.dart';
import '../db/app_database.dart';

class SyncResult {
  const SyncResult({
    required this.success,
    required this.pushed,
    required this.pulled,
    required this.syncedAtIso,
    this.errorMessage,
  });

  final bool success;
  final int pushed;
  final int pulled;
  final String syncedAtIso;
  final String? errorMessage;
}

class SyncAccountState {
  const SyncAccountState({
    this.serverUrl = '',
    this.userId,
    this.email,
    this.lastSyncedAt,
    this.pendingDirtyCount = 0,
    this.isSyncing = false,
    this.lastError,
  });

  final String serverUrl;
  final String? userId;
  final String? email;
  final String? lastSyncedAt;
  final int pendingDirtyCount;
  final bool isSyncing;
  final String? lastError;

  bool get isSignedIn =>
      serverUrl.isNotEmpty && userId != null && userId!.isNotEmpty;

  SyncAccountState copyWith({
    String? serverUrl,
    String? userId,
    bool clearUser = false,
    String? email,
    String? lastSyncedAt,
    int? pendingDirtyCount,
    bool? isSyncing,
    String? lastError,
    bool clearError = false,
  }) {
    return SyncAccountState(
      serverUrl: serverUrl ?? this.serverUrl,
      userId: clearUser ? null : (userId ?? this.userId),
      email: clearUser ? null : (email ?? this.email),
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      pendingDirtyCount: pendingDirtyCount ?? this.pendingDirtyCount,
      isSyncing: isSyncing ?? this.isSyncing,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

/// Offline-first PocketBase synchronization engine.
///
/// Protocol:
/// 1. Push phase in dependency order:
///    `habits` -> `prompt_templates` -> `habit_logs` -> `journal_entries`.
///    On unique collision, fetch remote record and resolve via `client_updated_at`
///    Last-Write-Wins.
/// 2. Pull phase using `filter: updated > "{last_pulled_at}"` ascending with
///    pagination; advances cursor only after full batch commits cleanly.
class SyncRepository {
  SyncRepository(
    this._db, {
    Future<String?> Function()? readToken,
    Future<void> Function(String? token)? saveToken,
  })  : _readToken = readToken ?? SecureTokenStore.readToken,
        _saveToken = saveToken ?? SecureTokenStore.saveToken;

  final AppDatabase _db;
  final Future<String?> Function() _readToken;
  final Future<void> Function(String? token) _saveToken;
  PocketBase? _pb;

  static const _metaServerUrl = 'pb_server_url';
  static const _metaUserId = 'pb_user_id';
  static const _metaEmail = 'pb_email';
  static const _metaLastSynced = 'pb_last_synced_at';
  static const _metaCursorPrefix = 'pb_cursor_';

  Future<SyncAccountState> loadState() async {
    final url = await _db.getMeta(_metaServerUrl) ?? '';
    final userId = await _db.getMeta(_metaUserId);
    final email = await _db.getMeta(_metaEmail);
    final lastSynced = await _db.getMeta(_metaLastSynced);
    final dirty = await _db.countDirtyRecords();
    if (url.isNotEmpty) {
      final token = await _readToken();
      _pb = PocketBase(url);
      if (token != null && token.isNotEmpty) {
        _pb!.authStore.save(token, null);
      }
    }
    return SyncAccountState(
      serverUrl: url,
      userId: (userId == null || userId.isEmpty) ? null : userId,
      email: (email == null || email.isEmpty) ? null : email,
      lastSyncedAt: lastSynced,
      pendingDirtyCount: dirty,
    );
  }

  Future<SyncAccountState> signIn({
    required String serverUrl,
    required String email,
    required String password,
  }) async {
    final normalized = serverUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final pb = PocketBase(normalized);
    final auth = await pb.collection('users').authWithPassword(
          email.trim(),
          password,
        );
    _pb = pb;
    final userId = auth.record.id;
    await _saveToken(auth.token);
    await _db.setMeta(_metaServerUrl, normalized);
    await _db.setMeta(_metaUserId, userId);
    await _db.setMeta(_metaEmail, email.trim());
    await _db.adoptLocalOwner(userId);
    return loadState();
  }

  Future<SyncAccountState> signOut() async {
    _pb?.authStore.clear();
    _pb = null;
    await _saveToken(null);
    await _db.setMeta(_metaUserId, '');
    await _db.setMeta(_metaEmail, '');
    return loadState();
  }

  Future<SyncResult> syncNow() async {
    final state = await loadState();
    final nowIso = LocalDate.nowUtcIso();
    if (!state.isSignedIn || _pb == null) {
      return SyncResult(
        success: false,
        pushed: 0,
        pulled: 0,
        syncedAtIso: nowIso,
        errorMessage: 'Not signed in to PocketBase.',
      );
    }

    final pb = _pb!;
    final ownerId = state.userId!;
    var pushed = 0;
    var pulled = 0;

    try {
      // 1. Push phase in dependency order.
      for (final h in await _db.getDirtyHabits()) {
        await _pushRecord(
          pb: pb,
          collection: 'habits',
          id: h.id,
          body: h.copyWith(owner: ownerId).toJson(),
          localUpdatedAt: h.clientUpdatedAt,
        );
        await _db.upsertHabit(h.copyWith(owner: ownerId, isDirty: false));
        pushed++;
      }

      for (final t in await _db.getDirtyTemplates()) {
        await _pushRecord(
          pb: pb,
          collection: 'prompt_templates',
          id: t.id,
          body: t.copyWith(owner: ownerId).toJson(),
          localUpdatedAt: t.clientUpdatedAt,
        );
        await _db.upsertTemplate(t.copyWith(owner: ownerId, isDirty: false));
        pushed++;
      }

      for (final l in await _db.getDirtyHabitLogs()) {
        final remoteWinner = await _pushRecord(
          pb: pb,
          collection: 'habit_logs',
          id: l.id,
          body: l.copyWith(owner: ownerId).toJson(),
          localUpdatedAt: l.clientUpdatedAt,
          uniqueFilter:
              'owner="$ownerId" && habit_id="${l.habitId}" && log_date="${l.logDate}"',
        );
        if (remoteWinner != null) {
          final merged = HabitLog.fromJson(remoteWinner).copyWith(isDirty: false);
          if (merged.id != l.id) {
            await _db.replaceHabitLog(l.id, merged);
          } else {
            await _db.upsertHabitLog(merged);
          }
        } else {
          await _db.upsertHabitLog(l.copyWith(owner: ownerId, isDirty: false));
        }
        pushed++;
      }

      for (final j in await _db.getDirtyJournalEntries()) {
        final remoteWinner = await _pushRecord(
          pb: pb,
          collection: 'journal_entries',
          id: j.id,
          body: j.copyWith(owner: ownerId).toJson(),
          localUpdatedAt: j.clientUpdatedAt,
          uniqueFilter: 'owner="$ownerId" && entry_date="${j.entryDate}"',
        );
        if (remoteWinner != null) {
          final merged =
              JournalEntry.fromJson(remoteWinner).copyWith(isDirty: false);
          if (merged.id != j.id) {
            await _db.replaceJournalEntry(j.id, merged);
          } else {
            await _db.upsertJournalEntry(merged);
          }
        } else {
          await _db.upsertJournalEntry(j.copyWith(owner: ownerId, isDirty: false));
        }
        pushed++;
      }

      // 2. Pull phase in dependency order with cursor advancement per collection.
      pulled += await _pullCollection<Habit>(
        pb: pb,
        collection: 'habits',
        fromJson: Habit.fromJson,
        apply: (remote) async {
          final existing = (await _db.getAllHabits(includeDeleted: true))
              .where((h) => h.id == remote.id)
              .firstOrNull;
          if (existing == null ||
              !existing.isDirty ||
              remote.clientUpdatedAt.compareTo(existing.clientUpdatedAt) >= 0) {
            await _db.upsertHabit(remote.copyWith(isDirty: false));
          }
        },
      );

      pulled += await _pullCollection<PromptTemplate>(
        pb: pb,
        collection: 'prompt_templates',
        fromJson: PromptTemplate.fromJson,
        apply: (remote) async {
          final existing = (await _db.getAllTemplates(includeDeleted: true))
              .where((t) => t.id == remote.id)
              .firstOrNull;
          if (existing == null ||
              !existing.isDirty ||
              remote.clientUpdatedAt.compareTo(existing.clientUpdatedAt) >= 0) {
            await _db.upsertTemplate(remote.copyWith(isDirty: false));
          }
        },
      );

      pulled += await _pullCollection<HabitLog>(
        pb: pb,
        collection: 'habit_logs',
        fromJson: HabitLog.fromJson,
        apply: (remote) async {
          final existing = await _db.findLogByUnique(
            remote.owner,
            remote.habitId,
            remote.logDate,
          );
          if (existing == null) {
            await _db.upsertHabitLog(remote.copyWith(isDirty: false));
          } else if (!existing.isDirty ||
              remote.clientUpdatedAt.compareTo(existing.clientUpdatedAt) >= 0) {
            if (existing.id != remote.id) {
              await _db.replaceHabitLog(
                existing.id,
                remote.copyWith(isDirty: false),
              );
            } else {
              await _db.upsertHabitLog(remote.copyWith(isDirty: false));
            }
          }
        },
      );

      pulled += await _pullCollection<JournalEntry>(
        pb: pb,
        collection: 'journal_entries',
        fromJson: JournalEntry.fromJson,
        apply: (remote) async {
          final existing = await _db.findJournalByDate(
            remote.owner,
            remote.entryDate,
          );
          if (existing == null) {
            await _db.upsertJournalEntry(remote.copyWith(isDirty: false));
          } else if (!existing.isDirty ||
              remote.clientUpdatedAt.compareTo(existing.clientUpdatedAt) >= 0) {
            if (existing.id != remote.id) {
              await _db.replaceJournalEntry(
                existing.id,
                remote.copyWith(isDirty: false),
              );
            } else {
              await _db.upsertJournalEntry(remote.copyWith(isDirty: false));
            }
          }
        },
      );

      await _db.setMeta(_metaLastSynced, nowIso);
      return SyncResult(
        success: true,
        pushed: pushed,
        pulled: pulled,
        syncedAtIso: nowIso,
      );
    } catch (e) {
      return SyncResult(
        success: false,
        pushed: pushed,
        pulled: pulled,
        syncedAtIso: nowIso,
        errorMessage: e.toString(),
      );
    }
  }

  /// Pushes a record via update-or-create. On a unique-constraint collision,
  /// resolves by `client_updated_at` Last-Write-Wins and returns the winning
  /// remote JSON when the server copy is newer than the local copy.
  Future<Map<String, dynamic>?> _pushRecord({
    required PocketBase pb,
    required String collection,
    required String id,
    required Map<String, dynamic> body,
    required String localUpdatedAt,
    String? uniqueFilter,
  }) async {
    try {
      await pb.collection(collection).update(id, body: body);
      return null;
    } on ClientException catch (e) {
      if (e.statusCode == 404) {
        try {
          await pb.collection(collection).create(body: body);
          return null;
        } on ClientException catch (createErr) {
          if (createErr.statusCode == 400 && uniqueFilter != null) {
            final res = await pb.collection(collection).getList(
                  page: 1,
                  perPage: 1,
                  filter: uniqueFilter,
                );
            if (res.items.isNotEmpty) {
              final remote = res.items.first;
              final remoteUpdated =
                  (remote.data['client_updated_at'] as String?) ?? '';
              if (localUpdatedAt.compareTo(remoteUpdated) >= 0) {
                final updateBody = Map<String, dynamic>.from(body)
                  ..['id'] = remote.id;
                await pb.collection(collection).update(remote.id, body: updateBody);
                return null;
              }
              return Map<String, dynamic>.from(remote.data)
                ..['id'] = remote.id;
            }
          } else {
            rethrow;
          }
        }
      } else {
        rethrow;
      }
    }
    return null;
  }

  Future<int> _pullCollection<T>({
    required PocketBase pb,
    required String collection,
    required T Function(Map<String, dynamic>) fromJson,
    required Future<void> Function(T) apply,
  }) async {
    final cursorKey = '$_metaCursorPrefix$collection';
    var cursor = await _db.getMeta(cursorKey) ?? '';
    var page = 1;
    var count = 0;
    String? newestUpdated;

    while (true) {
      final filter = cursor.isEmpty ? '' : 'updated > "$cursor"';
      final result = await pb.collection(collection).getList(
            page: page,
            perPage: 100,
            sort: 'updated',
            filter: filter,
          );
      for (final record in result.items) {
        final merged = Map<String, dynamic>.from(record.data)
          ..['id'] = record.id;
        final item = fromJson(merged);
        await apply(item);
        count++;
        final upd = record.getStringValue('updated');
        if (upd.isNotEmpty) newestUpdated = upd;
      }
      if (page >= result.totalPages || result.items.isEmpty) break;
      page++;
    }

    if (newestUpdated != null) {
      await _db.setMeta(cursorKey, newestUpdated);
    }
    return count;
  }
}
