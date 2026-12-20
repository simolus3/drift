import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift_sqlite/native.dart';
import 'package:drift_sqlite/drift_sqlite.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

part 'database.g.dart';

class KeyValues extends Table {
  TextColumn get key => text();
  TextColumn get value => text();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(tables: [KeyValues])
final class Database extends _$Database {
  Database({bool cachePreparedStatements = false})
      : super(_obtainExecutor(cachePreparedStatements));

  @override
  int get schemaVersion => 1;
}

const _uuid = Uuid();

DriftConnection _obtainExecutor(bool cachePreparedStatement) {
  final file =
      File(p.join(Directory.systemTemp.path, 'drift_benchmarks', _uuid.v4()));
  file.parent.createSync();
  return sqliteConnectionPool(
      file: file, preparedStatementCacheSize: cachePreparedStatement ? 16 : 0);
}
