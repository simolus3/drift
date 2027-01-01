import 'package:analyzer/dart/element/element.dart';
import 'package:path/path.dart' show url;

import '../analysis/results/dart.dart';
import '../utils/string_escaper.dart';
import 'writer.dart';

abstract interface class ImportManager {
  String? prefixFor(Uri definitionUri, String elementName);
}

class ImportManagerForPartFiles implements ImportManager {
  final LibraryElement mainLibrary;
  final Uri _mainUri;
  final List<LibraryImport> _imports;

  ImportManagerForPartFiles(this.mainLibrary)
    : _mainUri = mainLibrary.importUri,
      _imports = [
        for (final fragment in mainLibrary.fragments)
          ...fragment.libraryImports,
      ];

  @override
  String? prefixFor(Uri definitionUri, String elementName) {
    if (definitionUri == _mainUri) return null;

    // Part files can't add their own imports, so try to find the element in an
    // existing import.
    Element? withoutPrefix;
    final likelyMatches = <(String, Element)>[];

    for (final import in _imports) {
      final prefix = import.prefix?.element.name;
      final element = prefix == null
          ? import.namespace.get2(elementName)
          : import.namespace.getPrefixed2(prefix, elementName);
      if (element == null) continue;

      if (import.importedLibrary?.importUri == definitionUri ||
          element.library?.importUri == definitionUri) {
        if (prefix != null) return prefix;
        withoutPrefix = element;
      } else if (prefix != null && _matchingUrl(definitionUri, element)) {
        likelyMatches.add((prefix, element));
      }
    }

    for (final (prefix, element) in likelyMatches) {
      if (withoutPrefix == null || element == withoutPrefix) return prefix;
    }

    return null;
  }

  /// Heuristic to determine whether a source uri [wanted] likely exports the
  /// [target] element.
  ///
  /// We can't compare the [target] definition with the [wanted] url directly,
  /// as many parts use URLs relying on re-exports. For instance, this should
  /// return true for a wanted URI of `package:drift/drift.dart` when the
  /// element is actually defined in `package:drift/src/runtime/table.dart`.
  bool _matchingUrl(Uri wanted, Element target) {
    // Generated row classes reference a library that only exists in modular
    // builds. Classes generated for this package aren't visible in imports yet,
    // so any element found there is unrelated.
    if (wanted.path.endsWith('.drift.dart') &&
        wanted.pathSegments.first == _mainUri.pathSegments.first) {
      return false;
    }

    final targetUri = target.library?.uri;
    if (targetUri == null || targetUri.scheme != wanted.scheme) {
      return false;
    }

    if (targetUri.scheme == 'package') {
      // Match if the two elements are coming from the same package
      final targetPackage = targetUri.pathSegments.first;
      final wantedPackage = wanted.pathSegments.first;
      return targetPackage == wantedPackage;
    }

    return true;
  }
}

class NullImportManager implements ImportManager {
  const NullImportManager();

  @override
  String? prefixFor(Uri definitionUri, String elementName) {
    return null;
  }
}

/// An [ImportManager] for generation contexts that create standalone Dart
/// libraries capable of managing their own imports.
class LibraryImportManager implements ImportManager {
  static final _dartCore = Uri.parse('dart:core');

  final Map<Uri, String?> _importAliases = {};

  /// The uri of the file being generated.
  ///
  /// This allows constructing relative imports for assets that aren't in
  /// `lib/`.
  final Uri? _outputUri;

  TextEmitter? emitter;

  LibraryImportManager([this._outputUri]);

  bool get _isDrift3 => emitter?.writer.options.drift3Preview ?? false;

  String get driftUri => _isDrift3
      ? 'package:drift3_preview/drift.dart'
      : 'package:drift/drift.dart';

  void enforceAlias(Uri uri, String? alias) {
    _importAliases[uri] ??= alias;
  }

  void linkToWriter(Writer writer) {
    emitter = writer.leaf();
  }

  @override
  String? prefixFor(Uri definitionUri, String elementName) {
    if (definitionUri == _dartCore) {
      return null;
    }

    return _importAliases.putIfAbsent(definitionUri, () {
      final alias = 'i${_importAliases.length}';

      final importedScheme = definitionUri.scheme;
      String importLiteral;

      if (importedScheme != 'package' &&
          importedScheme != 'dart' &&
          importedScheme == _outputUri?.scheme) {
        // Not a package nor a dart import, use a relative import instead
        importLiteral = url.relative(
          definitionUri.path,
          from: url.dirname(_outputUri!.path),
        );
      } else if (_isDrift3 &&
          importedScheme == 'package' &&
          definitionUri.path.startsWith('drift/') &&
          !definitionUri.path.startsWith('drift/src/')) {
        final originalLibrary = url.relative(
          definitionUri.path,
          from: 'drift/',
        );
        importLiteral = 'package:drift3_preview/$originalLibrary';
      } else {
        importLiteral = definitionUri.toString();
      }

      emitter?.writeln('import ${asDartLiteral(importLiteral)} as $alias;');
      return alias;
    });
  }
}
