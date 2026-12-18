import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/syntactic_entity.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:collection/collection.dart';
import 'package:drift_dev/src/analysis/resolver/shared/data_class.dart';
import 'package:sqlparser/sqlparser.dart' as sql;

import '../../driver/error.dart';
import '../../results/results.dart';
import '../intermediate_state.dart';
import '../resolver.dart';
import 'column.dart';
import 'helper.dart';

final class DartTableResolver
    extends TwoStageElementResolver<DiscoveredDartTable> {
  DartTableResolver(super.file, super.discovered, super.resolver, super.state);

  @override
  Future<PendingDriftElement> buildPending() async {
    final element = discovered.dartElement;

    final pendingColumns = (await _parseColumns(element)).toList();
    final columns = [for (final column in pendingColumns) column.column];
    final hasColumnPrimaryKey = columns.any(
      (col) => col.constraints.any((e) => e is PrimaryKeyColumn),
    );
    final primaryKey = await _readPrimaryKey(element, columns);
    final uniqueKeys = await _readUniqueKeys(element, columns);

    final dataClassInfo = await DataClassInformation.resolve(
      this,
      columns,
      element,
    );

    final customConstraints = await _readCustomConstraints(
      columns,
      element,
      primaryKey != null || hasColumnPrimaryKey,
    );

    final table = DriftTable(
      resolver.ownElementId,
      DriftDeclaration.dartElement(element),
      columns: columns,
      references: resolver.references,
      nameOfRowClass:
          dataClassInfo.enforcedName ??
          dataClassNameForClassName(element.name!),
      interfacesForRowClass: dataClassInfo.interfaces,
      nameOfCompanionClass: dataClassInfo.companionName,
      existingRowClass: dataClassInfo.existingClass,
      customParentClass: dataClassInfo.extending,
      baseDartName: element.name!,
      tableConstraints: [
        if (primaryKey != null)
          PrimaryKeyColumns(primaryKey, fromCustomConstraints: false)
        else
          ?customConstraints.primaryKey,
        for (final uniqueKey in uniqueKeys ?? const <Set<DriftColumn>>[])
          UniqueColumns(uniqueKey),
      ],
      overrideTableConstraints: customConstraints.constraints,
      withoutRowId: await _overrideWithoutRowId(element) ?? false,
      strict: await _isStrict(element) ?? false,
      attachedIndices: [for (final id in discovered.attachedIndices) id.name],
    );

    return PendingDriftElement(
      element: table,
      resolve: (dependencies) {
        for (final column in pendingColumns) {
          column.completeConstraints(dependencies);
        }
        customConstraints.validate(dependencies);

        final columnsWithPrimaryKeyConstraint = columns
            .where((c) => c.constraints.any((e) => e is PrimaryKeyColumn))
            .length;
        if (primaryKey != null && columnsWithPrimaryKeyConstraint > 0) {
          reportError(
            DriftAnalysisError.forDartElement(
              element,
              "Tables can't override primaryKey and use autoIncrement()",
            ),
          );
        }

        if (columnsWithPrimaryKeyConstraint > 1) {
          reportError(
            DriftAnalysisError.forDartElement(
              element,
              'More than one column uses autoIncrement(). This would require '
              'multiple primary keys, which is not supported.',
            ),
          );
        }

        if (primaryKey != null &&
            primaryKey.length == 1 &&
            primaryKey.first.constraints.contains(const UniqueColumn())) {
          reportError(
            DriftAnalysisError.forDartElement(
              element,
              'Primary key column cannot have UNIQUE constraint',
            ),
          );
        }

        if (uniqueKeys != null &&
            uniqueKeys.any(
              (key) =>
                  uniqueKeys.length == 1 &&
                  key.first.constraints.contains(const UniqueColumn()),
            )) {
          reportError(
            DriftAnalysisError.forDartElement(
              element,
              'Column provided in a single-column uniqueKey set already has a '
              'column-level UNIQUE constraint',
            ),
          );
        }

        if (uniqueKeys != null &&
            primaryKey != null &&
            uniqueKeys.any(
              (unique) => const SetEquality().equals(unique, primaryKey),
            )) {
          reportError(
            DriftAnalysisError.forDartElement(
              element,
              'The uniqueKeys override contains the primary key, which is '
              'already unique by default.',
            ),
          );
        }

        if (!table.strict &&
            table.columns.any(
              (c) => switch (c.sqlType) {
                ColumnDriftType(:final builtin) => builtin == BuiltinType.any,
                ColumnCustomType() => false,
              },
            )) {
          reportError(
            DriftAnalysisError.forDartElement(
              element,
              'The `ANY` type is only meaningful for `STRICT` tables. '
              'Override `bool get isStrict => true;` to use the `ANY` type.',
            ),
          );
        }
      },
    );
  }

  Future<Set<DriftColumn>?> _readPrimaryKey(
    ClassElement element,
    List<DriftColumn> columns,
  ) async {
    final primaryKeyGetter = element.lookUpGetter(
      name: 'primaryKey',
      library: element.library,
    );

    if (primaryKeyGetter == null || primaryKeyGetter.isFromDefaultTable) {
      // resolved primaryKey is from the Table dsl superclass. That means there
      // is no primary key
      return null;
    }

    final ast =
        await resolver.driver.backend.loadElementDeclaration(primaryKeyGetter)
            as MethodDeclaration;
    final body = ast.body;
    if (body is! ExpressionFunctionBody) {
      reportError(
        DriftAnalysisError.forDartElement(
          primaryKeyGetter,
          'This must return a set literal using the => syntax!',
        ),
      );
      return null;
    }
    final expression = body.expression;
    final parsedPrimaryKey = <DriftColumn>{};

    if (expression is SetOrMapLiteral) {
      for (final entry in expression.elements) {
        if (entry is Identifier) {
          final column = columns.singleWhereOrNull(
            (column) => column.nameInDart == entry.name,
          );
          if (column == null) {
            reportError(
              DriftAnalysisError.inDartAst(
                primaryKeyGetter,
                entry,
                'Column not found in this table',
              ),
            );
          } else {
            parsedPrimaryKey.add(column);
          }
        } else {
          print('Unexpected entry in expression.elements: $entry');
        }
      }
    } else {
      reportError(
        DriftAnalysisError.forDartElement(
          primaryKeyGetter,
          'This must return a set literal!',
        ),
      );
    }

    return parsedPrimaryKey;
  }

  Future<List<Set<DriftColumn>>?> _readUniqueKeys(
    ClassElement element,
    List<DriftColumn> columns,
  ) async {
    final uniqueKeyGetter = element.lookUpGetter(
      name: 'uniqueKeys',
      library: element.library,
    );

    if (uniqueKeyGetter == null || uniqueKeyGetter.isFromDefaultTable) {
      // resolved uniqueKeys is from the Table dsl superclass. That means there
      // is no unique key list
      return null;
    }

    final ast =
        await resolver.driver.backend.loadElementDeclaration(uniqueKeyGetter)
            as MethodDeclaration;
    final body = ast.body;
    if (body is! ExpressionFunctionBody) {
      reportError(
        DriftAnalysisError.forDartElement(
          uniqueKeyGetter,
          'This must return a list of set literal using the => syntax!',
        ),
      );
      return null;
    }
    final expression = body.expression;
    final parsedUniqueKeys = <Set<DriftColumn>>[];

    if (expression is ListLiteral) {
      for (final keySet in expression.elements) {
        if (keySet is SetOrMapLiteral) {
          final uniqueKey = <DriftColumn>{};
          for (final entry in keySet.elements) {
            if (entry is Identifier) {
              final column = columns.singleWhereOrNull(
                (column) => column.nameInDart == entry.name,
              );
              if (column == null) {
                reportError(
                  DriftAnalysisError.inDartAst(
                    uniqueKeyGetter,
                    entry,
                    'Column not found in this table',
                  ),
                );
              } else {
                uniqueKey.add(column);
              }
            } else {
              print('Unexpected entry in expression.elements: $entry');
            }
          }
          parsedUniqueKeys.add(uniqueKey);
        } else {
          reportError(
            DriftAnalysisError.forDartElement(
              uniqueKeyGetter,
              'This must return a set list literal!',
            ),
          );
        }
      }
    } else {
      reportError(
        DriftAnalysisError.forDartElement(
          uniqueKeyGetter,
          'This must return a set list literal!',
        ),
      );
    }

    return parsedUniqueKeys;
  }

  Future<bool?> _booleanGetter(ClassElement element, String name) async {
    final getter = element.lookUpGetter(name: name, library: element.library);

    // Was the getter overridden at all?
    if (getter == null || getter.isFromDefaultTable) return null;

    final ast =
        await resolver.driver.backend.loadElementDeclaration(getter)
            as MethodDeclaration;
    final expr = returnExpressionOfMethod(ast);

    if (expr == null) return null;

    if (expr is BooleanLiteral) {
      return expr.value;
    } else {
      reportError(
        DriftAnalysisError.forDartElement(
          getter,
          'This must directly return a boolean literal.',
        ),
      );
    }

    return null;
  }

  Future<bool?> _overrideWithoutRowId(ClassElement element) async {
    return await _booleanGetter(element, 'withoutRowId');
  }

  Future<bool?> _isStrict(ClassElement element) async {
    return await _booleanGetter(element, 'isStrict');
  }

  Future<Iterable<PendingColumnInformation>> _parseColumns(
    ClassElement element,
  ) async {
    // Returns true if the given field is a column defined as a getter
    bool isGetterColumn(FieldElement e) {
      return isColumn(e.type) && e.getter != null;
    }

    // Returns true if the given field is a column defined as a late final variable declaration
    Future<bool> isLateFinalColumn(FieldElement e) async {
      final isLateFinalField = e.isLate && e.isFinal && e.getter != null;
      if (!isLateFinalField) return false;

      if (isColumn(e.type)) {
        return true;
      } else {
        if (isColumnBuilder(e.type)) {
          // When defining a column with a declaration it's possible that the user
          // forgot to add an extra pair of parentheses at the end.
          // In that case, field would be a `ColumnBuilder` instead of a `Column`.
          // We should warn the user about this.
          // To print a detailed error message we will resolve the element to
          // get the entire field declaration.
          final declaration =
              (await resolver.driver.backend.loadElementDeclaration(
                    e.baseElement,
                  )
                  as VariableDeclaration);
          reportError(
            DriftAnalysisError.inDartAst(
              declaration.declaredFragment!.element,
              declaration.endToken,
              '\nIt seems that you forgot to initialize the `${e.getter?.name}` column on the `${element.name}` table.\n'
              'Solution: Add an extra pair of parentheses at the end of the column: `$declaration()`.',
            ),
          );
        }
        return false;
      }
    }

    final Set<String> columnNames = {};
    for (final element
        in element.allSupertypes
            .map((t) => t.element)
            .followedBy([element])
            .expand((e) => e.fields)) {
      if (isGetterColumn(element) || await isLateFinalColumn(element)) {
        columnNames.add(element.name!);
      }
    }

    final fields = columnNames
        .map((name) {
          final getter = element.lookUpGetter(
            name: name,
            library: element.library,
          );
          return getter!.variable;
        })
        .nonNulls
        .toList();
    final all = <Element, String>{
      for (final entry in fields) entry.getter ?? entry: entry.name!,
    };

    final results = <PendingColumnInformation>[];
    for (final field in fields) {
      final ColumnDeclaration node;
      final PendingColumnInformation? column;
      if (field.getter!.isOriginVariable) {
        node = ColumnDeclaration(
          await resolver.driver.backend.loadElementDeclaration(
                field.baseElement,
              )
              as VariableDeclaration,
          null,
        );
        column = await _parseColumn(node, field.baseElement, all);
      } else {
        node = ColumnDeclaration(
          null,
          await resolver.driver.backend.loadElementDeclaration(field.getter!)
              as MethodDeclaration,
        );

        column = await _parseColumn(node, field.getter!, all);
      }

      if (column != null) {
        results.add(column);
      }
    }

    return results.whereType();
  }

  Future<PendingColumnInformation?> _parseColumn(
    ColumnDeclaration declaration,
    Element element,
    Map<Element, String> allColumns,
  ) async {
    return ColumnParser(this, allColumns).parse(declaration, element);
  }

  /// Resolves custom constraints from the `customConstraints` getter.
  ///
  /// Returns the custom constraints and a validation function to run once
  /// dependencies have been resolved.
  Future<_ParsedTableConstraints> _readCustomConstraints(
    List<DriftColumn> localColumns,
    ClassElement element,
    bool hasPrimaryKey,
  ) async {
    final customConstraints = element.lookUpGetter(
      name: 'customConstraints',
      library: element.library,
    );

    if (customConstraints == null || customConstraints.isFromDefaultTable) {
      // Does not define custom constraints
      return const _ParsedTableConstraints.empty();
    }

    final ast =
        await resolver.driver.backend.loadElementDeclaration(customConstraints)
            as MethodDeclaration;
    final body = ast.body;
    if (body is! ExpressionFunctionBody) {
      reportError(
        DriftAnalysisError.forDartElement(
          customConstraints,
          'This must return a list literal with the => syntax',
        ),
      );
      return const _ParsedTableConstraints.empty();
    }
    final expression = body.expression;
    PrimaryKeyColumns? primaryKey;
    final foundConstraints = <String>[];
    final foundConstraintSources = <SyntacticEntity>[];
    final validators = <void Function(ResolvedDependencies)>[];

    if (expression is ListLiteral) {
      for (final entry in expression.elements) {
        if (entry case StringLiteral(:final stringValue?)) {
          foundConstraints.add(stringValue);
          foundConstraintSources.add(entry);
        } else {
          reportError(
            DriftAnalysisError.inDartAst(
              element,
              entry,
              'Drift can only verify custom constraints set as constant string literals.',
            ),
          );
        }
      }
    } else {
      reportError(
        DriftAnalysisError.forDartElement(
          customConstraints,
          'This must return a list literal!',
        ),
      );
    }

    DriftColumn? findLocalColumn(sql.Reference ref) {
      return localColumns.firstWhereOrNull(
        (c) => c.hasEqualSqlName(ref.columnName),
      );
    }

    void reportMissingColumns(
      SyntacticEntity source,
      Iterable<sql.Reference> missing,
    ) {
      if (missing.isNotEmpty) {
        reportError(
          DriftAnalysisError.inDartAst(
            element,
            source,
            'Columns ${missing.join(', ')} don\'t exist locally.',
          ),
        );
      }
    }

    // Try to parse these constraints and emit warnings
    final engine = resolver.driver.newSqlEngine();
    for (var i = 0; i < foundConstraintSources.length; i++) {
      final parsed = engine
          .parse(sql.ParserEntrypoint.tableConstraint, foundConstraints[i])
          .rootNode;
      final source = foundConstraintSources[i];

      if (parsed is sql.InvalidStatement) {
        reportError(
          DriftAnalysisError.inDartAst(
            customConstraints,
            source,
            'Could not parse this table constraint',
          ),
        );
      } else if (parsed is sql.KeyClause) {
        final resolvedColumns = <DriftColumn>{};
        final unresolvedColumns = <sql.Reference>[];
        for (final sql.IndexedColumn(:columnReference) in parsed.columns) {
          if (columnReference != null) {
            if (findLocalColumn(columnReference) case final driftColumn?) {
              resolvedColumns.add(driftColumn);
            } else {
              unresolvedColumns.add(columnReference);
            }
          }
        }

        // Check that referenced columns exist locally
        reportMissingColumns(source, unresolvedColumns);

        if (parsed.isPrimaryKey) {
          if (hasPrimaryKey) {
            reportError(
              DriftAnalysisError.inDartAst(
                element,
                source,
                'This table already has a primary key declaration.',
              ),
            );
          }

          hasPrimaryKey = true;
          primaryKey = PrimaryKeyColumns(
            resolvedColumns,
            fromCustomConstraints: true,
          );
        }
      } else if (parsed is sql.ForeignKeyTableConstraint) {
        // Check that the columns exist locally
        final missingLocals = parsed.columns.where(
          (e) => findLocalColumn(e) == null,
        );
        reportMissingColumns(source, missingLocals);

        // Also see if we can resolve the referenced table.
        final clause = parsed.clause;
        final tableDep = await resolveSqlReferenceOrReportError(
          clause.foreignTable.tableName,
          (msg) => DriftAnalysisError.inDartAst(element, source, msg),
          enforceKind: DriftElementKind.table,
        );

        if (tableDep != null) {
          validators.add((deps) {
            final table = deps.resolve(tableDep) as DriftTable;
            final missingColumns = clause.columnNames
                .map((e) => e.columnName)
                .where((e) => !table.columnBySqlName.containsKey(e));

            if (missingColumns.isNotEmpty) {
              reportError(
                DriftAnalysisError.inDartAst(
                  element,
                  source,
                  'Columns ${missingColumns.join(', ')} not found in table `${table.schemaName}`.',
                ),
              );
            }
          });
        }
      }
    }

    return _ParsedTableConstraints(
      constraints: foundConstraints,
      primaryKey: primaryKey,
      validators: validators,
    );
  }
}

/// Wraps the declaration of a column in a Dart table class as either a
/// [VariableDeclaration] or a [MethodDeclaration].
///
/// This allows us to abstract over the different ways in which a column can be
/// declared in Drift.
///
/// e.g. VariableDeclaration:
/// ```dart
/// late final count = integer()();
/// ```
///
/// e.g. MethodDeclaration:
/// ```dart
/// IntColumn get count => integer()();
/// ```
///
///
class ColumnDeclaration {
  final VariableDeclaration? variable;
  final MethodDeclaration? method;

  ColumnDeclaration(this.variable, this.method)
    : assert(variable != null || method != null);

  Expression? get expression {
    if (method != null) {
      final body = method!.body;
      if (body is! ExpressionFunctionBody) {
        return null;
      }
      return body.expression;
    } else {
      return variable?.initializer;
    }
  }

  String get lexemeName {
    if (method != null) {
      return method!.name.lexeme;
    } else {
      return variable!.name.lexeme;
    }
  }

  Comment? get documentationComment {
    if (method != null) {
      return method!.documentationComment;
    } else {
      return variable!.documentationComment;
    }
  }
}

final class _ParsedTableConstraints {
  final List<String> constraints;

  /// The declared primary key constraint.
  final PrimaryKeyColumns? primaryKey;

  final List<void Function(ResolvedDependencies)> validators;

  _ParsedTableConstraints({
    required this.constraints,
    required this.primaryKey,
    this.validators = const [],
  });

  const _ParsedTableConstraints.empty()
    : constraints = const [],
      primaryKey = null,
      validators = const [];

  void validate(ResolvedDependencies dependencies) {
    for (final validator in validators) {
      validator(dependencies);
    }
  }
}
