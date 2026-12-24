@Tags(['analyzer'])
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:build/build.dart';
import 'package:build_test/build_test.dart';
import 'package:drift_dev/src/analysis/backend.dart';
import 'package:drift_dev/src/backends/build/backend.dart';
import 'package:test/fake.dart';
import 'package:test/test.dart';

void main() {
  test('throws NotALibraryException when resolving a part file', () {
    testBuilder(
      TestBuilder(
        build: (step, _) async {
          final backend = DriftBuildBackend(step);
          final partOfUri = Uri.parse('package:foo/helper.dart');

          await expectLater(
            () => backend.readDart(partOfUri),
            throwsA(
              const TypeMatcher<NotALibraryException>().having(
                (e) => e.uri,
                'uri',
                partOfUri,
              ),
            ),
          );
        },
      ),
      {
        'foo|lib/main.dart': '''
part 'helper.dart';
         ''',
        'foo|lib/helper.dart': '''
part of 'main.dart';
        ''',
      },
    );
  });

  test('resolves each file once when loading declarations', () async {
    // Regression test for https://github.com/simolus3/drift/issues/3493
    final resolvedPaths = <String>[];

    final result = await testBuilder(
      TestBuilder(
        buildExtensions: {
          'main.dart': ['main.txt'],
        },
        build: (step, _) async {
          final resolver = _RecordingResolver(step.resolver, resolvedPaths);
          final backend = DriftBuildBackend(_FakeBuildStep(resolver));
          final library = await step.resolver.libraryFor(step.inputId);

          for (final element in [
            for (final cls in library.classes) ...[
              ...cls.fields.where((e) => e.isOriginDeclaration),
              ...cls.getters.where((e) => e.isOriginDeclaration),
            ],
          ]) {
            final node = await backend.loadElementDeclaration(element);
            final expected = await step.resolver.astNodeFor(
              element.firstFragment,
              resolve: true,
            );

            expect(
              node,
              element is FieldElement
                  ? isA<VariableDeclaration>()
                  : isA<MethodDeclaration>(),
            );
            expect(node.runtimeType, expected.runtimeType);
            expect(node!.offset, expected!.offset);
            expect(node.toSource(), expected.toSource());
          }

          await step.writeAsString(step.allowedOutputs.single, '');
        },
      ),
      {
        'foo|lib/main.dart': '''
part 'helper.dart';

class A {
  int get a => 1;
  int get b => 2;
  late final c = 3, d = 4;
}
''',
        'foo|lib/helper.dart': '''
part of 'main.dart';

class B {
  int get a => 5;
  late final b = 6;
}
''',
      },
    );

    expect(result.succeeded, isTrue, reason: result.errors.join('\n'));
    expect(resolvedPaths, ['/foo/lib/main.dart', '/foo/lib/helper.dart']);
  });

  test(
    'resolves a file once for concurrent requests, keeping their order',
    () async {
      final resolvedPaths = <String>[];

      final result = await testBuilder(
        TestBuilder(
          build: (step, _) async {
            final resolver = _RecordingResolver(
              step.resolver,
              resolvedPaths,
              failFirst: true,
            );
            final backend = DriftBuildBackend(_FakeBuildStep(resolver));
            final library = await step.resolver.libraryFor(step.inputId);
            final [a, b, c] = library.classes.single.getters;

            final completed = <String>[];
            Future<void> load(Element element) async {
              final node = await backend.loadElementDeclaration(element);
              completed.add(node!.toSource());
            }

            final failing = load(a);
            final others = [load(b), load(c)];

            await expectLater(failing, throwsStateError);
            await Future.wait(others);
            expect(completed, ['int get b => 2;', 'int get c => 3;']);
          },
        ),
        {
          'foo|lib/main.dart': '''
class A {
  int get a => 1;
  int get b => 2;
  int get c => 3;
}
''',
        },
      );

      expect(result.succeeded, isTrue, reason: result.errors.join('\n'));
      expect(resolvedPaths, ['/foo/lib/main.dart', '/foo/lib/main.dart']);
    },
  );
}

class _FakeBuildStep extends Fake implements BuildStep {
  @override
  final Resolver resolver;

  _FakeBuildStep(this.resolver);
}

class _RecordingResolver extends Fake implements Resolver {
  final Resolver _delegate;
  final List<String> _resolvedPaths;
  bool failFirst;

  _RecordingResolver(
    this._delegate,
    this._resolvedPaths, {
    this.failFirst = false,
  });

  @override
  Future<AstNode?> astNodeFor(Fragment fragment, {bool resolve = false}) async {
    _resolvedPaths.add(fragment.libraryFragment!.source.fullName);
    if (failFirst) {
      failFirst = false;
      throw StateError('expected');
    }
    return await _delegate.astNodeFor(fragment, resolve: resolve);
  }
}
