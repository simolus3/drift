// A full cross-platform example is available here: https://github.com/simolus3/drift/tree/develop/examples/app

import 'package:drift/drift.dart';
import 'package:drift_sqflite/drift_sqflite.dart';
import 'package:drift_sqlite/drift_sqlite.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

DriftConnection executorWithSqflite() {
  return DriftConnection(
    dialect: SqliteDialect.new,
    openConnection: (_) async {
      final path = join(await getDatabasesPath(), 'app.db');
      final db = await openDatabase(path);

      return SqfliteSession(db);
    },
  );
}
