// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $UsersTable extends Users
    with ResultSet<User, $UsersTable>
    implements GeneratedTable<User, $UsersTable> {
  @override
  final String? alias;
  $UsersTable([this.alias]);
  @override
  late final TableColumn<int> id = TableColumn<int>(
      name: 'id',
      sqlType: SqlType.int,
      requiredDuringInsert: false,
      constraints: () => [
            const ColumnPrimaryKeyConstraint(isAutoIncrementing: true),
            const ColumnNotNullConstraint()
          ])
    ..owningResultSet = this;
  @override
  late final TableColumn<String> name = TableColumn<String>(
      name: 'name',
      sqlType: SqlType.text,
      requiredDuringInsert: false,
      constraints: () => [
            const ColumnNotNullConstraint(),
            ColumnDefaultConstraint<String>(const Literal('name'))
          ])
    ..owningResultSet = this;
  @override
  late final TableColumn<DateTime> birthday = TableColumn<DateTime>(
      name: 'birthday',
      sqlType: SqlType.dateTime,
      requiredDuringInsert: false,
      constraints: () => [
            ColumnCheckConstraint(ComparableExpr(birthday)
                .isGreaterThan(Literal(DateTime.utc(1900))))
          ])
    ..owningResultSet = this;
  @override
  late final TableColumn<int> nextUser = TableColumn<int>(
      name: 'next_user',
      sqlType: SqlType.int,
      requiredDuringInsert: false,
      constraints: () => [
            const ColumnForeignKeyConstraint(
              otherTableName: 'users',
              otherColumnName: 'id',
            )
          ])
    ..owningResultSet = this;
  @override
  List<TableColumn> get columns => [id, name, birthday, nextUser];
  @override
  String get entityName => $name;
  static const String $name = 'users';
  @override
  $UsersTable asSelfType() => this;

  @override
  Set<TableColumn> get resolvedPrimaryKey => {id};
  @override
  User? Function(RawRow) createMapperFromPositions(
      DriftDialect dialect, List<ColumnPosition> positions) {
    final pos$id = positions[0].index;
    final type$0 = dialect.intType;
    final pos$name = positions[1].index;
    final type$1 = dialect.textType;
    final pos$birthday = positions[2].index;
    final type$2 = dialect.dateTimeType;
    final pos$nextUser = positions[3].index;
    return (RawRow row) {
      // Not part of row if non-nullable column "id" is missing
      if (row[pos$id] == null) {
        return null;
      }
      return User(
        id: type$0.dartValue(row[pos$id]!),
        name: type$1.dartValue(row[pos$name]!),
        birthday: type$2.nullableDartValue(row[pos$birthday]),
        nextUser: type$0.nullableDartValue(row[pos$nextUser]),
      );
    };
  }

  @override
  $UsersTable withAlias(String alias) {
    return $UsersTable(alias);
  }

  @override
  List<TableConstraint> get tableConstraints => [
        TableUniqueKeyConstraint([name, birthday]),
      ];
}

class User extends LegacyDataClass implements Insertable<User> {
  final int id;
  final String name;
  final DateTime? birthday;
  final int? nextUser;
  const User(
      {required this.id, required this.name, this.birthday, this.nextUser});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id, SqlType.int);
    map['name'] = Variable<String>(name, SqlType.text);
    if (!nullToAbsent || birthday != null) {
      map['birthday'] = Variable<DateTime>(birthday, SqlType.dateTime);
    }
    if (!nullToAbsent || nextUser != null) {
      map['next_user'] = Variable<int>(nextUser, SqlType.int);
    }
    return map;
  }

  UsersCompanion toCompanion(bool nullToAbsent) {
    return UsersCompanion(
      id: Value(id),
      name: Value(name),
      birthday: birthday == null && nullToAbsent
          ? const Value.absent()
          : Value(birthday),
      nextUser: nextUser == null && nullToAbsent
          ? const Value.absent()
          : Value(nextUser),
    );
  }

  factory User.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return User(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      birthday: serializer.fromJson<DateTime?>(json['birthday']),
      nextUser: serializer.fromJson<int?>(json['nextUser']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'birthday': serializer.toJson<DateTime?>(birthday),
      'nextUser': serializer.toJson<int?>(nextUser),
    };
  }

  User copyWith(
          {int? id,
          String? name,
          Value<DateTime?> birthday = const Value.absent(),
          Value<int?> nextUser = const Value.absent()}) =>
      User(
        id: id ?? this.id,
        name: name ?? this.name,
        birthday: birthday.present ? birthday.value : this.birthday,
        nextUser: nextUser.present ? nextUser.value : this.nextUser,
      );
  User copyWithCompanion(UsersCompanion data) {
    return User(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      birthday: data.birthday.present ? data.birthday.value : this.birthday,
      nextUser: data.nextUser.present ? data.nextUser.value : this.nextUser,
    );
  }

  @override
  String toString() {
    return (StringBuffer('User(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('birthday: $birthday, ')
          ..write('nextUser: $nextUser')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, birthday, nextUser);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is User &&
          other.id == this.id &&
          other.name == this.name &&
          other.birthday == this.birthday &&
          other.nextUser == this.nextUser);
}

class UsersCompanion extends UpdateCompanion<User> {
  final Value<int> id;
  final Value<String> name;
  final Value<DateTime?> birthday;
  final Value<int?> nextUser;
  const UsersCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.birthday = const Value.absent(),
    this.nextUser = const Value.absent(),
  });
  UsersCompanion.insert({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.birthday = const Value.absent(),
    this.nextUser = const Value.absent(),
  });
  static Insertable<User> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<DateTime>? birthday,
    Expression<int>? nextUser,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (birthday != null) 'birthday': birthday,
      if (nextUser != null) 'next_user': nextUser,
    });
  }

  UsersCompanion copyWith(
      {Value<int>? id,
      Value<String>? name,
      Value<DateTime?>? birthday,
      Value<int?>? nextUser}) {
    return UsersCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      birthday: birthday ?? this.birthday,
      nextUser: nextUser ?? this.nextUser,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value, SqlType.int);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value, SqlType.text);
    }
    if (birthday.present) {
      map['birthday'] = Variable<DateTime>(birthday.value, SqlType.dateTime);
    }
    if (nextUser.present) {
      map['next_user'] = Variable<int>(nextUser.value, SqlType.int);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('UsersCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('birthday: $birthday, ')
          ..write('nextUser: $nextUser')
          ..write(')'))
        .toString();
  }
}

class Groups extends Table
    with ResultSet<Group, Groups>
    implements GeneratedTable<Group, Groups> {
  @override
  final String? alias;
  Groups([this.alias]);
  late final TableColumn<int> id = TableColumn<int>(
      name: 'id',
      sqlType: SqlType.int,
      requiredDuringInsert: false,
      constraints: () => [ColumnConstraint.customSql('NOT NULL')])
    ..owningResultSet = this;
  late final TableColumn<String> title = TableColumn<String>(
      name: 'title',
      sqlType: SqlType.text,
      requiredDuringInsert: true,
      constraints: () => [ColumnConstraint.customSql('NOT NULL')])
    ..owningResultSet = this;
  late final TableColumn<bool> deleted = TableColumn<bool>(
      name: 'deleted',
      sqlType: SqlType.bool,
      requiredDuringInsert: false,
      constraints: () => [ColumnConstraint.customSql('NULL DEFAULT FALSE')])
    ..owningResultSet = this;
  late final TableColumn<int> owner = TableColumn<int>(
      name: 'owner',
      sqlType: SqlType.int,
      requiredDuringInsert: true,
      constraints: () =>
          [ColumnConstraint.customSql('NOT NULL REFERENCES users(id)')])
    ..owningResultSet = this;
  @override
  List<TableColumn> get columns => [id, title, deleted, owner];
  @override
  String get entityName => $name;
  static const String $name = 'groups';
  @override
  Groups asSelfType() => this;

  @override
  Set<TableColumn> get resolvedPrimaryKey => {id};
  @override
  Group? Function(RawRow) createMapperFromPositions(
      DriftDialect dialect, List<ColumnPosition> positions) {
    final pos$id = positions[0].index;
    final type$0 = dialect.intType;
    final pos$title = positions[1].index;
    final type$1 = dialect.textType;
    final pos$deleted = positions[2].index;
    final type$2 = dialect.boolType;
    final pos$owner = positions[3].index;
    return (RawRow row) {
      // Not part of row if non-nullable column "id" is missing
      if (row[pos$id] == null) {
        return null;
      }
      return Group(
        id: type$0.dartValue(row[pos$id]!),
        title: type$1.dartValue(row[pos$title]!),
        deleted: type$2.nullableDartValue(row[pos$deleted]),
        owner: type$0.dartValue(row[pos$owner]!),
      );
    };
  }

  @override
  Groups withAlias(String alias) {
    return Groups(alias);
  }

  @override
  List<String> get customConstraints => const ['PRIMARY KEY (id)'];
  @override
  List<TableConstraint> get tableConstraints => [];
}

class Group extends LegacyDataClass implements Insertable<Group> {
  final int id;
  final String title;
  final bool? deleted;
  final int owner;
  const Group(
      {required this.id,
      required this.title,
      this.deleted,
      required this.owner});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id, SqlType.int);
    map['title'] = Variable<String>(title, SqlType.text);
    if (!nullToAbsent || deleted != null) {
      map['deleted'] = Variable<bool>(deleted, SqlType.bool);
    }
    map['owner'] = Variable<int>(owner, SqlType.int);
    return map;
  }

  GroupsCompanion toCompanion(bool nullToAbsent) {
    return GroupsCompanion(
      id: Value(id),
      title: Value(title),
      deleted: deleted == null && nullToAbsent
          ? const Value.absent()
          : Value(deleted),
      owner: Value(owner),
    );
  }

  factory Group.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Group(
      id: serializer.fromJson<int>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      deleted: serializer.fromJson<bool?>(json['deleted']),
      owner: serializer.fromJson<int>(json['owner']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'title': serializer.toJson<String>(title),
      'deleted': serializer.toJson<bool?>(deleted),
      'owner': serializer.toJson<int>(owner),
    };
  }

  Group copyWith(
          {int? id,
          String? title,
          Value<bool?> deleted = const Value.absent(),
          int? owner}) =>
      Group(
        id: id ?? this.id,
        title: title ?? this.title,
        deleted: deleted.present ? deleted.value : this.deleted,
        owner: owner ?? this.owner,
      );
  Group copyWithCompanion(GroupsCompanion data) {
    return Group(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      owner: data.owner.present ? data.owner.value : this.owner,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Group(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('deleted: $deleted, ')
          ..write('owner: $owner')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, title, deleted, owner);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Group &&
          other.id == this.id &&
          other.title == this.title &&
          other.deleted == this.deleted &&
          other.owner == this.owner);
}

class GroupsCompanion extends UpdateCompanion<Group> {
  final Value<int> id;
  final Value<String> title;
  final Value<bool?> deleted;
  final Value<int> owner;
  const GroupsCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.deleted = const Value.absent(),
    this.owner = const Value.absent(),
  });
  GroupsCompanion.insert({
    this.id = const Value.absent(),
    required String title,
    this.deleted = const Value.absent(),
    required int owner,
  })  : title = Value(title),
        owner = Value(owner);
  static Insertable<Group> custom({
    Expression<int>? id,
    Expression<String>? title,
    Expression<bool>? deleted,
    Expression<int>? owner,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (deleted != null) 'deleted': deleted,
      if (owner != null) 'owner': owner,
    });
  }

  GroupsCompanion copyWith(
      {Value<int>? id,
      Value<String>? title,
      Value<bool?>? deleted,
      Value<int>? owner}) {
    return GroupsCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      deleted: deleted ?? this.deleted,
      owner: owner ?? this.owner,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value, SqlType.int);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value, SqlType.text);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value, SqlType.bool);
    }
    if (owner.present) {
      map['owner'] = Variable<int>(owner.value, SqlType.int);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('GroupsCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('deleted: $deleted, ')
          ..write('owner: $owner')
          ..write(')'))
        .toString();
  }
}

class Notes extends Table
    with ResultSet<Note, Notes>
    implements GeneratedTable<Note, Notes>, VirtualTableInfo<Note, Notes> {
  @override
  final String? alias;
  Notes([this.alias]);
  late final TableColumn<String> title = TableColumn<String>(
      name: 'title',
      sqlType: SqlType.text,
      requiredDuringInsert: true,
      constraints: () => [const ColumnNotNullConstraint()])
    ..owningResultSet = this;
  late final TableColumn<String> content = TableColumn<String>(
      name: 'content',
      sqlType: SqlType.text,
      requiredDuringInsert: true,
      constraints: () => [const ColumnNotNullConstraint()])
    ..owningResultSet = this;
  late final TableColumn<String> searchTerms = TableColumn<String>(
      name: 'search_terms',
      sqlType: SqlType.text,
      requiredDuringInsert: true,
      constraints: () => [const ColumnNotNullConstraint()])
    ..owningResultSet = this;
  @override
  List<TableColumn> get columns => [title, content, searchTerms];
  @override
  String get entityName => $name;
  static const String $name = 'notes';
  @override
  Notes asSelfType() => this;

  @override
  Set<TableColumn> get resolvedPrimaryKey => const {};
  @override
  Note? Function(RawRow) createMapperFromPositions(
      DriftDialect dialect, List<ColumnPosition> positions) {
    final pos$title = positions[0].index;
    final type$0 = dialect.textType;
    final pos$content = positions[1].index;
    final pos$searchTerms = positions[2].index;
    return (RawRow row) {
      // Not part of row if non-nullable column "title" is missing
      if (row[pos$title] == null) {
        return null;
      }
      return Note(
        title: type$0.dartValue(row[pos$title]!),
        content: type$0.dartValue(row[pos$content]!),
        searchTerms: type$0.dartValue(row[pos$searchTerms]!),
      );
    };
  }

  @override
  Notes withAlias(String alias) {
    return Notes(alias);
  }

  @override
  List<TableConstraint> get tableConstraints => [];
  @override
  String get moduleAndArgs =>
      'fts5(title, content, search_terms, tokenize = "unicode61 tokenchars \'.\'")';
}

class Note extends LegacyDataClass implements Insertable<Note> {
  final String title;
  final String content;
  final String searchTerms;
  const Note(
      {required this.title, required this.content, required this.searchTerms});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['title'] = Variable<String>(title, SqlType.text);
    map['content'] = Variable<String>(content, SqlType.text);
    map['search_terms'] = Variable<String>(searchTerms, SqlType.text);
    return map;
  }

  NotesCompanion toCompanion(bool nullToAbsent) {
    return NotesCompanion(
      title: Value(title),
      content: Value(content),
      searchTerms: Value(searchTerms),
    );
  }

  factory Note.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Note(
      title: serializer.fromJson<String>(json['title']),
      content: serializer.fromJson<String>(json['content']),
      searchTerms: serializer.fromJson<String>(json['search_terms']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'title': serializer.toJson<String>(title),
      'content': serializer.toJson<String>(content),
      'search_terms': serializer.toJson<String>(searchTerms),
    };
  }

  Note copyWith({String? title, String? content, String? searchTerms}) => Note(
        title: title ?? this.title,
        content: content ?? this.content,
        searchTerms: searchTerms ?? this.searchTerms,
      );
  Note copyWithCompanion(NotesCompanion data) {
    return Note(
      title: data.title.present ? data.title.value : this.title,
      content: data.content.present ? data.content.value : this.content,
      searchTerms:
          data.searchTerms.present ? data.searchTerms.value : this.searchTerms,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Note(')
          ..write('title: $title, ')
          ..write('content: $content, ')
          ..write('searchTerms: $searchTerms')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(title, content, searchTerms);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Note &&
          other.title == this.title &&
          other.content == this.content &&
          other.searchTerms == this.searchTerms);
}

class NotesCompanion extends UpdateCompanion<Note> {
  final Value<String> title;
  final Value<String> content;
  final Value<String> searchTerms;
  final Value<int> rowid;
  const NotesCompanion({
    this.title = const Value.absent(),
    this.content = const Value.absent(),
    this.searchTerms = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  NotesCompanion.insert({
    required String title,
    required String content,
    required String searchTerms,
    this.rowid = const Value.absent(),
  })  : title = Value(title),
        content = Value(content),
        searchTerms = Value(searchTerms);
  static Insertable<Note> custom({
    Expression<String>? title,
    Expression<String>? content,
    Expression<String>? searchTerms,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (title != null) 'title': title,
      if (content != null) 'content': content,
      if (searchTerms != null) 'search_terms': searchTerms,
      if (rowid != null) 'rowid': rowid,
    });
  }

  NotesCompanion copyWith(
      {Value<String>? title,
      Value<String>? content,
      Value<String>? searchTerms,
      Value<int>? rowid}) {
    return NotesCompanion(
      title: title ?? this.title,
      content: content ?? this.content,
      searchTerms: searchTerms ?? this.searchTerms,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (title.present) {
      map['title'] = Variable<String>(title.value, SqlType.text);
    }
    if (content.present) {
      map['content'] = Variable<String>(content.value, SqlType.text);
    }
    if (searchTerms.present) {
      map['search_terms'] = Variable<String>(searchTerms.value, SqlType.text);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value, SqlType.int);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('NotesCompanion(')
          ..write('title: $title, ')
          ..write('content: $content, ')
          ..write('searchTerms: $searchTerms, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class GroupCountData extends LegacyDataClass {
  final int id;
  final String name;
  final String? birthday;
  final int? nextUser;
  final int groupCount;
  const GroupCountData(
      {required this.id,
      required this.name,
      this.birthday,
      this.nextUser,
      required this.groupCount});
  factory GroupCountData.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return GroupCountData(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      birthday: serializer.fromJson<String?>(json['birthday']),
      nextUser: serializer.fromJson<int?>(json['next_user']),
      groupCount: serializer.fromJson<int>(json['group_count']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'birthday': serializer.toJson<String?>(birthday),
      'next_user': serializer.toJson<int?>(nextUser),
      'group_count': serializer.toJson<int>(groupCount),
    };
  }

  GroupCountData copyWith(
          {int? id,
          String? name,
          Value<String?> birthday = const Value.absent(),
          Value<int?> nextUser = const Value.absent(),
          int? groupCount}) =>
      GroupCountData(
        id: id ?? this.id,
        name: name ?? this.name,
        birthday: birthday.present ? birthday.value : this.birthday,
        nextUser: nextUser.present ? nextUser.value : this.nextUser,
        groupCount: groupCount ?? this.groupCount,
      );
  @override
  String toString() {
    return (StringBuffer('GroupCountData(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('birthday: $birthday, ')
          ..write('nextUser: $nextUser, ')
          ..write('groupCount: $groupCount')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, birthday, nextUser, groupCount);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GroupCountData &&
          other.id == this.id &&
          other.name == this.name &&
          other.birthday == this.birthday &&
          other.nextUser == this.nextUser &&
          other.groupCount == this.groupCount);
}

class GroupCount
    with ResultSet<GroupCountData, GroupCount>
    implements GeneratedView<GroupCountData, GroupCount> {
  @override
  final String? alias;
  GroupCount([this.alias]);
  @override
  List<SchemaColumn> get columns => [id, name, birthday, nextUser, groupCount];
  @override
  String get entityName => 'group_count';
  @override
  CustomComponent? get sqlDefinition => CustomComponent(
      'CREATE VIEW group_count AS SELECT users.*, (SELECT COUNT(*) FROM "groups" WHERE owner = users.id) AS group_count FROM users');
  @override
  GroupCount asSelfType() => this;

  @override
  GroupCountData? Function(RawRow) createMapperFromPositions(
      DriftDialect dialect, List<ColumnPosition> positions) {
    final pos$id = positions[0].index;
    final type$0 = dialect.intType;
    final pos$name = positions[1].index;
    final type$1 = dialect.textType;
    final pos$birthday = positions[2].index;
    final pos$nextUser = positions[3].index;
    final pos$groupCount = positions[4].index;
    return (RawRow row) {
      // Not part of row if non-nullable column "id" is missing
      if (row[pos$id] == null) {
        return null;
      }
      return GroupCountData(
        id: type$0.dartValue(row[pos$id]!),
        name: type$1.dartValue(row[pos$name]!),
        birthday: type$1.nullableDartValue(row[pos$birthday]),
        nextUser: type$0.nullableDartValue(row[pos$nextUser]),
        groupCount: type$0.dartValue(row[pos$groupCount]!),
      );
    };
  }

  late final ViewColumn<int> id =
      ViewColumn<int>.forDriftFile(name: 'id', sqlType: SqlType.int)
        ..owningResultSet = this;
  late final ViewColumn<String> name =
      ViewColumn<String>.forDriftFile(name: 'name', sqlType: SqlType.text)
        ..owningResultSet = this;
  late final ViewColumn<String> birthday =
      ViewColumn<String>.forDriftFile(name: 'birthday', sqlType: SqlType.text)
        ..owningResultSet = this;
  late final ViewColumn<int> nextUser =
      ViewColumn<int>.forDriftFile(name: 'next_user', sqlType: SqlType.int)
        ..owningResultSet = this;
  late final ViewColumn<int> groupCount =
      ViewColumn<int>.forDriftFile(name: 'group_count', sqlType: SqlType.int)
        ..owningResultSet = this;
  @override
  GroupCount withAlias(String alias) {
    return GroupCount(alias);
  }

  @override
  SelectStatement? get query => null;
  @override
  Set<String> get readsFrom => const {'users', 'groups'};
}

abstract base class _$Database extends GeneratedDatabase {
  _$Database(super.implementation);
  $UsersTable get users => $UsersTable();
  Groups get groups => Groups();
  Notes get notes => Notes();
  GroupCount get groupCount => GroupCount();
  Index get userName => _$userName;
  TableOrViewStatements<User, $UsersTable> get usersQueries =>
      this.users.statements(this);
  TableOrViewStatements<Group, Groups> get groupsQueries =>
      this.groups.statements(this);
  TableOrViewStatements<Note, Notes> get notesQueries =>
      this.notes.statements(this);
  TableOrViewStatements<GroupCountData, GroupCount> get groupCountQueries =>
      this.groupCount.statements(this);
  @override
  Map<KnownSqlDialect, Object> get dialectOptions => {
        KnownSqlDialect.sqlite: const SqliteOptions(
          strictTablesByDefault: true,
          storeDateTimesAsText: true,
          useBinaryJsonRepresentation: true,
        ),
      };
  @override
  DatabaseSchema get schema => _$schema;
  static final _$userName = Index(
      'user_name', CustomComponent('CREATE INDEX user_name ON users (name)'));
  static final DatabaseSchema _$schema = DatabaseSchema([
    $UsersTable(),
    Groups(),
    Notes(),
    GroupCount(),
    _$userName,
  ]);
}
