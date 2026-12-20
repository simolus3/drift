// ignore_for_file: invalid_use_of_internal_member

import 'package:drift/drift.dart' as drift;
// ignore: implementation_imports
import 'package:drift/src/connection/streams/update_rules.dart';
import 'package:drift_dev/src/writer/manager/database_manager_writer.dart';
import 'package:drift_dev/src/writer/utils/memoized_getter.dart';
import 'package:recase/recase.dart';

import '../analysis/driver/driver.dart';
import '../analysis/results/file_results.dart';
import '../analysis/results/results.dart';
import '../services/find_stream_update_rules.dart';
import '../utils/string_escaper.dart';
import 'modules.dart';
import 'queries/query_writer.dart';
import 'tables/table_writer.dart';
import 'tables/view_writer.dart';
import 'writer.dart';

/// Generates the Dart code put into a `.g.dart` file when running the
/// generator.
class DatabaseWriter {
  final DatabaseGenerationInput input;
  final Scope scope;

  DriftDatabase get db => input.accessor;

  DatabaseWriter(this.input, this.scope);

  String get dbClassName {
    if (scope.generationOptions.isGeneratingForSchema) {
      return 'DatabaseAtV${scope.generationOptions.forSchema}';
    }

    final prefix = scope.generationOptions.isModular ? '' : r'_';

    return '$prefix\$${db.id.name}';
  }

  void write() {
    final elements = input.resolvedAccessor.availableElements;

    // Write data classes, companions and info classes
    if (!scope.generationOptions.isModular) {
      for (final reference in elements) {
        if (reference is DriftTable) {
          TableWriter(reference, scope.child()).writeInto();
        } else if (reference is DriftView) {
          ViewWriter(reference, scope.child(), this).write();
        }
      }
    }

    // Write the database class
    final dbScope = scope.child();

    final className = dbClassName;
    final firstLeaf = dbScope.leaf();
    final isAbstract = !scope.generationOptions.isGeneratingForSchema;
    if (isAbstract) {
      firstLeaf.write('abstract ');
    }

    firstLeaf
      ..write(scope.drift3 ? 'base class' : 'class')
      ..write(' $className extends ')
      ..writeDriftRef('GeneratedDatabase')
      ..writeln('{')
      ..write('$className(');
    if (scope.drift3) {
      firstLeaf.writeln('super.implementation);');
    } else {
      firstLeaf.writeln('${firstLeaf.drift('QueryExecutor e')}): super(e);');
    }

    if (!scope.drift3 && dbScope.options.generateConnectConstructor) {
      final conn = firstLeaf.drift('DatabaseConnection');
      firstLeaf.write('$className.connect($conn c): super.connect(c); \n');
    }

    final entityGetters = <DriftElement, String>{};
    if (scope.drift3) {
      _defineDrift3SchemaEntities(dbScope, entityGetters);
      _writeDialectOptions(dbScope);
    } else {
      _defineDrift2SchemaEntities(dbScope, entityGetters);
    }

    // Write fields to access an dao. We use a lazy getter for that.
    for (final dao in db.accessors) {
      final typeName = firstLeaf.dartCode(dao.ownType);
      final getterName = ReCase(dao.ownType.toString()).camelCase;
      final databaseImplName = scope.dartCode(dao.databaseClass);

      writeMemoizedGetter(
        buffer: dbScope.leaf().buffer,
        getterName: getterName,
        returnType: typeName,
        code: '$typeName(this as $databaseImplName)',
      );
    }

    // Also write implicit DAOs for modular imports
    if (scope.generationOptions.isModular) {
      for (final import in input.resolvedAccessor.knownImports) {
        dbScope.writeGetterForIncludedDriftFile(
          import,
          input.driver!,
          isAccessor: false,
        );
      }
    }

    // Write the main database manager and, if we're doing a monolithic build,
    // the manager classes for involved tables.
    if (scope.options.generateManager) {
      final managerWriter = DatabaseManagerWriter(scope.child(), dbClassName);
      for (var table in elements.whereType<DriftTable>()) {
        managerWriter.addTable(table);
      }
      if (!scope.generationOptions.isModular) {
        managerWriter.writeTableManagers();
      }

      // Write main class for managers and reference it in a getter from the
      // database class.
      managerWriter.writeDatabaseManager();
      firstLeaf.writeln(managerWriter.databaseManagerGetter);
    }

    // Write implementation for query methods
    for (final query in input.availableRegularQueries) {
      QueryWriter(dbScope.child()).write(query);
    }

    // Write List of tables
    final schemaScope = dbScope.leaf();

    if (!scope.drift3) {
      final tableInfoType =
          '${dbScope.drift('TableInfo')}<${dbScope.drift('Table')}, Object?>';

      schemaScope
        ..write('@override\nIterable<$tableInfoType> get allTables => ')
        ..write('allSchemaEntities.whereType<$tableInfoType>();\n');
    }

    _writeSchemaOverride(schemaScope, entityGetters);

    final updateRules = FindStreamUpdateRules(
      input.resolvedAccessor,
    ).identifyRules();
    if (updateRules.rules.isNotEmpty) {
      schemaScope
        ..writeln('@override')
        ..writeDriftRef('StreamQueryUpdateRules')
        ..write(' get streamUpdateRules => const ')
        ..writeDriftRef('StreamQueryUpdateRules([');

      for (final rule in updateRules.rules) {
        rule.writeConstructor(schemaScope);
        schemaScope.write(', ');
      }

      schemaScope.writeln('],);');
    }

    if (scope.generationOptions.isGeneratingForSchema) {
      final version = scope.generationOptions.forSchema;

      schemaScope
        ..writeln('@override')
        ..writeln('int get schemaVersion => $version;');
    }

    if (scope.options.storeDateTimeValuesAsText) {
      // Override database options to reflect that DateTimes are stored as text.
      final options = schemaScope.drift('DriftDatabaseOptions');

      schemaScope
        ..writeln('@override')
        ..writeln(
          '$options get options => '
          'const $options(storeDateTimeAsText: true);',
        );
    }

    if (scope.drift3) {
      _defineStaticSchemaEntities(schemaScope);
    }

    // close the class
    schemaScope.write('}\n');
  }

  void _defineStaticSchemaEntities(TextEmitter writer) {
    final elements = input.resolvedAccessor.availableElements;
    final entityExpressions = <String>[];

    for (final entity in elements.whereType<DriftElement>()) {
      final getterName = entity.computeDbGetterName(scope.options);
      final staticGetterName = '_\$$getterName';

      if (entity is DriftTrigger) {
        entityExpressions.add(staticGetterName);

        writer
          ..write('static final $staticGetterName = ')
          ..write(createTrigger(scope, entity))
          ..writeln(';');
      } else if (entity is DriftIndex) {
        entityExpressions.add(staticGetterName);

        writer
          ..write('static final $staticGetterName = ')
          ..write(createIndex(scope, entity))
          ..writeln(';');
      } else if (entity is DriftElementWithResultSet) {
        final className = writer.dartCode(writer.entityInfoType(entity));
        entityExpressions.add('$className()');
      }
    }

    final schemaType = writer.drift('DatabaseSchema');
    writer
      ..write('static final $schemaType _\$schema = ')
      ..writeln('$schemaType([');

    for (final entity in entityExpressions) {
      writer
        ..write(entity)
        ..writeln(',');
    }

    for (final element in elements) {
      if (element is DefinedSqlQuery &&
          element.mode == QueryMode.atCreate &&
          !scope.generationOptions.isModular) {
        final resolved = input.importedQueries[element]!;
        writer
          ..write(createOnCreate(writer.parent!, element, resolved))
          ..writeln(',');
      }
    }

    writer.writeln(']);');
  }

  void _defineDrift2SchemaEntities(
    Scope dbScope,
    Map<DriftElement, String> entityGetters,
  ) {
    final elements = input.resolvedAccessor.availableElements;

    for (final entity in elements.whereType<DriftElement>()) {
      final getterName = entity.computeDbGetterName(dbScope.options);

      if (getterName != null) {
        // In the modular generation mode, table and view instances are still
        // created in the database instance. However, triggers and indices are
        // generated as a top-level field which is simply imported.
        if (scope.generationOptions.isModular &&
            (entity is! DriftElementWithResultSet)) {
          final import = dbScope.generatedElement(entity, getterName);

          entityGetters[entity] = dbScope.dartCode(import);
          continue;
        }

        entityGetters[entity] = getterName;
      }

      if (entity is DriftTable) {
        final tableClassName = dbScope.dartCode(dbScope.entityInfoType(entity));

        writeMemoizedGetter(
          buffer: dbScope.leaf().buffer,
          getterName: getterName!,
          returnType: tableClassName,
          code: '$tableClassName(this)',
        );
      } else if (entity is DriftTrigger) {
        writeMemoizedGetter(
          buffer: dbScope.leaf().buffer,
          getterName: getterName!,
          returnType: dbScope.drift('Trigger'),
          code: createTrigger(dbScope, entity),
        );
      } else if (entity is DriftIndex) {
        writeMemoizedGetter(
          buffer: dbScope.leaf().buffer,
          getterName: getterName!,
          returnType: dbScope.drift('Index'),
          code: createIndex(scope, entity),
        );
      } else if (entity is DriftView) {
        final viewClassName = dbScope.dartCode(dbScope.entityInfoType(entity));

        writeMemoizedGetter(
          buffer: dbScope.leaf().buffer,
          getterName: getterName!,
          returnType: viewClassName,
          code: '$viewClassName(this)',
        );
      }
    }
  }

  void _defineDrift3SchemaEntities(
    Scope dbScope,
    Map<DriftElement, String> entityGetters,
  ) {
    final elements = input.resolvedAccessor.availableElements;

    for (final entity in elements.whereType<DriftElement>()) {
      final getterName = entity.computeDbGetterName(dbScope.options);

      if (getterName != null) {
        // In the modular generation mode, we don't technically need to generate
        // database getters as elements don't depend on a database instance.
        // However, doing this for views and tables is more convenient for
        // users.
        if (scope.generationOptions.isModular &&
            (entity is! DriftElementWithResultSet)) {
          final import = dbScope.generatedElement(entity, getterName);

          entityGetters[entity] = dbScope.dartCode(import);
          continue;
        }

        entityGetters[entity] = getterName;
      }

      void define(String type, String definition) {
        final buffer = dbScope.leaf().buffer;
        buffer.writeln('$type get $getterName => $definition;');
      }

      if (entity is DriftTable) {
        final tableClassName = dbScope.dartCode(dbScope.entityInfoType(entity));
        define(tableClassName, '$tableClassName()');
      } else if (entity is DriftTrigger) {
        define(dbScope.drift('Trigger'), '_\$$getterName');
      } else if (entity is DriftIndex) {
        define(dbScope.drift('Index'), '_\$$getterName');
      } else if (entity is DriftView) {
        final viewClassName = dbScope.dartCode(dbScope.entityInfoType(entity));
        define(viewClassName, '$viewClassName()');
      }
    }

    // For tables and views, also generate a shorthand getter to run queries on
    // them.
    late final leaf = dbScope.leaf();
    for (final tableOrView in elements.whereType<DriftElementWithResultSet>()) {
      tableOrView.writeTableOrViewStatementsGetter(leaf);
    }
  }

  void _writeDialectOptions(Scope dbScope) {
    final dialectsWithOptions = dbScope.options.drift3Dialects
        .where((e) => e.canInstantiateOptions)
        .toList();

    if (dialectsWithOptions.isNotEmpty) {
      final writer = dbScope.leaf();
      writer
        ..write('@override Map<')
        ..writeDriftRef('KnownSqlDialect')
        ..writeln(', Object> get dialectOptions => {');
      for (final dialect in dialectsWithOptions) {
        writer
          ..writeDriftRef('KnownSqlDialect')
          ..write('.${dialect.dialect.name}: ');
        dialect.writeOptions(writer);
        writer.write(', ');
      }
      writer.writeln('};');
    }
  }

  void _writeSchemaOverride(
    TextEmitter schemaScope,
    Map<DriftElement, String> entityGetters,
  ) {
    schemaScope.writeln('@override');
    if (schemaScope.writer.options.drift3Preview) {
      schemaScope
        ..writeDriftRef('DatabaseSchema')
        ..writeln(' get schema => _\$schema;');
      return;
    }

    final elements = input.resolvedAccessor.availableElements;
    final schemaEntity = schemaScope.drift('DatabaseSchemaEntity');

    schemaScope
      ..write('List<$schemaEntity> get allSchemaEntities ')
      ..write('=> [')
      ..write(
        elements
            .map((e) {
              if (e is DefinedSqlQuery &&
                  e.mode == QueryMode.atCreate &&
                  !scope.generationOptions.isModular) {
                final resolved = input.importedQueries[e]!;
                return createOnCreate(schemaScope.parent!, e, resolved);
              }

              return entityGetters[e];
            })
            .whereType<String>()
            .join(', '),
      )
      // close list literal and allSchemaEntities getter
      ..write('];\n');
  }

  static String createTrigger(Scope scope, DriftTrigger entity) {
    final (sql, dialectSpecific) = scope.sqlByDialect(entity.parsedStatement!);
    final trigger = scope.drift('Trigger');
    if (scope.drift3) {
      final arg = scope.dartCode(
        scope.customComponent(entity.parsedStatement!),
      );
      return '$trigger(${asDartLiteral(entity.schemaName)}, $arg)';
    }

    if (dialectSpecific) {
      return '$trigger.byDialect(${asDartLiteral(entity.schemaName)}, $sql)';
    } else {
      return '$trigger($sql, ${asDartLiteral(entity.schemaName)})';
    }
  }

  static String createIndex(Scope scope, DriftIndex entity) {
    final (sql, dialectSpecific) = scope.sqlByDialect(entity.parsedStatement!);
    final index = scope.drift('Index');
    if (scope.drift3) {
      final arg = scope.dartCode(
        scope.customComponent(entity.parsedStatement!),
      );
      return '$index(${asDartLiteral(entity.schemaName)}, $arg)';
    }

    if (dialectSpecific) {
      return '$index.byDialect(${asDartLiteral(entity.schemaName)}, $sql)';
    } else {
      return '$index(${asDartLiteral(entity.schemaName)}, $sql)';
    }
  }

  static String createOnCreate(
    Scope scope,
    DefinedSqlQuery query,
    SqlQuery resolved,
  ) {
    final (sql, dialectSpecific) = scope.sqlByDialect(resolved.root!);
    final onCreate = scope.drift('OnCreateQuery');
    if (scope.drift3) {
      final arg = scope.dartCode(scope.customComponent(resolved.root!));
      return '$onCreate($arg)';
    }

    if (dialectSpecific) {
      return '$onCreate.byDialect($sql)';
    } else {
      return '$onCreate($sql)';
    }
  }
}

class GenerationInput<T extends BaseDriftAccessor> {
  final T accessor;
  final ResolvedDatabaseAccessor resolvedAccessor;
  final Map<DefinedSqlQuery, SqlQuery> importedQueries;
  final DriftAnalysisDriver? driver;

  GenerationInput(
    this.accessor,
    this.resolvedAccessor,
    this.importedQueries,
    this.driver,
  );

  /// All locally-defined and imported [SqlQuery] elements that are regular
  /// queries (so no query with [QueryMode.atCreate]).
  Iterable<SqlQuery> get availableRegularQueries {
    final imported = importedQueries.entries
        .where((entry) => entry.key.mode == QueryMode.regular)
        .map((e) => e.value);
    return resolvedAccessor.definedQueries.values.followedBy(imported);
  }
}

typedef DatabaseGenerationInput = GenerationInput<DriftDatabase>;
typedef AccessorGenerationInput = GenerationInput<DatabaseAccessor>;

extension on drift.UpdateRule {
  void writeConstructor(TextEmitter emitter) {
    if (this is drift.WritePropagation) {
      final write = this as drift.WritePropagation;

      emitter
        ..writeDriftRef('WritePropagation')
        ..write('(on: ');
      write.on.writeConstructor(emitter);
      emitter.write(', result: [');

      for (final update in write.result) {
        update.writeConstructor(emitter);
        emitter.write(', ');
      }

      emitter.write('],)');
    }
  }
}

extension on drift.TableUpdate {
  void writeConstructor(TextEmitter emitter) {
    emitter
      ..writeDriftRef('TableUpdate')
      ..write('(${asDartLiteral(table)}');

    if (kind == null) {
      emitter.write(')');
    } else {
      emitter.write(', kind: ');
      kind!.write(emitter);
      emitter.write(')');
    }
  }
}

extension on drift.TableUpdateQuery {
  void writeConstructor(TextEmitter emitter) {
    emitter.writeDriftRef('TableUpdateQuery');

    if (this is AnyUpdateQuery) {
      emitter.write('.any()');
    } else if (this is SpecificUpdateQuery) {
      final query = this as SpecificUpdateQuery;
      emitter.write('.onTableName(${asDartLiteral(query.table)} ');

      if (query.limitUpdateKind != null) {
        emitter.write(', limitUpdateKind: ');
        query.limitUpdateKind!.write(emitter);
      }
      emitter.write(')');
    } else if (this is MultipleUpdateQuery) {
      final queries = (this as MultipleUpdateQuery).queries;

      emitter.write('.allOf([');
      for (final query in queries) {
        query.writeConstructor(emitter);
        emitter.write(', ');
      }
      emitter.write('])');
    }
  }
}

extension on drift.UpdateKind {
  void write(TextEmitter emitter) {
    emitter
      ..writeDriftRef('UpdateKind')
      ..write('.$name');
  }
}

extension WriteDrift3Statements on DriftElementWithResultSet {
  void writeTableOrViewStatementsGetter(TextEmitter text) {
    assert(text.writer.options.drift3Preview);
    if (text.writer.generationOptions.isGeneratingForSchema) {
      return;
    }

    final getterName = computeDbGetterName(text.writer.options);
    final rowType = text.dartCode(text.rowType(this));
    final entityInfoType = text.dartCode(text.entityInfoType(this));

    text
      ..writeDriftRef('TableOrViewStatements')
      ..write('<$rowType, $entityInfoType>')
      ..write(
        ' get ${getterName}Queries => this.$getterName.statements(this);',
      );
  }
}
