// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class Entries extends Table
    with ResultSet<Entry, Entries>
    implements GeneratedTable<Entry, Entries> {
  @override
  final String? alias;
  Entries([this.alias]);
  late final TableColumn<int> id = TableColumn<int>(
      name: 'id',
      sqlType: SqlType.int,
      requiredDuringInsert: false,
      constraints: () => [ColumnConstraint.customSql('PRIMARY KEY')])
    ..owningResultSet = this;
  late final TableColumn<String> value = TableColumn<String>(
      name: 'text',
      sqlType: SqlType.text,
      requiredDuringInsert: true,
      constraints: () => [ColumnConstraint.customSql('NOT NULL')])
    ..owningResultSet = this;
  @override
  List<TableColumn> get columns => [id, value];
  @override
  String get entityName => $name;
  static const String $name = 'entries';
  @override
  Entries asSelfType() => this;

  @override
  Set<TableColumn> get resolvedPrimaryKey => {id};
  @override
  Entry? Function(RawRow) createMapperFromPositions(
      DriftDialect dialect, List<ColumnPosition> positions) {
    final pos$id = positions[0].index;
    final type$0 = dialect.intType;
    final pos$value = positions[1].index;
    final type$1 = dialect.textType;
    return (RawRow row) {
      // Not part of row if non-nullable column "id" is missing
      if (row[pos$id] == null) {
        return null;
      }
      return Entry(
        id: type$0.dartValue(row[pos$id]!),
        value: type$1.dartValue(row[pos$value]!),
      );
    };
  }

  @override
  Entries withAlias(String alias) {
    return Entries(alias);
  }

  @override
  List<TableConstraint> get tableConstraints => [];
}

class Entry extends LegacyDataClass implements Insertable<Entry> {
  final int id;
  final String value;
  const Entry({required this.id, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id, SqlType.int);
    map['text'] = Variable<String>(value, SqlType.text);
    return map;
  }

  EntriesCompanion toCompanion(bool nullToAbsent) {
    return EntriesCompanion(
      id: Value(id),
      value: Value(value),
    );
  }

  factory Entry.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Entry(
      id: serializer.fromJson<int>(json['id']),
      value: serializer.fromJson<String>(json['text']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'text': serializer.toJson<String>(value),
    };
  }

  Entry copyWith({int? id, String? value}) => Entry(
        id: id ?? this.id,
        value: value ?? this.value,
      );
  Entry copyWithCompanion(EntriesCompanion data) {
    return Entry(
      id: data.id.present ? data.id.value : this.id,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Entry(')
          ..write('id: $id, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Entry && other.id == this.id && other.value == this.value);
}

class EntriesCompanion extends UpdateCompanion<Entry> {
  final Value<int> id;
  final Value<String> value;
  const EntriesCompanion({
    this.id = const Value.absent(),
    this.value = const Value.absent(),
  });
  EntriesCompanion.insert({
    this.id = const Value.absent(),
    required String value,
  }) : value = Value(value);
  static Insertable<Entry> custom({
    Expression<int>? id,
    Expression<String>? value,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (value != null) 'text': value,
    });
  }

  EntriesCompanion copyWith({Value<int>? id, Value<String>? value}) {
    return EntriesCompanion(
      id: id ?? this.id,
      value: value ?? this.value,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value, SqlType.int);
    }
    if (value.present) {
      map['text'] = Variable<String>(value.value, SqlType.text);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('EntriesCompanion(')
          ..write('id: $id, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }
}

abstract base class _$MyDatabase extends GeneratedDatabase {
  _$MyDatabase(super.implementation);
  Entries get entries => Entries();
  TableOrViewStatements<Entry, Entries> get entriesQueries =>
      this.entries.statements(this);
  @override
  Map<KnownSqlDialect, Object> get dialectOptions => {
        KnownSqlDialect.sqlite: const SqliteOptions(
          strictTablesByDefault: true,
          storeDateTimesAsText: true,
          useBinaryJsonRepresentation: true,
        ),
      };
  Selectable<Entry> allEntries() {
    return customSelectMapped<Entry>(
        query: 'SELECT "_s:0".id, "_s:0".text FROM entries AS "_s:0"',
        variables: [],
        readsFrom: {
          Entries(),
        },
        createMapper: (RawResultSet _) {
          final map_0 = Entries().createMapperFromPositions(dialect, const [
            ColumnPosition(0),
            ColumnPosition(1),
          ]);

          return (RawRow row) => map_0(row)!;
        });
  }

  Future<int> addEntry(String var1) {
    return customInsert(
      'INSERT INTO entries (text) VALUES (?1)',
      variables: [Variable<String>(var1, SqlType.text)],
      updates: {Entries()},
    );
  }

  Future<int> clearEntries() {
    return customUpdate(
      'DELETE FROM entries',
      variables: [],
      updates: {Entries()},
      updateKind: UpdateKind.delete,
    );
  }

  @override
  DatabaseSchema get schema => _$schema;
  static final DatabaseSchema _$schema = DatabaseSchema([
    Entries(),
  ]);
}
