/// @docImport 'package:drift/drift.dart' show TableIndex;
library;

import 'package:analyzer/dart/ast/ast.dart' as dart;
import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/dart/element/visitor2.dart';
import 'package:source_gen/source_gen.dart';
import 'package:source_span/source_span.dart';
import 'package:sqlparser/sqlparser.dart' hide AnalysisError;

import '../backend.dart';
import '../driver/driver.dart';
import '../driver/error.dart';
import '../driver/state.dart';
import '../results/element.dart';
import 'dart/helper.dart';
import 'intermediate_state.dart';

/// Finds the name and kind (e.g. table, view, database, index, ...) of entries
/// defined in a given file.
class DiscoverStep {
  final DriftAnalysisDriver _driver;
  final FileState _file;

  DiscoverStep(this._driver, this._file);

  DriftElementId _id(String name) => DriftElementId(_file.ownUri, name);

  List<DiscoveredElement> _checkForDuplicates(List<DiscoveredElement> source) {
    final ids = <DriftElementId>{};
    final sourceElementNames = <String>{};
    final result = <DiscoveredElement>[];

    for (final found in source) {
      if (ids.add(found.ownId)) {
        if (found case DiscoveredDartElement(:final dartElementName?)) {
          if (!sourceElementNames.add(dartElementName)) {
            _file.errorsDuringDiscovery.add(
              .forDartElement(
                found.dartElement,
                'This defines multiple elements considered by drift, which is '
                'ambiguous. ',
              ),
            );

            continue;
          }
        }

        result.add(found);
      } else {
        final DriftAnalysisError error;

        final msg =
            'This file already defines an element named `${found.ownId.name}`';

        if (found is DiscoveredDriftElement) {
          error = DriftAnalysisError.inDriftFile(found.sqlNode, msg);
        } else if (found is DiscoveredDartElement) {
          error = DriftAnalysisError.forDartElement(found.dartElement, msg);
        } else {
          error = DriftAnalysisError(null, msg);
        }

        _file.errorsDuringDiscovery.add(error);
        continue;
      }
    }

    return result;
  }

  Future<void> discover({required bool warnIfFileDoesntExist}) async {
    final extension = _file.extension;
    _file.discovery = UnknownFile();

    switch (extension) {
      case '.dart':
        LibraryElement library;
        try {
          library = await _driver.backend.readDart(_file.ownUri);
        } catch (e) {
          if (e is! NotALibraryException && warnIfFileDoesntExist) {
            // Backends are supposed to throw NotALibraryExceptions if the
            // library is a part file. For other exceptions, we better report
            // the error.
            _driver.backend.log.warning(
              'Could not resolve Dart library ${_file.ownUri}',
              e,
            );
          }

          _file.discovery = NotADartLibrary();
          break;
        }
        final finder = _FindDartElements(
          this,
          library,
          await _driver.knownTypes,
        );
        await finder.find();

        _file.errorsDuringDiscovery.addAll(finder.errors);
        _file.discovery = DiscoveredDartLibrary(
          library,
          _checkForDuplicates(finder.found),
          finder.imports,
        );
        break;
      case '.drift':
      case '.moor':
        final engine = _driver.newSqlEngine();
        final pendingElements = <DiscoveredDriftElement>[];

        SourceFile contents;
        try {
          final stringContents = await _driver.backend.readAsString(
            _file.ownUri,
          );
          contents = SourceFile.fromString(stringContents, url: _file.ownUri);
        } catch (e, s) {
          _driver.backend.log.fine(
            'Could not read drift sources ${_file.ownUri}',
            e,
            s,
          );
          _file.discovery = NoSuchFile();
          break;
        }

        final parsed = engine.parseSpan(
          ParserEntrypoint.driftFile,
          contents.span(0),
        );
        for (final error in parsed.errors) {
          _file.errorsDuringDiscovery.add(
            DriftAnalysisError(error.token.span, error.message),
          );
        }

        final ast = parsed.rootNode;
        final imports = <DriftFileImport>[];

        var specialQueryNameCount = 0;

        for (final node in ast.childNodes) {
          if (node is ImportStatement) {
            final uri = _driver.backend.resolveUri(
              _file.ownUri,
              node.importedFile,
            );

            imports.add(DriftFileImport(node, uri));
          } else if (node is TableInducingStatement) {
            pendingElements.add(
              DiscoveredDriftTable(
                _id(node.createdName),
                DriftElementKind.table,
                node,
              ),
            );
          } else if (node is CreateViewStatement) {
            pendingElements.add(
              DiscoveredDriftView(
                _id(node.createdName),
                DriftElementKind.view,
                node,
              ),
            );
          } else if (node is CreateIndexStatement) {
            pendingElements.add(
              DiscoveredDriftIndex(
                _id(node.indexName),
                DriftElementKind.dbIndex,
                node,
              ),
            );
          } else if (node is CreateTriggerStatement) {
            pendingElements.add(
              DiscoveredDriftTrigger(
                _id(node.triggerName),
                DriftElementKind.trigger,
                node,
              ),
            );
          } else if (node is DeclaredStatement) {
            String name;

            final declaredName = node.identifier;
            if (declaredName is SimpleName) {
              name = declaredName.name;
            } else {
              name = '\$drift_${specialQueryNameCount++}';
            }

            pendingElements.add(
              DiscoveredDriftStatement(
                _id(name),
                DriftElementKind.definedQuery,
                node,
              ),
            );
          }
        }

        _file.discovery = DiscoveredDriftFile(
          originalSource: contents,
          ast: ast,
          imports: imports,
          locallyDefinedElements: _checkForDuplicates(pendingElements),
        );
        break;
    }
  }
}

class _FindDartElements extends RecursiveElementVisitor2<void> {
  final DiscoverStep _discoverStep;
  final LibraryElement _library;

  final List<DriftImport> imports = [];

  final TypeChecker _isTable,
      _isTableIndex,
      _isView,
      _isTableInfo,
      _isDatabase,
      _isDao;

  final List<Future<void>> _pendingWork = [];

  final errors = <DriftAnalysisError>[];
  final found = <DiscoveredElement>[];

  _FindDartElements(
    this._discoverStep,
    this._library,
    KnownDriftTypes knownTypes,
  ) : _isTable = _checker(knownTypes.tableType),
      _isTableIndex = _checker(knownTypes.tableIndexType),
      _isView = _checker(knownTypes.viewType),
      _isTableInfo = _checker(knownTypes.tableInfoType),
      _isDatabase = _checker(knownTypes.driftDatabase),
      _isDao = _checker(knownTypes.driftAccessor);

  static TypeChecker _checker(InterfaceType type) {
    // Workaround for https://github.com/dart-lang/build/issues/3796, the
    // analysis sessions for _knownTypes and this type might be different.
    final uri = type.element.library.uri;
    return TypeChecker.fromUrl(uri.replace(fragment: type.element.name));
  }

  Future<void> find() async {
    visitLibraryElement(_library);
    await Future.wait(_pendingWork);
  }

  bool _isDslTable(ClassElement element) {
    // check if the table inherits from the drift table class. The !isExactly
    // check is here because we run this generator on drift itself and we get
    // weird errors for the Table class itself. In weird cases where we iterate
    // over generated code (standalone tool), don't report existing
    // implementations as tables.
    return _isTable.isAssignableFrom(element) &&
        !_isTable.isExactly(element) &&
        !_isTableInfo.isAssignableFrom(element) &&
        // Temporary workaround until https://github.com/dart-lang/source_gen/pull/628
        // gets merged.
        !element.mixins.any((e) => e.nameIfInterfaceType == 'TableInfo');
  }

  bool _isDslView(ClassElement element) {
    return _isView.isAssignableFrom(element) && !_isView.isExactly(element);
  }

  @override
  void visitClassElement(ClassElement element) {
    // Check if this class declares a database or a database accessor.
    final firstDb = _isDatabase.firstAnnotationOf(element);
    final firstDao = _isDao.firstAnnotationOf(element);
    final id = _discoverStep._id(element.name!);

    if (firstDb != null) {
      found.add(DiscoveredBaseAccessor(id, element, firstDb, true));
    } else if (firstDao != null) {
      found.add(DiscoveredBaseAccessor(id, element, firstDao, false));
    }

    if (_isDslTable(element)) {
      // Ignore "abstract tables" (i.e. table classes with abstract methods)
      final declaresAbstractMethod = element.methods
          .cast<ExecutableElement>()
          .followedBy(element.getters)
          .any((e) => e.isAbstract);
      if (!declaresAbstractMethod) {
        _pendingWork.add(
          Future.sync(() async {
            final name = await _sqlNameOfTable(element);
            final id = _discoverStep._id(name);
            final attachedIndices = <DriftElementId>[];

            for (final (annotation, indexId) in _tableIndexAnnotation(
              element,
            )) {
              attachedIndices.add(indexId);
              found.add(DiscoveredDartIndex(indexId, element, id, annotation));
            }

            found.add(DiscoveredDartTable(id, element, attachedIndices));
          }),
        );
      }
    } else if (_isDslView(element)) {
      final annotation = _driftViewAnnotation(element);
      final name =
          annotation?.getField('name')?.toStringValue() ??
          _defaultNameForTableOrView(element);
      final id = _discoverStep._id(name);

      found.add(DiscoveredDartView(id, element, annotation));
    }

    super.visitClassElement(element);
  }

  void _handleImportOrExport(LibraryElement? imported, bool isExported) {
    if (imported != null && !imported.isInSdk) {
      _pendingWork.add(
        Future(() async {
          final uri = await _discoverStep._driver.backend.uriOfDart(imported);
          imports.add((uri: uri, transitive: isExported));
        }),
      );
    }
  }

  @override
  void visitLibraryElement(LibraryElement element) {
    for (final fragment in element.fragments) {
      for (final export in fragment.libraryExports) {
        _handleImportOrExport(export.exportedLibrary, true);
      }

      for (final import in fragment.libraryImports) {
        _handleImportOrExport(import.importedLibrary, false);
      }
    }

    super.visitLibraryElement(element);
  }

  String _defaultNameForTableOrView(ClassElement definingElement) {
    return _discoverStep._driver.options.caseFromDartToSql.apply(
      definingElement.name!,
    );
  }

  /// Finds a [TableIndex] annotations on the [table].
  Iterable<(ElementAnnotation, DriftElementId)> _tableIndexAnnotation(
    ClassElement table,
  ) sync* {
    for (final annotation in table.metadata.annotations) {
      final computed = annotation.computeConstantValue();
      final type = computed?.type;

      if (computed != null &&
          type != null &&
          _isTableIndex.isExactlyType(type)) {
        final sql = computed.getField('createIndexStatement')?.toStringValue();
        String? indexName;
        if (sql != null) {
          final engine = _discoverStep._driver.newSqlEngine();
          final result = engine.parse(ParserEntrypoint.statement, sql);
          if (result.rootNode case CreateIndexStatement stmt) {
            indexName = stmt.createdName;
          }
        }

        yield (
          annotation,
          _discoverStep._id(
            indexName ?? computed.getField('name')?.toStringValue() ?? '',
          ),
        );
      }
    }
  }

  DartObject? _driftViewAnnotation(ClassElement view) {
    for (final annotation in view.metadata.annotations) {
      final computed = annotation.computeConstantValue();
      final annotationClass = computed!.type!.nameIfInterfaceType;

      if (annotationClass == 'DriftView') {
        return computed;
      }
    }

    return null;
  }

  /// Obtains the SQL schema name of a Dart-defined table.
  ///
  /// By default, we use the `snake_case` transformation of the classes' name.
  /// E.g. a class `class TrackedUsers extends Table` will yield a SQL table
  /// named `tracked_user`.
  /// The default behavior can be overridden by declaring a getter named
  /// `tableName` returning a direct string literal.
  Future<String> _sqlNameOfTable(ClassElement table) async {
    final defaultName = _defaultNameForTableOrView(table);

    final tableNameGetter = table.lookUpGetter(
      name: 'tableName',
      library: _library,
    );
    if (tableNameGetter == null ||
        tableNameGetter.isFromDefaultTable ||
        tableNameGetter.isAbstract) {
      // class does not override tableName, so fall back to the default case.
      return defaultName;
    }

    final node = await _discoverStep._driver.backend.loadElementDeclaration(
      tableNameGetter,
    );
    final returnExpr = returnExpressionOfMethod(node as dart.MethodDeclaration);

    const message =
        'This getter must directly return a string literal with the `=>` syntax';

    if (returnExpr == null) {
      errors.add(DriftAnalysisError.forDartElement(tableNameGetter, message));
      return defaultName;
    }

    final value = (returnExpr is dart.StringLiteral)
        ? returnExpr.stringValue
        : null;
    if (value == null) {
      errors.add(DriftAnalysisError.forDartElement(tableNameGetter, message));
      return defaultName;
    }

    return value;
  }
}
