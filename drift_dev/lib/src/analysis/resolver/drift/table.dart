import 'package:collection/collection.dart';
import 'package:drift_dev/src/analysis/driver/driver.dart';
import 'package:recase/recase.dart';
import 'package:sqlparser/sqlparser.dart'
    hide PrimaryKeyColumn, UniqueColumn, CollateConstraint;
import 'package:sqlparser/sqlparser.dart' as sql;
import 'package:sqlparser/utils/node_to_text.dart';

import '../../driver/error.dart';
import '../../driver/state.dart';
import '../../results/results.dart';
import '../intermediate_state.dart';
import '../resolver.dart';
import '../shared/column_name.dart';
import '../shared/dart_types.dart';
import '../shared/data_class.dart';
import 'element_resolver.dart';
import 'sqlparser/drift_lints.dart';

final class DriftTableResolver
    extends TwoStageElementResolver<DiscoveredDriftTable> {
  DriftTableResolver(super.file, super.discovered, super.resolver, super.state);

  @override
  Future<PendingDriftElement> buildPending() async {
    Table table;
    final references = <DriftElement>{};
    final stmt = discovered.sqlNode;

    try {
      final reader = SchemaFromCreateTable(
        driftExtensions: true,
        driftUseTextForDateTime:
            resolver.driver.options.storeDateTimeValuesAsText,
      );
      table = reader.read(stmt);
    } on CantReadSchemaException catch (e) {
      reportError(
        DriftAnalysisError.inDriftFile(
          stmt.tableNameToken ?? stmt,
          'Drift was unable to analyze this table: ${e.message}',
        ),
      );
      throw const CouldNotResolveElementException();
    }

    final columns = <DriftColumn>[];
    final tableConstraints = <DriftTableConstraint>[];
    final typeMapping = await resolver.driver.typeMapping;
    final secondStageResolvers = <void Function(ResolvedDependencies)>[];
    late DriftTable driftTable;

    // Columns become fields on the generated table class, so they can't reuse
    // the names of its other members.
    final reservedColumnNames = tableClassMemberNames(
      drift3: resolver.driver.options.drift3Preview,
    );

    for (final column in table.resultColumns) {
      String? overriddenDartName;
      var type = typeMapping.sqlTypeToDrift(column.type);
      final nullable = column.type.nullable != false;
      final constraints = <DriftColumnConstraint>[];
      AppliedTypeConverter? converter;
      AnnotatedDartCode? defaultArgument;
      String? overriddenJsonName;

      final definition = column.definition;
      if (definition != null) {
        final typeName = definition.typeName;

        final enumIndexMatch = typeName != null
            ? FoundReferencesInSql.enumRegex.firstMatch(typeName)
            : null;

        if (definition.typeNames case [InlineDartToken token]) {
          // An inline Dart token used as a type name indicates a custom type.
          final custom = await resolveCustomColumnType(token);
          if (custom != null) {
            type = ColumnType.custom(custom);
          }
        } else if (enumIndexMatch != null) {
          final dartTypeName = enumIndexMatch.group(2)!;
          final dartType = await findDartTypeOrReportError(
            dartTypeName,
            column.definition?.typeNames?.toSingleEntity ?? stmt,
          );

          if (dartType != null) {
            converter = readEnumConverter(
              (msg) => reportError(
                DriftAnalysisError.inDriftFile(column.definition ?? stmt, msg),
              ),
              dartType,
              type.builtin == BuiltinType.int
                  ? EnumType.intEnum
                  : EnumType.textEnum,
              await resolver.driver.knownTypes,
            );
          }
        }
      }

      // columns from virtual tables don't necessarily have a definition, so we
      // can't read the constraints.
      final sqlConstraints = column.hasDefinition
          ? column.constraints
          : const <Never>[];
      final customConstraintsForDrift = StringBuffer();

      for (final constraint in sqlConstraints) {
        var writeIntoTable = true;

        if (constraint is DriftDartName) {
          overriddenDartName = constraint.dartName;
          writeIntoTable = false;
        } else if (constraint is MappedBy) {
          writeIntoTable = false;
          if (converter != null) {
            reportError(
              DriftAnalysisError.inDriftFile(
                constraint,
                'Multiple type converters applied to this column, ignoring '
                'this one.',
              ),
            );
            continue;
          }

          converter = await typeConverterFromMappedBy(
            type,
            nullable,
            constraint,
          );
        } else if (constraint is sql.JsonKey) {
          writeIntoTable = false;
          overriddenJsonName = constraint.jsonKey;
        } else if (constraint is ForeignKeyColumnConstraint) {
          // Note: Warnings about whether the referenced column exists or not
          // are reported later, we just need to know dependencies before the
          // lint step of the analysis.
          final referenced = await resolveSqlReferenceOrReportError(
            constraint.clause.foreignTable.tableName,
            (msg) => DriftAnalysisError.inDriftFile(
              constraint.clause.foreignTable.tableNameToken ?? constraint,
              msg,
            ),
            enforceKind: DriftElementKind.table,
          );

          if (referenced != null) {
            // Try to resolve this column to track the exact dependency. Don't
            // report a warning if this fails, a separate lint step does that.
            secondStageResolvers.add((deps) {
              final table = deps.resolve(referenced) as DriftTable;
              final columnName =
                  constraint.clause.columnNames.firstOrNull?.columnName;
              if (columnName != null) {
                final targetColumn = table.columns.firstWhereOrNull(
                  (c) => c.hasEqualSqlName(columnName),
                );

                if (targetColumn != null) {
                  constraints.add(
                    ForeignKeyReference(
                      targetColumn,
                      constraint.clause.onUpdate,
                      constraint.clause.onDelete,
                      constraint.clause.effectiveDeferrableMode ==
                          InitialDeferrableMode.deferred,
                    ),
                  );
                }
              }
            });
          }
        } else if (constraint is GeneratedAs) {
          constraints.add(ColumnGeneratedAs.fromParser(constraint));
        } else if (constraint is Default) {
          defaultArgument = DriftColumn.defaultFromParser(constraint);
        } else if (constraint is sql.PrimaryKeyColumn) {
          constraints.add(PrimaryKeyColumn(constraint.autoIncrement));
        } else if (constraint is sql.UniqueColumn) {
          constraints.add(UniqueColumn());
        } else if (constraint case sql.CollateConstraint(:final collation)) {
          constraints.add(CollateConstraint(collation));
        }

        if (writeIntoTable) {
          if (customConstraintsForDrift.isNotEmpty) {
            customConstraintsForDrift.write(' ');
          }
          customConstraintsForDrift.write(constraint.toSql());
        }
      }

      columns.add(
        DriftColumn(
          sqlType: type,
          nullable: nullable,
          nameInSql: column.name,
          nameInDart:
              overriddenDartName ??
              dartNameForSqlColumn(
                column.name,
                reservedNames: reservedColumnNames,
              ),
          overriddenJsonName: overriddenJsonName,
          constraints: constraints,
          typeConverter: converter,
          defaultArgument: defaultArgument,
          documentationComment: column.definition?.documentationComment,
          customConstraints:
              (customConstraintsForDrift.isEmpty &&
                  resolver.driver.options.drift3Preview)
              ? null
              : customConstraintsForDrift.toString(),
          declaration: DriftDeclaration.driftFile(
            column.definition?.nameToken ?? stmt,
            state.ownId.libraryUri,
          ),
        ),
      );
    }

    final sqlTableConstraints = <String>[];

    if (stmt is CreateTableStatement) {
      for (final constraint in stmt.tableConstraints) {
        sqlTableConstraints.add(constraint.toSql());

        if (constraint is ForeignKeyTableConstraint) {
          final otherTableRef = await resolveSqlReferenceOrReportError(
            constraint.clause.foreignTable.tableName,
            (msg) => DriftAnalysisError.inDriftFile(
              constraint.clause.foreignTable.tableNameToken ?? constraint,
              msg,
            ),
            enforceKind: DriftElementKind.table,
          );

          secondStageResolvers.add((deps) {
            final otherTable =
                deps.resolveNullable(otherTableRef) as DriftTable?;

            if (otherTable != null) {
              final localColumns = [
                for (final column in constraint.columns)
                  columns.firstWhere((e) => e.nameInSql == column.columnName),
              ];

              final foreignColumns = [
                for (final column in constraint.clause.columnNames)
                  otherTable.columns.firstWhere(
                    (e) => e.nameInSql == column.columnName,
                  ),
              ];

              tableConstraints.add(
                ForeignKeyTable(
                  localColumns: localColumns,
                  otherTable: otherTable,
                  otherColumns: foreignColumns,
                  onUpdate: constraint.clause.onUpdate,
                  onDelete: constraint.clause.onDelete,
                  initiallyDeferred:
                      constraint.clause.effectiveDeferrableMode ==
                      InitialDeferrableMode.deferred,
                ),
              );
            }
          });
        } else if (constraint is KeyClause) {
          final keyColumns = <DriftColumn>{};

          for (final keyColumn in constraint.columns) {
            final expression = keyColumn.expression;
            if (expression is Reference) {
              keyColumns.add(
                columns.firstWhere((e) => e.nameInSql == expression.columnName),
              );
            }
          }

          if (constraint.isPrimaryKey) {
            tableConstraints.add(
              PrimaryKeyColumns(keyColumns, fromCustomConstraints: true),
            );
          } else {
            tableConstraints.add(UniqueColumns(keyColumns));
          }
        }
      }
    } else if (stmt is CreateVirtualTableStatement) {
      RecognizedVirtualTableModule? recognized;
      if (table is Fts5Table) {
        final errorLocation =
            stmt.arguments.firstWhereOrNull(
              (e) => e.text.contains('content'),
            ) ??
            stmt.span;

        final fts5Table = table;
        final contentTableRef = table.contentTable != null
            ? await resolveSqlReferenceOrReportError(
                table.contentTable!,
                (msg) => DriftAnalysisError(
                  errorLocation,
                  'Could not find referenced content table: $msg',
                ),
                enforceKind: DriftElementKind.table,
              )
            : null;

        DriftColumn? contentRowId;

        secondStageResolvers.add((deps) {
          final contentTable =
              deps.resolveNullable(contentTableRef) as DriftTable?;
          if (contentTable != null) {
            references.add(contentTable);
            final parserContentTable = typeMapping.asSqlParserTable(
              contentTable,
            );
            final rowId = parserContentTable.findColumn(
              fts5Table.contentRowId!,
            );

            if (rowId == null) {
              var location = stmt.arguments.firstWhereOrNull(
                (e) => e.text.contains('content_rowid'),
              );
              reportError(
                DriftAnalysisError(
                  location ?? errorLocation,
                  'Invalid content rowid, `${fts5Table.contentRowId}` not found '
                  'in `${contentTable.schemaName}`',
                ),
              );
            } else if (rowId is! RowId) {
              // The referenced rowid of this table is an actual column
              contentRowId = contentTable.columns.firstWhereOrNull(
                (c) => c.nameInSql == rowId.name,
              );
            }

            // Also, check that all columns referenced in the fts5 table exist in
            // the content table.
            for (final column in columns) {
              var location = stmt.arguments.firstWhereOrNull(
                (e) => e.text == column.nameInSql,
              );

              if (parserContentTable.findColumn(column.nameInSql) == null) {
                reportError(
                  DriftAnalysisError(
                    location ?? errorLocation,
                    'The content table has no column `${column.nameInSql}`.',
                  ),
                );
              }
            }
          }

          recognized = DriftFts5Table(contentTable, contentRowId);
        });
      }

      secondStageResolvers.add((deps) {
        driftTable.virtualTableData = VirtualTableData(
          stmt.moduleName,
          stmt.argumentContent,
          recognized,
        );
      });
    }

    String? dartTableName, dataClassName;
    ExistingRowClass? existingRowClass;

    final driftTableInfo = stmt.driftTableName;
    if (driftTableInfo != null) {
      final overriddenNames = driftTableInfo.overriddenDataClassName;

      if (driftTableInfo.useExistingDartClass) {
        existingRowClass = await resolveExistingRowClass(
          columns,
          driftTableInfo,
        );
        final nameFromExisting = existingRowClass?.targetClass?.toString();
        if (nameFromExisting != null) {
          dataClassName = nameFromExisting;
        }
      } else if (overriddenNames.contains('/')) {
        // Feature to also specify the generated table class. This is extremely
        // rarely used if there's a conflicting class from drift. See #932
        final names = overriddenNames.split('/');
        dataClassName = names[0];
        dartTableName = names[1];
      } else {
        dataClassName = overriddenNames;
      }
    }

    dartTableName ??= ReCase(escapeNonAscii(state.ownId.name)).pascalCase;
    dataClassName ??= dataClassNameForClassName(dartTableName);

    driftTable = DriftTable(
      resolver.ownElementId,
      DriftDeclaration(
        state.ownId.libraryUri,
        stmt.firstPosition,
        stmt.createdName,
      ),
      columns: columns,
      references: resolver.references,
      nameOfRowClass: dataClassName,
      baseDartName: dartTableName,
      fixedEntityInfoName: dartTableName,
      existingRowClass: existingRowClass,
      withoutRowId: table.withoutRowId,
      strict: table.isStrict,
      tableConstraints: tableConstraints,
      virtualTableData: null, // set lazily in second stage
      writeDefaultConstraints: false,
      overrideTableConstraints: sqlTableConstraints,
    );

    return PendingDriftElement(
      element: driftTable,
      resolve: (deps) {
        for (final resolver in secondStageResolvers) {
          resolver(deps);
        }

        // Run drift-specific lints on the `CREATE TABLE` statement, which requires
        // having the resolved table structure first.
        final engineForAnalysis = typeMapping.newEngineWithTables(
          driftTable.selfAndTransitiveReferences,
        );
        final source =
            (file.discovery as DiscoveredDriftFile).originalSourceSpan;
        final context = engineForAnalysis.analyzeNode(stmt, source);
        final linter = DriftSqlLinter(context, references: references)
          ..collectLints();
        linter.sqlParserErrors.forEach(reportLint);
      },
    );
  }
}

extension on ColumnDefinition {
  String? get documentationComment {
    var lastBefore = first?.previous;

    final tokens = <CommentToken>[];

    while (lastBefore is CommentToken) {
      tokens.insert(0, lastBefore);
      lastBefore = lastBefore.previous;
    }

    if (tokens.isEmpty) return null;

    return tokens.map((t) => '///${t.content}').join('\n');
  }
}
