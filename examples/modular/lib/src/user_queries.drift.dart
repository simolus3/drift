// dart format width=80
// ignore_for_file: type=lint
import 'package:drift/drift.dart' as i0;
import 'package:modular/src/users.drift.dart' as i1;

i0.OnCreateQuery get $drift0 =>
    i0.OnCreateQuery(i0.CustomComponent('UPDATE users SET id = id + 1'));

final class UserQueriesDrift extends i0.DatabaseAccessor {
  UserQueriesDrift(i0.GeneratedDatabase db) : super(db);
  i0.Selectable<i1.User> findUsers({FindUsers$predicate? predicate}) {
    var $arrayStartIndex = 0;
    final generatedpredicate = $write(
        predicate?.call(i1.Users()) ??
            const i0.Expression.customComponent(i0.CustomComponent('(TRUE)')),
        startIndex: $arrayStartIndex);
    $arrayStartIndex += generatedpredicate.variables.length;
    return customSelectMapped<i1.User>(
        query:
            'SELECT "_s:0".id, "_s:0".name, "_s:0".biography, "_s:0".preferences, "_s:0".profile_picture FROM users AS "_s:0" WHERE ${generatedpredicate.buffer}',
        variables: [...generatedpredicate.variables],
        readsFrom: {
          i1.Users(),
          ...generatedpredicate.watchedTables,
        },
        createMapper: (i0.RawResultSet _) {
          final map_0 = i1.Users().createMapperFromPositions(dialect, const [
            i0.ColumnPosition(0),
            i0.ColumnPosition(1),
            i0.ColumnPosition(2),
            i0.ColumnPosition(3),
            i0.ColumnPosition(4),
          ]);

          return (i0.RawRow row) => map_0(row)!;
        });
  }

  i0.Selectable<i1.PopularUser> findPopularUsers() {
    return customSelectMapped<i1.PopularUser>(
        query:
            'SELECT "_s:0".id, "_s:0".name, "_s:0".biography, "_s:0".preferences, "_s:0".profile_picture FROM popular_users AS "_s:0"',
        variables: [],
        readsFrom: {
          i1.Users(),
          i1.Follows(),
        },
        createMapper: (i0.RawResultSet _) {
          final map_0 =
              i1.PopularUsers().createMapperFromPositions(dialect, const [
            i0.ColumnPosition(0),
            i0.ColumnPosition(1),
            i0.ColumnPosition(2),
            i0.ColumnPosition(3),
            i0.ColumnPosition(4),
          ]);

          return (i0.RawRow row) => map_0(row)!;
        });
  }

  Future<int> follow(int var1, int var2) {
    return customInsert(
      'INSERT INTO follows VALUES (?1, ?2)',
      variables: [
        i0.Variable<int>(var1, i0.SqlType.int),
        i0.Variable<int>(var2, i0.SqlType.int)
      ],
      updates: {i1.Follows()},
    );
  }

  i1.Users get users => i1.Users();
  i1.PopularUsers get popularUsers => i1.PopularUsers();
  i1.Follows get follows => i1.Follows();
}

typedef FindUsers$predicate = i0.Expression<bool> Function(i1.Users users);
