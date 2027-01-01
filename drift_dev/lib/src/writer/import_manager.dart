import 'package:analyzer/dart/element/element.dart';
import 'package:path/path.dart' show url;

import '../utils/string_escaper.dart';
import 'writer.dart';

abstract interface class ImportManager {
  String? prefixFor(Uri definitionUri, String elementName);
}

class ImportManagerForPartFiles implements ImportManager {
  final LibraryElement mainLibrary;
  final Map<String, Map<String, Element>> _namedImports = {};

  ImportManagerForPartFiles(this.mainLibrary) {
    for (final import in mainLibrary.fragments.expand(
      (f) => f.libraryImports,
    )) {
      if (import.prefix case final prefix?) {
        // Not using import.namespace here because that contains the prefix
        // everywhere. We want to look up the prefix from the raw name.
        final library = import.importedLibrary;
        if (library != null) {
          _namedImports[prefix.element.name!] =
              library.exportNamespace.definedNames2;
        }
      }
    }
  }

  @override
  String? prefixFor(Uri definitionUri, String elementName) {
    // Part files can't add their own imports, so try to find the element in an
    // existing import.
    for (final MapEntry(:key, :value) in _namedImports.entries) {
      final foundHere = value[elementName];
      if (foundHere != null && _matchingUrl(definitionUri, foundHere)) {
        return key;
      }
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
  static bool _matchingUrl(Uri wanted, Element target) {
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
