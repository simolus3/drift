/// Experimental Drift integration for MariaDB.
@experimental
library;

import 'package:drift3_preview/drift.dart';
import 'package:drift_mariadb/src/dialect.dart';
import 'package:drift_mariadb/src/session.dart';
import 'package:meta/meta.dart';
import 'package:mysql_client_plus/mysql_client_plus.dart';

export 'src/dialect.dart' show MariaDbDialect, MariaDbDialectOptions;

/// Creates a [DriftConnection] that can be passed to generated database
/// classes.
DriftConnection mariaDbDriftConnection(
  Future<MySQLConnectionPool> Function() openPool, {
  bool enableMigrations = true,
}) {
  return DriftConnection(
    dialect: MariaDbDialect.new,
    openConnection: (dialect) async {
      final pool = await openPool();
      final expectsBackslashEscapes =
          dialect is MariaDbDialect && dialect.options.backslashEscapes;

      try {
        await _checkBackslashEscapes(pool, expected: expectsBackslashEscapes);
      } catch (_) {
        await pool.close();
        rethrow;
      }

      return MariaDbSession(pool, enableMigrations);
    },
  );
}

/// Throws if the server interprets backslashes in string literals differently
/// than [expected] by the dialect.
///
/// Generating literals for the wrong mode corrupts strings containing
/// backslashes, or even allows SQL injections.
Future<void> _checkBackslashEscapes(
  MySQLConnectionPool pool, {
  required bool expected,
}) async {
  final result = await pool.execute('SELECT @@SESSION.sql_mode');
  final sqlMode = result.rows.first.colAt(0) as String;
  final actual = !sqlMode.split(',').contains('NO_BACKSLASH_ESCAPES');

  if (actual != expected) {
    throw StateError(
      'The MariaDB dialect was configured with `backslashEscapes: $expected`, '
      'but the server has NO_BACKSLASH_ESCAPES '
      '${actual ? 'disabled' : 'enabled'} (sql_mode is "$sqlMode"). '
      'Using this connection could corrupt strings or allow SQL injections. '
      'To fix this, set `backslash_escapes: $actual` on the mariadb dialect in '
      'build.yaml and re-run the build, or change the sql_mode '
      'of the server.',
    );
  }
}
