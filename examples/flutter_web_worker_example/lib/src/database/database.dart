import 'package:drift/drift.dart';
import 'package:drift_sqlite/drift_sqlite.dart';

part 'database.g.dart';

@DriftDatabase(include: {'tables.drift'})
final class MyDatabase extends _$MyDatabase {
  MyDatabase(super.executor);

  @override
  int get schemaVersion => 1;
}
