import 'package:drift_dev/src/analysis/driver/error.dart';
import 'package:drift_dev/src/analysis/options.dart';
import 'package:test/test.dart';

import '../../test_utils.dart';

const _options = DriftOptions.defaults(modules: [SqlModule.fts5]);

void main() {
  group('reports error', () {
    test('for missing content table', () async {
      final state = await TestBackend.inTest({
        'a|lib/main.drift': '''
CREATE VIRTUAL TABLE fts USING fts5(a, c, content=tbl);
''',
      }, options: _options);

      final result = await state.analyze('package:a/main.drift');
      expect(result.allErrors, [
        isDriftError(
          'Could not find referenced content table: '
          '`tbl` could not be found in any import.',
        ).withSpan('content=tbl'),
      ]);
    });

    test('for invalid rowid of content table', () async {
      final state = await TestBackend.inTest({
        'a|lib/main.drift': '''
CREATE TABLE tbl (a, b, c, my_pk INTEGER PRIMARY KEY);

CREATE VIRTUAL TABLE fts USING fts5(a, c, content=tbl, content_rowid=d);
''',
      }, options: _options);

      final result = await state.analyze('package:a/main.drift');
      expect(result.allErrors, [
        isDriftError(
          'Invalid content rowid, `d` not found in `tbl`',
        ).withSpan('content_rowid=d'),
      ]);
    });

    test('when referencing an unknown column', () async {
      final state = await TestBackend.inTest({
        'a|lib/main.drift': '''
CREATE TABLE tbl (a, b, c, d INTEGER PRIMARY KEY);

CREATE VIRTUAL TABLE fts USING fts5(e, c, content=tbl, content_rowid=d);
''',
      }, options: _options);

      final result = await state.analyze('package:a/main.drift');
      expect(result.allErrors, [
        isDriftError('The content table has no column `e`.').withSpan('e'),
      ]);
    });
  });

  test('finds referenced table', () async {
    final state = await TestBackend.inTest({
      'a|lib/main.drift': '''
CREATE TABLE tbl (a, b, c, d INTEGER PRIMARY KEY);

CREATE VIRTUAL TABLE fts USING fts5(a, c, content=tbl, content_rowid=d);
CREATE VIRTUAL TABLE fts2 USING fts5(a, c, content=tbl, content_rowid=rowid);
''',
    }, options: _options);

    final result = await state.analyze('package:a/main.drift');
    expect(result.allErrors, isEmpty);
    final tables = result.analyzedElements.toList();

    expect(tables, hasLength(3));
    expect(tables[1].references, contains(tables[0]));
    expect(tables[2].references, contains(tables[0]));
  });

  group('required columns in inserts', () {
    test('are not reported for special commands', () async {
      final state = await TestBackend.inTest({
        'a|lib/main.drift': '''
CREATE TABLE tbl (a TEXT, c TEXT NOT NULL, d INTEGER PRIMARY KEY);
CREATE VIRTUAL TABLE fts USING fts5(a, c, content=tbl, content_rowid=d);

CREATE TRIGGER tbl_ad AFTER DELETE ON tbl BEGIN
  INSERT INTO fts(fts, rowid, a, c) VALUES ('delete', old.d, old.a, old.c);
  INSERT INTO fts(fts) VALUES ('optimize');
END;

optimize: INSERT INTO fts(fts) VALUES ('optimize');
rebuild: INSERT INTO fts(fts) VALUES ('rebuild');
fromSelect: INSERT INTO fts(fts) SELECT 'optimize';
automerge: INSERT INTO fts(fts, rank) VALUES ('automerge', 8);
setRank: INSERT INTO fts(fts, rank) VALUES ('rank', 'bm25(10.0, 5.0)');
differentCase: INSERT INTO fts(FTS, RANK) VALUES ('merge', 500);
quoted: INSERT INTO fts("Fts", [rank]) VALUES ('pgsz', 4040);
deleteRow: INSERT INTO fts(fts, rowid, a, c) VALUES ('delete', 1, 'a', 'c');
''',
      }, options: _options);

      final result = await state.analyze('package:a/main.drift');
      expect(result.allErrors, isEmpty);
    });

    test('are reported for other statements', () async {
      final state = await TestBackend.inTest({
        'a|lib/main.drift': '''
CREATE TABLE tbl (tbl TEXT, c TEXT NOT NULL);
CREATE VIRTUAL TABLE fts USING fts5(a, c);

regularTable: INSERT INTO tbl(tbl) VALUES ('optimize');
regularInsert: INSERT INTO fts(a) VALUES ('a');
onlyRank: INSERT INTO fts(rank) VALUES ('b');
partialDelete: INSERT INTO fts(fts, rowid, a) VALUES ('delete', 1, 'a');
deleteRowid: INSERT INTO fts(fts, rowid) VALUES ('delete', 1);
deleteOnly: INSERT INTO fts(fts) VALUES ('DELETE');
defaults: INSERT INTO fts DEFAULT VALUES;
''',
      }, options: _options);

      TypeMatcher<DriftAnalysisError> missing(String columns, String span) {
        return isDriftError(
          'Some columns are required but not present here. Expected values '
          'for $columns.',
        ).withSpan(span);
      }

      final result = await state.analyze('package:a/main.drift');
      expect(result.allErrors, [
        missing('c', "('optimize')"),
        missing('c', "('a')"),
        missing('a, c', "('b')"),
        missing('c', "('delete', 1, 'a')"),
        missing('a, c', "('delete', 1)"),
        missing('a, c', "('DELETE')"),
        isDriftError(contains("defaults can't be used for insert")),
      ]);
    });
  });
}
