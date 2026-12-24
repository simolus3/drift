// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'regress_613_test.dart';

// ignore_for_file: type=lint
class $NullableFlagsTable extends NullableFlags
    with TableInfo<$NullableFlagsTable, NullableFlag> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $NullableFlagsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _nullToAbsentMeta = const VerificationMeta(
    'nullToAbsent',
  );
  @override
  late final GeneratedColumn<bool> nullToAbsent = GeneratedColumn<bool>(
    'null_to_absent',
    aliasedName,
    true,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintsDependsOnDialect({
      SqlDialect.sqlite: 'CHECK ("null_to_absent" IN (0, 1))',
      SqlDialect.postgres: '',
    }),
  );
  @override
  List<GeneratedColumn> get $columns => [nullToAbsent];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'nullable_flags';
  @override
  VerificationContext validateIntegrity(
    Insertable<NullableFlag> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('null_to_absent')) {
      context.handle(
        _nullToAbsentMeta,
        nullToAbsent.isAcceptableOrUnknown(
          data['null_to_absent']!,
          _nullToAbsentMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => const {};
  @override
  NullableFlag map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return NullableFlag(
      nullToAbsent: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}null_to_absent'],
      ),
    );
  }

  @override
  $NullableFlagsTable createAlias(String alias) {
    return $NullableFlagsTable(attachedDatabase, alias);
  }
}

class NullableFlag extends DataClass implements Insertable<NullableFlag> {
  final bool? nullToAbsent;
  const NullableFlag({this.nullToAbsent});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (!nullToAbsent || this.nullToAbsent != null) {
      map['null_to_absent'] = Variable<bool>(this.nullToAbsent);
    }
    return map;
  }

  NullableFlagsCompanion toCompanion(bool nullToAbsent) {
    return NullableFlagsCompanion(
      nullToAbsent: this.nullToAbsent == null && nullToAbsent
          ? const Value.absent()
          : Value(this.nullToAbsent),
    );
  }

  factory NullableFlag.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return NullableFlag(
      nullToAbsent: serializer.fromJson<bool?>(json['nullToAbsent']),
    );
  }
  factory NullableFlag.fromJsonString(
    String encodedJson, {
    ValueSerializer? serializer,
  }) => NullableFlag.fromJson(
    DataClass.parseJson(encodedJson) as Map<String, dynamic>,
    serializer: serializer,
  );
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'nullToAbsent': serializer.toJson<bool?>(nullToAbsent),
    };
  }

  NullableFlag copyWith({Value<bool?> nullToAbsent = const Value.absent()}) =>
      NullableFlag(
        nullToAbsent: nullToAbsent.present
            ? nullToAbsent.value
            : this.nullToAbsent,
      );
  NullableFlag copyWithCompanion(NullableFlagsCompanion data) {
    return NullableFlag(
      nullToAbsent: data.nullToAbsent.present
          ? data.nullToAbsent.value
          : this.nullToAbsent,
    );
  }

  @override
  String toString() {
    return (StringBuffer('NullableFlag(')
          ..write('nullToAbsent: $nullToAbsent')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => nullToAbsent.hashCode;
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is NullableFlag && other.nullToAbsent == this.nullToAbsent);
}

class NullableFlagsCompanion extends UpdateCompanion<NullableFlag> {
  final Value<bool?> nullToAbsent;
  final Value<int> rowid;
  const NullableFlagsCompanion({
    this.nullToAbsent = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  NullableFlagsCompanion.insert({
    this.nullToAbsent = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  static Insertable<NullableFlag> custom({
    Expression<bool>? nullToAbsent,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (nullToAbsent != null) 'null_to_absent': nullToAbsent,
      if (rowid != null) 'rowid': rowid,
    });
  }

  NullableFlagsCompanion copyWith({
    Value<bool?>? nullToAbsent,
    Value<int>? rowid,
  }) {
    return NullableFlagsCompanion(
      nullToAbsent: nullToAbsent ?? this.nullToAbsent,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (this.nullToAbsent.present) {
      map['null_to_absent'] = Variable<bool>(this.nullToAbsent.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('NullableFlagsCompanion(')
          ..write('nullToAbsent: $nullToAbsent, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $RequiredFlagsTable extends RequiredFlags
    with TableInfo<$RequiredFlagsTable, RequiredFlag> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RequiredFlagsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _nullToAbsentMeta = const VerificationMeta(
    'nullToAbsent',
  );
  @override
  late final GeneratedColumn<bool> nullToAbsent = GeneratedColumn<bool>(
    'null_to_absent',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintsDependsOnDialect({
      SqlDialect.sqlite: 'CHECK ("null_to_absent" IN (0, 1))',
      SqlDialect.postgres: '',
    }),
  );
  @override
  List<GeneratedColumn> get $columns => [nullToAbsent];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'required_flags';
  @override
  VerificationContext validateIntegrity(
    Insertable<RequiredFlag> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('null_to_absent')) {
      context.handle(
        _nullToAbsentMeta,
        nullToAbsent.isAcceptableOrUnknown(
          data['null_to_absent']!,
          _nullToAbsentMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_nullToAbsentMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => const {};
  @override
  RequiredFlag map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RequiredFlag(
      nullToAbsent: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}null_to_absent'],
      )!,
    );
  }

  @override
  $RequiredFlagsTable createAlias(String alias) {
    return $RequiredFlagsTable(attachedDatabase, alias);
  }
}

class RequiredFlag extends DataClass implements Insertable<RequiredFlag> {
  final bool nullToAbsent;
  const RequiredFlag({required this.nullToAbsent});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['null_to_absent'] = Variable<bool>(this.nullToAbsent);
    return map;
  }

  RequiredFlagsCompanion toCompanion(bool nullToAbsent) {
    return RequiredFlagsCompanion(nullToAbsent: Value(this.nullToAbsent));
  }

  factory RequiredFlag.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RequiredFlag(
      nullToAbsent: serializer.fromJson<bool>(json['nullToAbsent']),
    );
  }
  factory RequiredFlag.fromJsonString(
    String encodedJson, {
    ValueSerializer? serializer,
  }) => RequiredFlag.fromJson(
    DataClass.parseJson(encodedJson) as Map<String, dynamic>,
    serializer: serializer,
  );
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'nullToAbsent': serializer.toJson<bool>(nullToAbsent),
    };
  }

  RequiredFlag copyWith({bool? nullToAbsent}) =>
      RequiredFlag(nullToAbsent: nullToAbsent ?? this.nullToAbsent);
  RequiredFlag copyWithCompanion(RequiredFlagsCompanion data) {
    return RequiredFlag(
      nullToAbsent: data.nullToAbsent.present
          ? data.nullToAbsent.value
          : this.nullToAbsent,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RequiredFlag(')
          ..write('nullToAbsent: $nullToAbsent')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => nullToAbsent.hashCode;
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RequiredFlag && other.nullToAbsent == this.nullToAbsent);
}

class RequiredFlagsCompanion extends UpdateCompanion<RequiredFlag> {
  final Value<bool> nullToAbsent;
  final Value<int> rowid;
  const RequiredFlagsCompanion({
    this.nullToAbsent = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RequiredFlagsCompanion.insert({
    required bool nullToAbsent,
    this.rowid = const Value.absent(),
  }) : nullToAbsent = Value(nullToAbsent);
  static Insertable<RequiredFlag> custom({
    Expression<bool>? nullToAbsent,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (nullToAbsent != null) 'null_to_absent': nullToAbsent,
      if (rowid != null) 'rowid': rowid,
    });
  }

  RequiredFlagsCompanion copyWith({
    Value<bool>? nullToAbsent,
    Value<int>? rowid,
  }) {
    return RequiredFlagsCompanion(
      nullToAbsent: nullToAbsent ?? this.nullToAbsent,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (this.nullToAbsent.present) {
      map['null_to_absent'] = Variable<bool>(this.nullToAbsent.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RequiredFlagsCompanion(')
          ..write('nullToAbsent: $nullToAbsent, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $NullableTextsTable extends NullableTexts
    with TableInfo<$NullableTextsTable, NullableText> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $NullableTextsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _nullToAbsentMeta = const VerificationMeta(
    'nullToAbsent',
  );
  @override
  late final GeneratedColumn<String> nullToAbsent = GeneratedColumn<String>(
    'null_to_absent',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [nullToAbsent];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'nullable_texts';
  @override
  VerificationContext validateIntegrity(
    Insertable<NullableText> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('null_to_absent')) {
      context.handle(
        _nullToAbsentMeta,
        nullToAbsent.isAcceptableOrUnknown(
          data['null_to_absent']!,
          _nullToAbsentMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => const {};
  @override
  NullableText map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return NullableText(
      nullToAbsent: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}null_to_absent'],
      ),
    );
  }

  @override
  $NullableTextsTable createAlias(String alias) {
    return $NullableTextsTable(attachedDatabase, alias);
  }
}

class NullableText extends DataClass implements Insertable<NullableText> {
  final String? nullToAbsent;
  const NullableText({this.nullToAbsent});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (!nullToAbsent || this.nullToAbsent != null) {
      map['null_to_absent'] = Variable<String>(this.nullToAbsent);
    }
    return map;
  }

  NullableTextsCompanion toCompanion(bool nullToAbsent) {
    return NullableTextsCompanion(
      nullToAbsent: this.nullToAbsent == null && nullToAbsent
          ? const Value.absent()
          : Value(this.nullToAbsent),
    );
  }

  factory NullableText.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return NullableText(
      nullToAbsent: serializer.fromJson<String?>(json['nullToAbsent']),
    );
  }
  factory NullableText.fromJsonString(
    String encodedJson, {
    ValueSerializer? serializer,
  }) => NullableText.fromJson(
    DataClass.parseJson(encodedJson) as Map<String, dynamic>,
    serializer: serializer,
  );
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'nullToAbsent': serializer.toJson<String?>(nullToAbsent),
    };
  }

  NullableText copyWith({Value<String?> nullToAbsent = const Value.absent()}) =>
      NullableText(
        nullToAbsent: nullToAbsent.present
            ? nullToAbsent.value
            : this.nullToAbsent,
      );
  NullableText copyWithCompanion(NullableTextsCompanion data) {
    return NullableText(
      nullToAbsent: data.nullToAbsent.present
          ? data.nullToAbsent.value
          : this.nullToAbsent,
    );
  }

  @override
  String toString() {
    return (StringBuffer('NullableText(')
          ..write('nullToAbsent: $nullToAbsent')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => nullToAbsent.hashCode;
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is NullableText && other.nullToAbsent == this.nullToAbsent);
}

class NullableTextsCompanion extends UpdateCompanion<NullableText> {
  final Value<String?> nullToAbsent;
  final Value<int> rowid;
  const NullableTextsCompanion({
    this.nullToAbsent = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  NullableTextsCompanion.insert({
    this.nullToAbsent = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  static Insertable<NullableText> custom({
    Expression<String>? nullToAbsent,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (nullToAbsent != null) 'null_to_absent': nullToAbsent,
      if (rowid != null) 'rowid': rowid,
    });
  }

  NullableTextsCompanion copyWith({
    Value<String?>? nullToAbsent,
    Value<int>? rowid,
  }) {
    return NullableTextsCompanion(
      nullToAbsent: nullToAbsent ?? this.nullToAbsent,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (this.nullToAbsent.present) {
      map['null_to_absent'] = Variable<String>(this.nullToAbsent.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('NullableTextsCompanion(')
          ..write('nullToAbsent: $nullToAbsent, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$Database extends GeneratedDatabase {
  _$Database(QueryExecutor e) : super(e);
  $DatabaseManager get managers => $DatabaseManager(this);
  late final $NullableFlagsTable nullableFlags = $NullableFlagsTable(this);
  late final $RequiredFlagsTable requiredFlags = $RequiredFlagsTable(this);
  late final $NullableTextsTable nullableTexts = $NullableTextsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    nullableFlags,
    requiredFlags,
    nullableTexts,
  ];
}

typedef $$NullableFlagsTableCreateCompanionBuilder =
    NullableFlagsCompanion Function({
      Value<bool?> nullToAbsent,
      Value<int> rowid,
    });
typedef $$NullableFlagsTableUpdateCompanionBuilder =
    NullableFlagsCompanion Function({
      Value<bool?> nullToAbsent,
      Value<int> rowid,
    });

class $$NullableFlagsTableFilterComposer
    extends Composer<_$Database, $NullableFlagsTable> {
  $$NullableFlagsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<bool> get nullToAbsent => $composableBuilder(
    column: $table.nullToAbsent,
    builder: (column) => ColumnFilters(column),
  );
}

class $$NullableFlagsTableOrderingComposer
    extends Composer<_$Database, $NullableFlagsTable> {
  $$NullableFlagsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<bool> get nullToAbsent => $composableBuilder(
    column: $table.nullToAbsent,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$NullableFlagsTableAnnotationComposer
    extends Composer<_$Database, $NullableFlagsTable> {
  $$NullableFlagsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<bool> get nullToAbsent => $composableBuilder(
    column: $table.nullToAbsent,
    builder: (column) => column,
  );
}

class $$NullableFlagsTableTableManager
    extends
        RootTableManager<
          _$Database,
          $NullableFlagsTable,
          NullableFlag,
          $$NullableFlagsTableFilterComposer,
          $$NullableFlagsTableOrderingComposer,
          $$NullableFlagsTableAnnotationComposer,
          $$NullableFlagsTableCreateCompanionBuilder,
          $$NullableFlagsTableUpdateCompanionBuilder,
          (
            NullableFlag,
            BaseReferences<_$Database, $NullableFlagsTable, NullableFlag>,
          ),
          NullableFlag,
          PrefetchHooks Function()
        > {
  $$NullableFlagsTableTableManager(_$Database db, $NullableFlagsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$NullableFlagsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$NullableFlagsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$NullableFlagsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<bool?> nullToAbsent = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => NullableFlagsCompanion(
                nullToAbsent: nullToAbsent,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                Value<bool?> nullToAbsent = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => NullableFlagsCompanion.insert(
                nullToAbsent: nullToAbsent,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$NullableFlagsTable, NullableFlag>(table),
                  BaseReferences<_$Database, $NullableFlagsTable, NullableFlag>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$NullableFlagsTableProcessedTableManager =
    ProcessedTableManager<
      _$Database,
      $NullableFlagsTable,
      NullableFlag,
      $$NullableFlagsTableFilterComposer,
      $$NullableFlagsTableOrderingComposer,
      $$NullableFlagsTableAnnotationComposer,
      $$NullableFlagsTableCreateCompanionBuilder,
      $$NullableFlagsTableUpdateCompanionBuilder,
      (
        NullableFlag,
        BaseReferences<_$Database, $NullableFlagsTable, NullableFlag>,
      ),
      NullableFlag,
      PrefetchHooks Function()
    >;
typedef $$RequiredFlagsTableCreateCompanionBuilder =
    RequiredFlagsCompanion Function({
      required bool nullToAbsent,
      Value<int> rowid,
    });
typedef $$RequiredFlagsTableUpdateCompanionBuilder =
    RequiredFlagsCompanion Function({
      Value<bool> nullToAbsent,
      Value<int> rowid,
    });

class $$RequiredFlagsTableFilterComposer
    extends Composer<_$Database, $RequiredFlagsTable> {
  $$RequiredFlagsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<bool> get nullToAbsent => $composableBuilder(
    column: $table.nullToAbsent,
    builder: (column) => ColumnFilters(column),
  );
}

class $$RequiredFlagsTableOrderingComposer
    extends Composer<_$Database, $RequiredFlagsTable> {
  $$RequiredFlagsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<bool> get nullToAbsent => $composableBuilder(
    column: $table.nullToAbsent,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$RequiredFlagsTableAnnotationComposer
    extends Composer<_$Database, $RequiredFlagsTable> {
  $$RequiredFlagsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<bool> get nullToAbsent => $composableBuilder(
    column: $table.nullToAbsent,
    builder: (column) => column,
  );
}

class $$RequiredFlagsTableTableManager
    extends
        RootTableManager<
          _$Database,
          $RequiredFlagsTable,
          RequiredFlag,
          $$RequiredFlagsTableFilterComposer,
          $$RequiredFlagsTableOrderingComposer,
          $$RequiredFlagsTableAnnotationComposer,
          $$RequiredFlagsTableCreateCompanionBuilder,
          $$RequiredFlagsTableUpdateCompanionBuilder,
          (
            RequiredFlag,
            BaseReferences<_$Database, $RequiredFlagsTable, RequiredFlag>,
          ),
          RequiredFlag,
          PrefetchHooks Function()
        > {
  $$RequiredFlagsTableTableManager(_$Database db, $RequiredFlagsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RequiredFlagsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RequiredFlagsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RequiredFlagsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<bool> nullToAbsent = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RequiredFlagsCompanion(
                nullToAbsent: nullToAbsent,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required bool nullToAbsent,
                Value<int> rowid = const Value.absent(),
              }) => RequiredFlagsCompanion.insert(
                nullToAbsent: nullToAbsent,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$RequiredFlagsTable, RequiredFlag>(table),
                  BaseReferences<_$Database, $RequiredFlagsTable, RequiredFlag>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$RequiredFlagsTableProcessedTableManager =
    ProcessedTableManager<
      _$Database,
      $RequiredFlagsTable,
      RequiredFlag,
      $$RequiredFlagsTableFilterComposer,
      $$RequiredFlagsTableOrderingComposer,
      $$RequiredFlagsTableAnnotationComposer,
      $$RequiredFlagsTableCreateCompanionBuilder,
      $$RequiredFlagsTableUpdateCompanionBuilder,
      (
        RequiredFlag,
        BaseReferences<_$Database, $RequiredFlagsTable, RequiredFlag>,
      ),
      RequiredFlag,
      PrefetchHooks Function()
    >;
typedef $$NullableTextsTableCreateCompanionBuilder =
    NullableTextsCompanion Function({
      Value<String?> nullToAbsent,
      Value<int> rowid,
    });
typedef $$NullableTextsTableUpdateCompanionBuilder =
    NullableTextsCompanion Function({
      Value<String?> nullToAbsent,
      Value<int> rowid,
    });

class $$NullableTextsTableFilterComposer
    extends Composer<_$Database, $NullableTextsTable> {
  $$NullableTextsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get nullToAbsent => $composableBuilder(
    column: $table.nullToAbsent,
    builder: (column) => ColumnFilters(column),
  );
}

class $$NullableTextsTableOrderingComposer
    extends Composer<_$Database, $NullableTextsTable> {
  $$NullableTextsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get nullToAbsent => $composableBuilder(
    column: $table.nullToAbsent,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$NullableTextsTableAnnotationComposer
    extends Composer<_$Database, $NullableTextsTable> {
  $$NullableTextsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get nullToAbsent => $composableBuilder(
    column: $table.nullToAbsent,
    builder: (column) => column,
  );
}

class $$NullableTextsTableTableManager
    extends
        RootTableManager<
          _$Database,
          $NullableTextsTable,
          NullableText,
          $$NullableTextsTableFilterComposer,
          $$NullableTextsTableOrderingComposer,
          $$NullableTextsTableAnnotationComposer,
          $$NullableTextsTableCreateCompanionBuilder,
          $$NullableTextsTableUpdateCompanionBuilder,
          (
            NullableText,
            BaseReferences<_$Database, $NullableTextsTable, NullableText>,
          ),
          NullableText,
          PrefetchHooks Function()
        > {
  $$NullableTextsTableTableManager(_$Database db, $NullableTextsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$NullableTextsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$NullableTextsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$NullableTextsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String?> nullToAbsent = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => NullableTextsCompanion(
                nullToAbsent: nullToAbsent,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                Value<String?> nullToAbsent = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => NullableTextsCompanion.insert(
                nullToAbsent: nullToAbsent,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$NullableTextsTable, NullableText>(table),
                  BaseReferences<_$Database, $NullableTextsTable, NullableText>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$NullableTextsTableProcessedTableManager =
    ProcessedTableManager<
      _$Database,
      $NullableTextsTable,
      NullableText,
      $$NullableTextsTableFilterComposer,
      $$NullableTextsTableOrderingComposer,
      $$NullableTextsTableAnnotationComposer,
      $$NullableTextsTableCreateCompanionBuilder,
      $$NullableTextsTableUpdateCompanionBuilder,
      (
        NullableText,
        BaseReferences<_$Database, $NullableTextsTable, NullableText>,
      ),
      NullableText,
      PrefetchHooks Function()
    >;

class $DatabaseManager {
  final _$Database _db;
  $DatabaseManager(this._db);
  $$NullableFlagsTableTableManager get nullableFlags =>
      $$NullableFlagsTableTableManager(_db, _db.nullableFlags);
  $$RequiredFlagsTableTableManager get requiredFlags =>
      $$RequiredFlagsTableTableManager(_db, _db.requiredFlags);
  $$NullableTextsTableTableManager get nullableTexts =>
      $$NullableTextsTableTableManager(_db, _db.nullableTexts);
}
