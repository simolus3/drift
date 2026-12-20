// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $NotesTable extends Notes
    with ResultSet<Note, $NotesTable>
    implements GeneratedTable<Note, $NotesTable> {
  @override
  final String? alias;
  $NotesTable([this.alias]);
  @override
  late final TableColumn<int> id = TableColumn<int>(
    name: 'id',
    sqlType: SqlType.int,
    requiredDuringInsert: false,
    constraints: () => [
      const ColumnPrimaryKeyConstraint(isAutoIncrementing: true),
      const ColumnNotNullConstraint(),
    ],
  )..owningResultSet = this;
  @override
  late final TableColumn<String> content = TableColumn<String>(
    name: 'content',
    sqlType: SqlType.text,
    requiredDuringInsert: true,
    constraints: () => [const ColumnNotNullConstraint()],
  )..owningResultSet = this;
  @override
  List<TableColumn> get columns => [id, content];
  @override
  String get entityName => $name;
  static const String $name = 'notes';
  @override
  $NotesTable asSelfType() => this;

  @override
  Set<TableColumn> get resolvedPrimaryKey => {id};
  @override
  Note? Function(RawRow) createMapperFromPositions(
    DriftDialect dialect,
    List<ColumnPosition> positions,
  ) {
    final pos$id = positions[0].index;
    final type$0 = dialect.intType;
    final pos$content = positions[1].index;
    final type$1 = dialect.textType;
    return (RawRow row) {
      // Not part of row if non-nullable column "id" is missing
      if (row[pos$id] == null) {
        return null;
      }
      return Note(
        id: type$0.dartValue(row[pos$id]!),
        content: type$1.dartValue(row[pos$content]!),
      );
    };
  }

  @override
  $NotesTable withAlias(String alias) {
    return $NotesTable(alias);
  }

  @override
  List<TableConstraint> get tableConstraints => [];
}

class Note extends LegacyDataClass implements Insertable<Note> {
  final int id;
  final String content;
  const Note({required this.id, required this.content});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id, SqlType.int);
    map['content'] = Variable<String>(content, SqlType.text);
    return map;
  }

  NotesCompanion toCompanion(bool nullToAbsent) {
    return NotesCompanion(id: Value(id), content: Value(content));
  }

  factory Note.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Note(
      id: serializer.fromJson<int>(json['id']),
      content: serializer.fromJson<String>(json['content']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'content': serializer.toJson<String>(content),
    };
  }

  Note copyWith({int? id, String? content}) =>
      Note(id: id ?? this.id, content: content ?? this.content);
  Note copyWithCompanion(NotesCompanion data) {
    return Note(
      id: data.id.present ? data.id.value : this.id,
      content: data.content.present ? data.content.value : this.content,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Note(')
          ..write('id: $id, ')
          ..write('content: $content')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, content);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Note && other.id == this.id && other.content == this.content);
}

class NotesCompanion extends UpdateCompanion<Note> {
  final Value<int> id;
  final Value<String> content;
  const NotesCompanion({
    this.id = const Value.absent(),
    this.content = const Value.absent(),
  });
  NotesCompanion.insert({
    this.id = const Value.absent(),
    required String content,
  }) : content = Value(content);
  static Insertable<Note> custom({
    Expression<int>? id,
    Expression<String>? content,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (content != null) 'content': content,
    });
  }

  NotesCompanion copyWith({Value<int>? id, Value<String>? content}) {
    return NotesCompanion(id: id ?? this.id, content: content ?? this.content);
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value, SqlType.int);
    }
    if (content.present) {
      map['content'] = Variable<String>(content.value, SqlType.text);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('NotesCompanion(')
          ..write('id: $id, ')
          ..write('content: $content')
          ..write(')'))
        .toString();
  }
}

abstract base class _$MyEncryptedDatabase extends GeneratedDatabase {
  _$MyEncryptedDatabase(super.implementation);
  $NotesTable get notes => $NotesTable();
  TableOrViewStatements<Note, $NotesTable> get notesQueries =>
      this.notes.statements(this);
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
  static final DatabaseSchema _$schema = DatabaseSchema([$NotesTable()]);
}
