// dart format width=80
// ignore_for_file: type=lint
import 'package:drift/drift.dart' as i0;
import 'package:modular/database.dart' as i1;
import 'package:modular/src/users.drift.dart' as i2;
import 'package:modular/src/user_queries.drift.dart' as i3;

base mixin $MyAccessorMixin on i0.DatabaseAccessor<i1.Database> {
  i2.Users get users => i2.Users();
  i0.TableOrViewStatements<i2.User, i2.Users> get usersQueries =>
      this.users.statements(this);
  i2.Follows get follows => i2.Follows();
  i0.TableOrViewStatements<i2.Follow, i2.Follows> get followsQueries =>
      this.follows.statements(this);
  i2.PopularUsers get popularUsers => i2.PopularUsers();
  i0.TableOrViewStatements<i2.PopularUser, i2.PopularUsers>
      get popularUsersQueries => this.popularUsers.statements(this);
  Future<int> addUser({required i0.Insertable<i2.User> user}) {
    var $arrayStartIndex = 0;
    final generateduser =
        $writeInsertable(this.users, user, startIndex: $arrayStartIndex);
    $arrayStartIndex += generateduser.variables.length;
    return customInsert(
      'INSERT INTO users ${generateduser.buffer}',
      variables: [...generateduser.variables],
      updates: {i2.Users()},
    );
  }

  i3.UserQueriesDrift get userQueriesDrift =>
      i3.UserQueriesDrift(attachedDatabase);
}
