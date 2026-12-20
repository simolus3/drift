import 'package:built_value/built_value.dart';
import 'package:drift_sqlite/drift_sqlite.dart';
import 'package:drift/drift.dart';
import 'package:sqlite3/sqlite3.dart';

import 'database.drift.dart';
import 'tables.drift.dart';

part 'database.g.dart';

abstract class Foo implements Built<Foo, FooBuilder> {
  User get driftGeneratedField;

  Foo._();

  factory Foo([void Function(FooBuilder) updates]) = _$Foo;
}

@DriftDatabase(include: {'tables.drift'})
final class Database extends $Database {
  Database() : super(SqliteConnection.inMemory(sqlite3));

  @override
  int get schemaVersion => 1;
}
