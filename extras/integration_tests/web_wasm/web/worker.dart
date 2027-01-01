import 'package:drift_sqlite/web.dart';
import 'package:sqlite3/common.dart';

void main() {
  WasmDatabase.workerMainForOpen(
    setupAllDatabases: (db) {
      db.createFunction(
        functionName: 'database_host',
        function: (args) => 'worker',
        argumentCount: const AllowedArgumentCount(0),
      );
    },
  );
}
