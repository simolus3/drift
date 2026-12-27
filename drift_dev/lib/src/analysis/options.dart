import 'package:charcode/ascii.dart';
import 'package:drift_dev/src/analysis/dialect.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:meta/meta.dart';
import 'package:recase/recase.dart';
import 'package:sqlparser/sqlparser.dart'
    show
        BasicType,
        EngineOptions,
        ResolvedType,
        SchemaFromCreateTable,
        SqlEngine,
        SqliteVersion,
        Table,
        TableInducingStatement,
        ParserEntrypoint;
import 'package:string_scanner/string_scanner.dart';

part '../generated/analysis/options.g.dart';

/// Controllable options to define the behavior of the analyzer and the
/// generator.
@JsonSerializable()
class DriftOptions {
  static const _defaultSqliteVersion = SqliteVersion.v3(38);

  /// Whether to generate code for the temporary `drift3` packages.
  @JsonKey(name: 'drift3_preview', defaultValue: false)
  final bool drift3Preview;

  /// Whether drift should generate a `fromJsonString` factory for data classes.
  /// It basically wraps the regular `fromJson` constructor in a `json.decode`
  /// call.
  @JsonKey(name: 'write_from_json_string_constructor', defaultValue: false)
  final bool generateFromJsonStringConstructor;

  /// Overrides [Object.hashCode], [Object.==] and [Object.toString] in classes
  /// generated for custom queries.
  ///
  /// The `toString` override was added in a later version, we kept the original
  /// name for backwards compatibility.
  @JsonKey(name: 'override_hash_and_equals_in_result_sets', defaultValue: false)
  final bool overrideHashAndEqualsInResultSets;

  /// Remove verification logic in the generated code.
  @JsonKey(name: 'skip_verification_code', defaultValue: false)
  final bool skipVerificationCode;

  /// Use a `<data-class>Companion` pattern instead of `<table-class>Companion`
  /// when naming companions.
  @JsonKey(name: 'use_data_class_name_for_companions', defaultValue: false)
  final bool useDataClassNameForCompanions;

  /// Names the table getters generated on the database class after the table's
  /// SQL name (as set by its `tableName` definition) instead of after the Dart
  /// class name.
  @JsonKey(name: 'use_sql_table_name_for_accessors', defaultValue: false)
  final bool useSqlTableNameForAccessors;

  /// For a column defined in a moor file, use the name directly instead of
  /// the transformed `camelCaseDartGetter`.
  @JsonKey(
    name: 'use_column_name_as_json_key_when_defined_in_moor_file',
    defaultValue: true,
  )
  final bool useColumnNameAsJsonKeyWhenDefinedInMoorFile;

  /// Uses the sql column name as the json key instead of the name in dart.
  ///
  /// Overrides [useColumnNameAsJsonKeyWhenDefinedInMoorFile] when set to `true`.
  @JsonKey(name: 'use_sql_column_name_as_json_key', defaultValue: false)
  final bool useSqlColumnNameAsJsonKey;

  /// Generate a `connect` constructor in database superclasses.
  ///
  /// This makes drift generate a constructor for database classes that takes a
  /// `DatabaseConnection` instead of just a `QueryExecutor` - meaning that
  /// stream queries can also be shared across multiple database instances.
  /// Starting from drift 2.5, the database connection class implements the
  /// `QueryExecutor` interface, making this option unnecessary.
  @JsonKey(name: 'generate_connect_constructor', defaultValue: false)
  final bool generateConnectConstructor;

  /// Generate managers to assist with common database operations.
  @JsonKey(name: 'generate_manager')
  final bool? explicitGenerateManager;

  bool get generateManager => explicitGenerateManager ?? !drift3Preview;

  @JsonKey(name: 'sqlite_modules', defaultValue: [])
  @Deprecated('Use effectiveModules instead')
  final List<SqlModule> modules;

  @JsonKey(name: 'sqlite')
  final SqliteAnalysisOptions? sqliteAnalysisOptions;

  @JsonKey(name: 'sql')
  final DialectOptions? dialect;

  /// This option is only available with drift3 preview, where it replaces the
  /// sqlite, sql, dialect, modules and storeDateTimeValuesAsText options.
  @JsonKey(name: 'dialects', defaultValue: _resolveDefaultDialects)
  final List<ResolvedDialect> drift3Dialects;

  @JsonKey(name: 'data_class_to_companions', defaultValue: true)
  final bool dataClassToCompanions;

  @JsonKey(name: 'mutable_classes', defaultValue: false)
  final bool generateMutableClasses;

  @JsonKey(name: 'row_class_constructor_all_required', defaultValue: false)
  final bool rowClassConstructorAllRequired;

  /// Whether generated query classes should inherit from the `CustomResultSet`
  /// and expose their underlying raw `row`.
  @JsonKey(name: 'raw_result_set_data', defaultValue: false)
  final bool rawResultSetData;

  @JsonKey(name: 'apply_converters_on_variables', defaultValue: true)
  final bool applyConvertersOnVariables;

  @JsonKey(name: 'generate_values_in_copy_with', defaultValue: true)
  final bool generateValuesInCopyWith;

  @JsonKey(name: 'named_parameters', defaultValue: false)
  final bool generateNamedParameters;

  @JsonKey(name: 'named_parameters_always_required', defaultValue: false)
  final bool namedParametersAlwaysRequired;

  @JsonKey(name: 'scoped_dart_components', defaultValue: true)
  final bool scopedDartComponents;

  /// Whether `DateTime` columns should be stored as text (via
  /// [DateTime.toIso8601String]) instead of integers (unix timestamp).
  @JsonKey(defaultValue: false)
  final bool storeDateTimeValuesAsText;

  @JsonKey(name: 'case_from_dart_to_sql', defaultValue: CaseFromDartToSql.snake)
  final CaseFromDartToSql caseFromDartToSql;

  @JsonKey(name: 'write_to_columns_mixins', defaultValue: false)
  final bool writeToColumnsMixins;

  @JsonKey(name: 'assume_correct_reference', defaultValue: false)
  final bool assumeCorrectReference;

  @JsonKey(name: 'has_separate_analyzer', defaultValue: false)
  final bool hasDriftAnalyzer;

  final String? preamble;

  @JsonKey(name: 'fatal_warnings', defaultValue: false)
  final bool fatalWarnings;

  @JsonKey(name: 'schema_dir', defaultValue: "drift_schemas")
  final String schemaDir;

  @JsonKey(name: 'test_dir', defaultValue: "test/drift")
  final String testDir;

  @JsonKey(name: 'databases', defaultValue: {})
  final Map<String, String> databases;

  @internal
  const DriftOptions.defaults({
    this.drift3Preview = false,
    this.generateFromJsonStringConstructor = false,
    this.overrideHashAndEqualsInResultSets = false,
    this.skipVerificationCode = false,
    this.useDataClassNameForCompanions = false,
    this.useSqlTableNameForAccessors = false,
    this.useColumnNameAsJsonKeyWhenDefinedInMoorFile = true,
    this.useSqlColumnNameAsJsonKey = false,
    this.generateConnectConstructor = false,
    this.explicitGenerateManager,
    this.dataClassToCompanions = true,
    this.generateMutableClasses = false,
    this.rowClassConstructorAllRequired = false,
    this.rawResultSetData = false,
    this.applyConvertersOnVariables = true,
    this.generateValuesInCopyWith = true,
    this.generateNamedParameters = false,
    this.namedParametersAlwaysRequired = false,
    this.scopedDartComponents = true,
    this.modules = const [],
    this.sqliteAnalysisOptions,
    this.storeDateTimeValuesAsText = false,
    this.dialect = const DialectOptions(null, [KnownSqlDialect.sqlite], null),
    this.caseFromDartToSql = CaseFromDartToSql.snake,
    this.preamble,
    this.writeToColumnsMixins = false,
    this.fatalWarnings = false,
    this.hasDriftAnalyzer = false,
    this.assumeCorrectReference = false,
    this.schemaDir = "drift_schemas",
    this.testDir = "test/drift",
    this.databases = const {},
    this.drift3Dialects = _defaultDialects,
  });

  DriftOptions({
    required this.drift3Preview,
    required this.generateFromJsonStringConstructor,
    required this.overrideHashAndEqualsInResultSets,
    required this.skipVerificationCode,
    required this.useDataClassNameForCompanions,
    required this.useSqlTableNameForAccessors,
    required this.useColumnNameAsJsonKeyWhenDefinedInMoorFile,
    required this.useSqlColumnNameAsJsonKey,
    required this.generateConnectConstructor,
    required this.explicitGenerateManager,
    required this.dataClassToCompanions,
    required this.generateMutableClasses,
    required this.rowClassConstructorAllRequired,
    required this.rawResultSetData,
    required this.applyConvertersOnVariables,
    required this.generateValuesInCopyWith,
    required this.generateNamedParameters,
    required this.namedParametersAlwaysRequired,
    required this.scopedDartComponents,
    required this.modules,
    required this.sqliteAnalysisOptions,
    required this.storeDateTimeValuesAsText,
    required this.caseFromDartToSql,
    required this.writeToColumnsMixins,
    required this.fatalWarnings,
    required this.preamble,
    required this.hasDriftAnalyzer,
    required this.assumeCorrectReference,
    this.dialect,
    required this.schemaDir,
    required this.testDir,
    required this.databases,
    required this.drift3Dialects,
  }) {
    // ignore: deprecated_member_use_from_same_package
    if (sqliteAnalysisOptions != null && modules.isNotEmpty) {
      throw ArgumentError.value(
        // ignore: deprecated_member_use_from_same_package
        modules,
        'modules',
        'May not be set when sqlite options are present. \n'
            'Try moving modules into the sqlite block.',
      );
    }

    if (dialect != null && sqliteAnalysisOptions != null) {
      throw ArgumentError.value(
        sqliteAnalysisOptions,
        'sqlite',
        'The sqlite field cannot be used together the `sql` option. '
            'Try moving it to `sql.options`.',
      );
    }

    if (drift3Preview) {
      void checkRemovedOption(bool value, String name, [String? replacement]) {
        if (value) {
          final text = StringBuffer(
            'Option $name is no longer available in drift3',
          );
          if (replacement != null) {
            text
              ..write('. ')
              ..write(replacement);
          }

          throw ArgumentError(text);
        }
      }

      checkRemovedOption(
        generateFromJsonStringConstructor,
        'write_from_json_string_constructor',
      );
      checkRemovedOption(
        dialect != null,
        'sql',
        'Use the dialects option instead',
      );
      checkRemovedOption(
        modules.isNotEmpty,
        'sqlite_modules',
        'Add a sqlite entry to the dialects option, and include modules there.',
      );
      checkRemovedOption(
        sqliteAnalysisOptions != null,
        'sqlite',
        'Add a sqlite entry to the dialects option, and include options there.',
      );
      checkRemovedOption(
        storeDateTimeValuesAsText,
        'store_date_time_values_as_text',
        'Add a sqlite entry to the dialects option, and include the option there.',
      );
    } else {
      if (drift3Dialects.isNotEmpty && drift3Dialects != _defaultDialects) {
        throw ArgumentError(
          'The dialects option is not available, did you mean dialect?',
        );
      }
    }
  }

  factory DriftOptions.fromJson(Map json) => _$DriftOptionsFromJson(json);

  SqliteAnalysisOptions? get sqliteOptions {
    if (drift3Preview) {
      return drift3Dialects.whereType<Drift3SqliteDialect>().firstOrNull;
    }

    return dialect?.options ?? sqliteAnalysisOptions;
  }

  /// All enabled sqlite modules from these options.
  List<SqlModule> get effectiveModules {
    if (drift3Preview) {
      return drift3Dialects
              .whereType<Drift3SqliteDialect>()
              .firstOrNull
              ?.modules ??
          [];
    }

    // ignore: deprecated_member_use_from_same_package
    return sqliteOptions?.modules ?? modules;
  }

  List<KnownSqlDialect> get supportedDialects {
    return [for (final resolved in resolvedDialects) resolved.dialect];
  }

  List<ResolvedDialect> get resolvedDialects {
    if (drift3Preview) {
      return drift3Dialects;
    }

    final dialects = dialect?.dialects;
    final singleDialect = dialect?.dialect;

    if (dialects != null) {
      return dialects.map((e) => e.resolveDefaultDrift2()).toList();
    } else if (singleDialect != null) {
      return [singleDialect.resolveDefaultDrift2()];
    } else {
      return [KnownSqlDialect.sqlite.resolveDefaultDrift2()];
    }
  }

  /// The assumed sqlite version used when analyzing queries.
  SqliteVersion get sqliteVersion {
    return sqliteOptions?.version ?? _defaultSqliteVersion;
  }

  Map<String, Object?> toJson() {
    final toJson = _$DriftOptionsToJson(this);
    if (drift3Preview) {
      // These values have defaults, but no meaning in drift3 mode.
      toJson.remove('sql');
      toJson.remove('sqlite');
      toJson.remove('sqlite_modules');
      toJson.remove('store_date_time_values_as_text');
    } else {
      toJson.remove('dialects');
    }

    return toJson;
  }

  static const _defaultDialects = [Drift3SqliteDialect.withOptions()];

  static List<ResolvedDialect> _resolveDefaultDialects() {
    return _defaultDialects;
  }
}

@JsonSerializable()
class DialectOptions {
  final KnownSqlDialect? dialect;
  final List<KnownSqlDialect>? dialects;
  final SqliteAnalysisOptions? options;

  const DialectOptions(this.dialect, this.dialects, this.options);

  factory DialectOptions.fromJson(Map json) => _$DialectOptionsFromJson(json);

  Map<String, Object?> toJson() => _$DialectOptionsToJson(this);
}

@JsonSerializable()
class SqliteAnalysisOptions {
  @JsonKey(name: 'modules')
  final List<SqlModule> modules;

  @SqliteVersionConverter()
  final SqliteVersion? version;

  final Map<String, KnownSqliteFunction> knownFunctions;

  final List<KnownTable> knownTables;

  const SqliteAnalysisOptions({
    this.modules = const [],
    this.version,
    this.knownFunctions = const {},
    this.knownTables = const [],
  });

  factory SqliteAnalysisOptions.fromJson(Map json) {
    return _$SqliteAnalysisOptionsFromJson(json);
  }

  Map<String, Object?> toJson() => _$SqliteAnalysisOptionsToJson(this);
}

final class KnownTable {
  final Table table;
  final String sql;

  KnownTable.fromJson(this.sql) : table = _parse(sql);

  String toJson() => sql;

  static Table _parse(String sql) {
    final engine = SqlEngine(EngineOptions(version: SqliteVersion.current));
    final result = engine.parse(ParserEntrypoint.statement, sql);
    if (result.errors.isNotEmpty) {
      throw ArgumentError.value(
        sql,
        'sql',
        'Not a valid CREATE TABLE statement: ${result.errors.join('\n')}',
      );
    }

    final root = result.rootNode;
    if (root is! TableInducingStatement) {
      throw ArgumentError.value(
        sql,
        'sql',
        'Not a valid CREATE TABLE statement',
      );
    }

    return SchemaFromCreateTable().read(root);
  }
}

class KnownSqliteFunction {
  final List<ResolvedType> argumentTypes;
  final ResolvedType returnType;

  KnownSqliteFunction(this.argumentTypes, this.returnType);

  factory KnownSqliteFunction.fromJson(String json) {
    final scanner = StringScanner(json);
    final types = SchemaFromCreateTable(driftExtensions: true);

    ResolvedType parseType() {
      scanner.scan(_whitespace);
      scanner.expect(_word, name: 'Type name');
      final type = types.resolveColumnType(scanner.lastMatch?.group(0));

      return type.copyWith(nullable: scanner.scan(_null));
    }

    final argumentTypes = <ResolvedType>[];
    final returnType = parseType();

    scanner
      ..scan(_whitespace)
      ..expectChar($openParen)
      ..scan(_whitespace);

    if (scanner.peekChar() != $closeParen) {
      argumentTypes.add(parseType());
      while (scanner.scanChar($comma)) {
        argumentTypes.add(parseType());
      }
    }

    scanner
      ..scan(_whitespace)
      ..expectChar($closeParen)
      ..scan(_whitespace)
      ..expectDone();

    return KnownSqliteFunction(argumentTypes, returnType);
  }

  String toJson() {
    String toString(ResolvedType type) {
      switch (type.type!) {
        case BasicType.nullType:
          return 'NULL';
        case BasicType.int:
          return 'INTEGER';
        case BasicType.real:
          return 'REAL';
        case BasicType.text:
          return 'TEXT';
        case BasicType.blob:
          return 'BLOB';
        case BasicType.any:
          return 'ANY';
      }
    }

    final types = argumentTypes.map(toString).join(', ');
    return '${toString(returnType)}($types)';
  }

  static final _word = RegExp(r'\w+');
  static final _null = RegExp(r'\s+null', caseSensitive: false);
  static final _whitespace = RegExp(r'\s*');
}

class SqliteVersionConverter extends JsonConverter<SqliteVersion, String> {
  static final _versionRegex = RegExp(r'(\d+)\.(\d+)');

  const SqliteVersionConverter();

  @override
  SqliteVersion fromJson(String json) {
    final match = _versionRegex.firstMatch(json);
    if (match == null) {
      throw ArgumentError.value(
        json,
        'json',
        'Not a valid sqlite version: Expected format major.minor (e.g. 3.34)',
      );
    }

    final major = int.parse(match.group(1)!);
    final minor = int.parse(match.group(2)!);

    final version = SqliteVersion(major, minor, 0);
    if (version < SqliteVersion.minimum) {
      throw ArgumentError.value(
        json,
        'json',
        'Version is not supported for analysis (minimum is '
            '${SqliteVersion.minimum}).',
      );
    } else if (version > SqliteVersion.current) {
      throw ArgumentError.value(
        json,
        'json',
        'Version is not supported for analysis (current maximum is '
            '${SqliteVersion.current}).',
      );
    }

    return version;
  }

  @override
  String toJson(SqliteVersion object) {
    return '${object.major}.${object.minor}';
  }
}

/// Set of sqlite modules that require special knowledge from the generator.
enum SqlModule {
  /// Enables support for the json1 module and its functions when parsing sql
  /// queries.
  json1,

  /// Enables support for the fts5 module and its functions when parsing sql
  /// queries.
  fts5,

  /// Enables support for mathematical functions only available in `moor_ffi`.
  // note: We're ignoring the warning because we can't change the json key
  // ignore: constant_identifier_names
  moor_ffi,

  /// Enables support for [built in math functions][math funs] when analysing
  /// sql queries.
  ///
  /// [math funs]: https://www.sqlite.org/lang_mathfunc.html
  math,

  /// Enables support for the rtree module and its functions when parsing sql
  /// queries.
  rtree,

  spellfix1,

  /// The Geopoly module is an alternative interface to the R-Tree extension
  /// that uses the GeoJSON notation (RFC-7946)
  /// to describe two-dimensional polygons.
  ///
  /// Geopoly includes functions for detecting
  /// when one polygon is contained within or overlaps with another,
  /// for computing the area enclosed by a polygon
  /// for doing linear transformations of polygons,
  /// for rendering polygons as SVG, and other similar operations.
  ///
  /// See more: https://www.sqlite.org/geopoly.html
  geopoly,

  /// Enables the dbstat table providing insights into the disk state occupied
  /// by certain tables.
  dbstat,

  /// Enables static analysis support for PowerSync, providing the
  /// `powersync_crud` virtual table.
  powersync,
}

/// The possible values for the case of the table and column names.
enum CaseFromDartToSql {
  /// Preserves the case of the name as it is in the dart code.
  ///
  /// `myColumn` -> `myColumn`.
  preserve,

  /// Use camelCase.
  ///
  /// `my_column` -> `myColumn`.
  @JsonValue('camelCase')
  camel,

  /// Use CONSTANT_CASE.
  ///
  /// `myColumn` -> `MY_COLUMN`.
  @JsonValue('CONSTANT_CASE')
  constant,

  /// Use snake_case.
  ///
  /// `myColumn` -> `my_column`.
  @JsonValue('snake_case')
  snake,

  /// Use PascalCase.
  ///
  /// `my_column` -> `MyColumn`.
  // ignore: constant_identifier_names
  @JsonValue('PascalCase')
  pascal,

  /// Use lowercase.
  ///
  /// `myColumn` -> `mycolumn`.
  @JsonValue('lowercase')
  lower,

  /// Use UPPERCASE.
  ///
  /// `myColumn` -> `MYCOLUMN`.
  @JsonValue('UPPERCASE')
  upper;

  /// Applies the correct case to the given [name].
  String apply(String name) {
    final reCase = ReCase(name);
    switch (this) {
      case CaseFromDartToSql.preserve:
        return name;
      case CaseFromDartToSql.camel:
        return reCase.camelCase;
      case CaseFromDartToSql.constant:
        return reCase.constantCase;
      case CaseFromDartToSql.snake:
        return reCase.snakeCase;
      case CaseFromDartToSql.pascal:
        return reCase.pascalCase;
      case CaseFromDartToSql.lower:
        return name.toLowerCase();
      case CaseFromDartToSql.upper:
        return name.toUpperCase();
    }
  }
}
