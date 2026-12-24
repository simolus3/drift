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

  test(
    'resolves a file once for concurrent requests, keeping their order',
    () async {
      final resolvedPaths = <String>[];

      final result = await testBuilder(
        TestBuilder(
          build: (step, _) async {
            final resolver = _RecordingResolver(step.resolver, resolvedPaths);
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
  bool _failNext = true;

  _RecordingResolver(this._delegate, this._resolvedPaths);

  @override
  Future<AstNode?> astNodeFor(Fragment fragment, {bool resolve = false}) async {
    _resolvedPaths.add(fragment.libraryFragment!.source.fullName);
    if (_failNext) {
      _failNext = false;
      throw StateError('expected');
    }
    return await _delegate.astNodeFor(fragment, resolve: resolve);
  }
}
