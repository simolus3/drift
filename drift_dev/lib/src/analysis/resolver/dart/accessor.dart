import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:collection/collection.dart';
import 'package:drift_dev/src/analysis/resolver/shared/column_name.dart';

import '../../driver/error.dart';
import '../../results/results.dart';
import '../intermediate_state.dart';
import '../resolver.dart';
import 'helper.dart';

final class DartAccessorResolver
    extends TwoStageElementResolver<DiscoveredBaseAccessor> {
  DartAccessorResolver(
    super.file,
    super.discovered,
    super.resolver,
    super.state,
  );

  @override
  Future<PendingDriftElement> buildPending() async {
    final tableDependencies = <DependencyToken>[];
    final viewDependencies = <DependencyToken>[];
    final tables = <DriftTable>[];
    final views = <DriftView>[];
    final includes = <Uri>[];
    final queries = <QueryOnAccessor>[];

    final annotation = discovered.annotation;
    final element = discovered.dartElement;

    List<DartObject> readList(String name) {
      final rawTablesOrNull = annotation.getField(name)?.toListValue();
      if (rawTablesOrNull == null) {
        final annotationName =
            annotation.type?.nameIfInterfaceType ?? 'DriftDatabase';

        reportError(
          DriftAnalysisError.forDartElement(
            element,
            'Could not read $name from @$annotationName annotation! \n'
            'Please make sure that all table classes exist.',
          ),
        );

        return const [];
      } else {
        return rawTablesOrNull;
      }
    }

    for (final tableType in readList('tables')) {
      final dartType = tableType.toTypeValue();

      if (dartType is! InterfaceType) {
        reportError(
          DriftAnalysisError.forDartElement(
            element,
            'Could not read table from '
            '`${dartType?.getDisplayString()}`, it needs '
            'to reference a table class.',
          ),
        );
        continue;
      }

      final table = await resolveDartReferenceOrReportError(
        dartType.element,
        (msg) => DriftAnalysisError.forDartElement(element, msg),
        enforceKind: DriftElementKind.table,
      );
      if (table != null) {
        tableDependencies.add(table);
      }
    }

    for (final viewType in readList('views')) {
      final dartType = viewType.toTypeValue();

      if (dartType is! InterfaceType) {
        reportError(
          DriftAnalysisError.forDartElement(
            element,
            'Could not read view from '
            '`${dartType?.getDisplayString()}`, it needs '
            'to reference a view class.',
          ),
        );
        continue;
      }

      final view = await resolveDartReferenceOrReportError(
        dartType.element,
        (msg) => DriftAnalysisError.forDartElement(element, msg),
        enforceKind: DriftElementKind.view,
      );
      if (view != null) {
        viewDependencies.add(view);
      }
    }

    for (final include in annotation.getField('include')!.toSetValue()!) {
      final value = include.toStringValue()!;
      final import = Uri.tryParse(value);

      if (import == null) {
        reportError(
          DriftAnalysisError.forDartElement(
            element,
            '`$value` is not a valid URI to include',
          ),
        );
      } else {
        includes.add(import);

        final resolved = await resolver.driver.findLocalElements(
          discovered.ownId.libraryUri.resolveUri(import),
        );
        if (!resolved.isValidImport) {
          reportError(
            DriftAnalysisError.forDartElement(
              element,
              '`$value` could not be imported',
            ),
          );
        }
      }
    }

    final rawQueries = annotation.getField('queries')!.toMapValue()!;
    rawQueries.forEach((key, value) {
      final keyStr = SqlName(key!.toStringValue()!);
      final valueStr = value!.toStringValue()!;

      queries.add(QueryOnAccessor(keyStr, valueStr));
    });

    void completeTablesAndViews(ResolvedDependencies deps) {
      for (final table in tableDependencies) {
        tables.add(deps.resolve(table) as DriftTable);
      }
      for (final view in viewDependencies) {
        views.add(deps.resolve(view) as DriftView);
      }
    }

    final declaration = DriftDeclaration.dartElement(element);
    if (discovered.isDatabase) {
      final accessors = <DependencyToken>[];
      final resolvedAccessors = <DatabaseAccessor>[];
      final rawDaos = annotation.getField('daos')?.toListValue() ?? const [];
      for (final value in rawDaos) {
        final type = value.toTypeValue()!;

        if (type is! InterfaceType) {
          reportError(
            DriftAnalysisError.forDartElement(
              element,
              'Could not read referenced DAO from '
              '`${type.getDisplayString()}`, it needs '
              'to reference an accessor class.',
            ),
          );
          continue;
        }

        final dao = await resolveDartReferenceOrReportError(
          type.element,
          (msg) => DriftAnalysisError.forDartElement(element, msg),
          enforceKind: DriftElementKind.databaseAccessor,
        );
        if (dao != null) accessors.add(dao);
      }

      final db = DriftDatabase(
        id: resolver.ownElementId,
        declaration: declaration,
        declaredTables: tables,
        declaredViews: views,
        declaredIncludes: includes,
        declaredQueries: queries,
        schemaVersion: await _readSchemaVersion(),
        accessors: resolvedAccessors,
        hasConstructorArgumentForConnection:
            _hasConstructorWithDatabaseConnection(),
      );
      return PendingDriftElement(
        element: db,
        resolve: (deps) {
          completeTablesAndViews(deps);

          for (final accessor in accessors) {
            resolvedAccessors.add(deps.resolve(accessor) as DatabaseAccessor);
          }
        },
      );
    } else {
      final dbType = element.allSupertypes.firstWhereOrNull(
        (i) => i.element.name == 'DatabaseAccessor',
      );

      // inherits from DatabaseAccessor<T>, we want to know which T

      final dbImpl =
          dbType?.typeArguments.single ??
          element.library.typeProvider.dynamicType;
      if (dbImpl is DynamicType) {
        reportError(
          DriftAnalysisError.forDartElement(
            element,
            'This class must inherit from DatabaseAccessor<T>, where T is an '
            'actual type of a database.',
          ),
        );
      }

      final accessor = DatabaseAccessor(
        id: resolver.ownElementId,
        declaration: declaration,
        declaredTables: tables,
        declaredViews: views,
        declaredIncludes: includes,
        declaredQueries: queries,
        ownType: AnnotatedDartCode.type(element.thisType),
        databaseClass: AnnotatedDartCode.type(dbImpl),
      );
      return PendingDriftElement(
        element: accessor,
        resolve: completeTablesAndViews,
      );
    }
  }

  Future<int?> _readSchemaVersion() async {
    final element = discovered.dartElement.thisType
        .getGetter('schemaVersion')
        ?.variable;
    if (element == null) return null;

    try {
      if (element.isOriginGetterSetter) {
        // Getter, read from `=>` body if possible.
        final expr = returnExpressionOfMethod(
          await resolver.driver.backend.loadElementDeclaration(element.getter!)
              as MethodDeclaration,
        );
        return _parseSchemaVersion(expr);
      } else {
        final astField =
            await resolver.driver.backend.loadElementDeclaration(element)
                as VariableDeclaration;

        return _parseSchemaVersion(astField.initializer);
      }
    } catch (e, s) {
      resolver.driver.backend.log.warning(
        'Could not read schemaVersion from $element',
        e,
        s,
      );
    }
    return null;
  }

  int? _parseSchemaVersion(Expression? expr) {
    return switch (expr) {
      IntegerLiteral(:final value) => value,
      Identifier() => _parseSchemaVersionFromConstant(expr.element),
      _ => null,
    };
  }

  int? _parseSchemaVersionFromConstant(Element? element) {
    if (element?.nonSynthetic case final FieldElement field) {
      final value = field.computeConstantValue();
      if (value?.toIntValue() case final value?) {
        return value;
      }
    }
    return null;
  }

  bool _hasConstructorWithDatabaseConnection() {
    final constructor = discovered.dartElement.unnamedConstructor;
    if (constructor == null) {
      return false;
    }
    if (constructor.formalParameters.length != 1) {
      return false;
    }

    final [param] = constructor.formalParameters;
    if (param.isNamed) {
      return false;
    }

    // Assume a matching type if a single-argument constructor is given.
    return true;
  }
}
