import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:drift_dev/src/analysis/options.dart';
import 'package:drift_dev/src/analysis/results/results.dart';
import 'package:drift_dev/src/writer/import_manager.dart';
import 'package:drift_dev/src/writer/writer.dart';
import 'package:test/test.dart';

void main() {
  group('LibraryInputManager', () {
    final sourceUri = AssetId('a', 'example/main.dart').uri;

    late LibraryImportManager imports;
    late Writer writer;

    setUp(() {
      imports = LibraryImportManager(sourceUri);
      final generationOptions = GenerationOptions(
        imports: imports,
        isModular: true,
      );
      writer = Writer(
        const DriftOptions.defaults(),
        generationOptions: generationOptions,
      );
      imports.linkToWriter(writer);
    });

    test('does not generate prefix for dart:core', () {
      expect(imports.prefixFor(Uri.parse('dart:core'), 'String'), isNull);
    });

    test('writes imports', () {
      expect(imports.prefixFor(AnnotatedDartCode.dartAsync, 'Future'), 'i0');
      expect(
        imports.prefixFor(AnnotatedDartCode.drift, 'GeneratedDatabase'),
        'i1',
      );
      expect(imports.prefixFor(AnnotatedDartCode.dartAsync, 'Stream'), 'i0');

      expect(writer.writeGenerated(), '''
import 'dart:async' as i0;
import 'package:drift/drift.dart' as i1;
''');
    });

    test('can write imports for files outside of lib', () {
      final uri = AssetId('a', 'example/imported.dart').uri;
      expect(imports.prefixFor(uri, 'Test'), 'i0');

      expect(
        writer.writeGenerated(),
        contains("import 'imported.dart' as i0;"),
      );
    });

    test('only rewrites public drift libraries for drift3', () {
      writer = Writer(
        const DriftOptions.defaults(drift3Preview: true),
        generationOptions: GenerationOptions(imports: imports, isModular: true),
      );
      imports.linkToWriter(writer);

      expect(
        imports.prefixFor(AnnotatedDartCode.drift, 'GeneratedDatabase'),
        'i0',
      );
      // package:drift3_preview only exports public libraries, so elements
      // resolved to their definition in src/ must keep the original import.
      expect(
        imports.prefixFor(
          Uri.parse(
            'package:drift/src/drift3_preview/src/query_builder/expressions/variables.dart',
          ),
          'Literal',
        ),
        'i1',
      );

      expect(writer.writeGenerated(), '''
import 'package:drift3_preview/drift.dart' as i0;
import 'package:drift/src/drift3_preview/src/query_builder/expressions/variables.dart' as i1;
''');
    });
  });

  group('ImportManagerForPartFiles', () {
    final main = Uri.parse('package:a/main.dart');
    final first = Uri.parse('package:a/first.dart');
    final second = Uri.parse('package:a/second.dart');

    Future<ImportManager> importsFor(
      String source, [
      Map<String, String> others = const {},
    ]) {
      return resolveSources(
        {
          'a|lib/main.dart': source,
          'a|lib/first.dart': 'class Foo {} class OnlyFirst {}',
          'a|lib/second.dart': 'class Foo {}',
          ...others,
        },
        (resolver) async {
          final library = await resolver.libraryFor(
            AssetId('a', 'lib/main.dart'),
          );
          return ImportManagerForPartFiles(library);
        },
      );
    }

    test('ignores other elements with the same name', () async {
      const importFirst = "import 'first.dart' as f;";
      const importSecond = "import 'second.dart';";

      for (final source in [
        '$importFirst $importSecond',
        '$importSecond $importFirst',
      ]) {
        final imports = await importsFor(source);
        expect(imports.prefixFor(first, 'Foo'), 'f', reason: source);
        expect(imports.prefixFor(second, 'Foo'), isNull, reason: source);
      }
    });

    test('distinguishes between aliases', () async {
      final imports = await importsFor('''
import 'first.dart' as f;
import 'second.dart' as s;
''');

      expect(imports.prefixFor(first, 'Foo'), 'f');
      expect(imports.prefixFor(second, 'Foo'), 's');
    });

    test('supports multiple imports with the same alias', () async {
      final imports = await importsFor('''
import 'first.dart' as x hide Foo;
import 'second.dart' as x;
''');

      expect(imports.prefixFor(first, 'OnlyFirst'), 'x');
      expect(imports.prefixFor(second, 'Foo'), 'x');
    });

    test('does not add prefix for elements in main library', () async {
      final imports = await importsFor(
        '''
import 'first.dart' as f;
part 'part.dart';
class Foo {}
''',
        {'a|lib/part.dart': "part of 'main.dart'; class OnlyFirst {}"},
      );

      expect(imports.prefixFor(main, 'Foo'), isNull);
      expect(imports.prefixFor(main, 'OnlyFirst'), isNull);
    });

    test('respects show and hide combinators', () async {
      final imports = await importsFor('''
import 'first.dart' as shown show OnlyFirst;
import 'first.dart' as hidden hide OnlyFirst;
import 'second.dart' as s hide Foo;
import 'second.dart';
''');

      expect(imports.prefixFor(first, 'OnlyFirst'), 'shown');
      expect(imports.prefixFor(first, 'Foo'), 'hidden');
      expect(imports.prefixFor(second, 'Foo'), isNull);
    });

    test('uses alias if library is also imported without one', () async {
      final imports = await importsFor('''
import 'first.dart';
import 'first.dart' as f;
''');

      expect(imports.prefixFor(first, 'Foo'), 'f');
    });

    test('finds exported elements', () async {
      final imports = await importsFor(
        '''
import 'second.dart' as s;
import 'exports.dart' as e;
''',
        {'a|lib/exports.dart': "export 'first.dart';"},
      );

      expect(imports.prefixFor(first, 'Foo'), 'e');
      expect(imports.prefixFor(second, 'Foo'), 's');
    });

    test('finds elements in parts of imported libraries', () async {
      final imports = await importsFor(
        '''
import 'first.dart' as f;
import 'library.dart' as l;
''',
        {
          'a|lib/library.dart': "part 'part.dart';",
          'a|lib/part.dart': "part of 'library.dart'; class Foo {}",
        },
      );

      final library = Uri.parse('package:a/library.dart');
      expect(imports.prefixFor(library, 'Foo'), 'l');
    });

    test('supports references to libraries exporting the element', () async {
      // References to drift APIs always use `package:drift/drift.dart`, which
      // only exports them.
      const others = {
        'drift|lib/drift.dart': "export 'src/table.dart';",
        'drift|lib/src/table.dart': 'class Table {}',
        'drift|lib/other.dart': 'class Table {}',
        'a|lib/table.dart': 'class Table {}',
        'a|lib/exports.dart': "export 'package:drift/drift.dart';",
      };

      Future<String?> prefixOfTable(String driftImport) async {
        final imports = await importsFor(
          "import 'table.dart' as t; $driftImport",
          others,
        );
        return imports.prefixFor(AnnotatedDartCode.drift, 'Table');
      }

      expect(await prefixOfTable("import 'package:drift/drift.dart';"), isNull);
      expect(
        await prefixOfTable("import 'package:drift/drift.dart' as drift;"),
        'drift',
      );
      expect(await prefixOfTable("import 'exports.dart' as e;"), 'e');

      // Prefer the alias, the name could be shadowed in the main library.
      expect(
        await prefixOfTable('''
import 'package:drift/drift.dart';
import 'exports.dart' as e;
'''),
        'e',
      );
      expect(
        await prefixOfTable('''
import 'package:drift/drift.dart';
import 'package:drift/other.dart' as o;
'''),
        isNull,
      );
    });

    test('does not add prefix for generated row classes', () async {
      final imports = await importsFor("import 'first.dart' as f;");

      final generated = Uri.parse('package:a/tables.drift.dart');
      expect(imports.prefixFor(generated, 'Foo'), isNull);
    });

    test('finds row classes generated in other packages', () async {
      final imports = await importsFor(
        "import 'package:b/database.dart' as b;",
        {'b|lib/database.dart': 'class Foo {}'},
      );

      final generated = Uri.parse('package:b/tables.drift.dart');
      expect(imports.prefixFor(generated, 'Foo'), 'b');
    });

    test('supports imported modular libraries', () async {
      final imports = await importsFor("import 'tables.drift.dart' as t;", {
        'a|lib/tables.drift.dart': 'class Foo {}',
      });

      final generated = Uri.parse('package:a/tables.drift.dart');
      expect(imports.prefixFor(generated, 'Foo'), 't');
    });
  });
}
