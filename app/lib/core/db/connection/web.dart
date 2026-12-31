import 'package:drift/drift.dart';
import 'package:drift/wasm.dart';

/// Opens Drift WASM database in the browser:
/// uses OPFS when cross-origin isolated (COOP/COEP headers present),
/// and falls back gracefully to IndexedDB otherwise.
QueryExecutor openConnectionImpl() {
  return DatabaseConnection.delayed(Future(() async {
    final result = await WasmDatabase.open(
      databaseName: 'habit_journal_db',
      sqlite3Uri: Uri.parse('sqlite3.wasm'),
      driftWorkerUri: Uri.parse('drift_worker.js'),
    );
    return result.resolvedExecutor;
  }));
}
