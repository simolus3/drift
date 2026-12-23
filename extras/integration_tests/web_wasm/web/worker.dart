import 'package:drift_sqlite/web.dart';
import 'package:sqlite3/wasm.dart';
import 'package:sqlite3_web/sqlite3_web.dart';

void main() {
  WebSqlite.workerEntrypoint(
    controller: DriftDatabaseController(
      setup: (db) {
        db.createFunction(
          functionName: 'database_host',
          function: (args) => 'worker',
          argumentCount: const AllowedArgumentCount(0),
        );
      },
    ),
  );
}
