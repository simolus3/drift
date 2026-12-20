import 'package:drift/drift.dart';
import 'package:drift_sqlite/drift_sqlite.dart';

part 'database.g.dart';

@DriftDatabase(include: {'src/tables.drift'})
final class MyDatabase extends _$MyDatabase {
  MyDatabase(super.e);

  @override
  int get schemaVersion => 1;
}
