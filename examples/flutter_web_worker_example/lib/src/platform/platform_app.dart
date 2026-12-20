import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift_sqlite/drift_sqlite.dart';
import 'package:drift_sqlite/native.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';

class PlatformInterface {
  static DriftConnection createDatabaseConnection(String databaseName) {
    return DriftConnection.delayed(
      dialect: SqliteDialect.new,
      () async {
        final dbFolder = await getApplicationDocumentsDirectory();
        final file = File(join(dbFolder.path, '$databaseName.sqlite'));
        return sqliteConnectionPool(file: file);
      },
    );
  }
}
