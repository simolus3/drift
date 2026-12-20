// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $KeyValuesTable extends KeyValues
    with ResultSet<KeyValue, $KeyValuesTable>
    implements GeneratedTable<KeyValue, $KeyValuesTable> {
  @override
  final String? alias;
  $KeyValuesTable([this.alias]);
  @override
  late final TableColumn<String> key = TableColumn<String>(
      name: 'key',
      sqlType: SqlType.text,
      requiredDuringInsert: true,
      constraints: () => [const ColumnNotNullConstraint()])
    ..owningResultSet = this;
  @override
  late final TableColumn<String> value = TableColumn<String>(
      name: 'value',
      sqlType: SqlType.text,
      requiredDuringInsert: true,
      constraints: () => [const ColumnNotNullConstraint()])
    ..owningResultSet = this;
  @override
  List<TableColumn> get columns => [key, value];
  @override
  String get entityName => $name;
  static const String $name = 'key_values';
  @override
  $KeyValuesTable asSelfType() => this;

  @override
  Set<TableColumn> get resolvedPrimaryKey => {key};
  @override
  KeyValue? Function(RawRow) createMapperFromPositions(
      DriftDialect dialect, List<ColumnPosition> positions) {
    final pos$key = positions[0].index;
    final type$0 = dialect.textType;
    final pos$value = positions[1].index;
    return (RawRow row) {
      // Not part of row if non-nullable column "key" is missing
      if (row[pos$key] == null) {
        return null;
      }
      return KeyValue(
        key: type$0.dartValue(row[pos$key]!),
        value: type$0.dartValue(row[pos$value]!),
      );
    };
  }

  @override
  $KeyValuesTable withAlias(String alias) {
    return $KeyValuesTable(alias);
  }

  @override
  List<TableConstraint> get tableConstraints => [
        TablePrimaryKeyConstraint([key]),
      ];
}

class KeyValue extends LegacyDataClass implements Insertable<KeyValue> {
  final String key;
  final String value;
  const KeyValue({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key, SqlType.text);
    map['value'] = Variable<String>(value, SqlType.text);
    return map;
  }

  KeyValuesCompanion toCompanion(bool nullToAbsent) {
    return KeyValuesCompanion(
      key: Value(key),
      value: Value(value),
    );
  }

  factory KeyValue.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return KeyValue(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  KeyValue copyWith({String? key, String? value}) => KeyValue(
        key: key ?? this.key,
        value: value ?? this.value,
      );
  KeyValue copyWithCompanion(KeyValuesCompanion data) {
    return KeyValue(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('KeyValue(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is KeyValue && other.key == this.key && other.value == this.value);
}

class KeyValuesCompanion extends UpdateCompanion<KeyValue> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const KeyValuesCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  KeyValuesCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  })  : key = Value(key),
        value = Value(value);
  static Insertable<KeyValue> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  KeyValuesCompanion copyWith(
      {Value<String>? key, Value<String>? value, Value<int>? rowid}) {
    return KeyValuesCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value, SqlType.text);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value, SqlType.text);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value, SqlType.int);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('KeyValuesCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract base class _$Database extends GeneratedDatabase {
  _$Database(super.implementation);
  $KeyValuesTable get keyValues => $KeyValuesTable();
  TableOrViewStatements<KeyValue, $KeyValuesTable> get keyValuesQueries =>
      this.keyValues.statements(this);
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
  static final DatabaseSchema _$schema = DatabaseSchema([
    $KeyValuesTable(),
  ]);
}
