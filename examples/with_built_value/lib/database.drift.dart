// dart format width=80
// ignore_for_file: type=lint
import 'package:drift/drift.dart' as i0;
import 'package:with_built_value/tables.drift.dart' as i1;
import 'package:drift_sqlite/drift_sqlite.dart' as i2;

abstract base class $Database extends i0.GeneratedDatabase {
  $Database(super.implementation);
  i1.Users get users => i1.Users();
  i0.TableOrViewStatements<i1.User, i1.Users> get usersQueries =>
      this.users.statements(this);
  @override
  Map<i0.KnownSqlDialect, Object> get dialectOptions => {
        i0.KnownSqlDialect.sqlite: const i2.SqliteOptions(
          strictTablesByDefault: true,
          storeDateTimesAsText: true,
          useBinaryJsonRepresentation: true,
        ),
      };
  @override
  i0.DatabaseSchema get schema => _$schema;
  static final i0.DatabaseSchema _$schema = i0.DatabaseSchema([
    i1.Users(),
  ]);
}
