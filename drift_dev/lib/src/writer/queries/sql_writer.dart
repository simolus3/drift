import 'package:charcode/ascii.dart';
import 'package:collection/collection.dart';
import 'package:sqlparser/sqlparser.dart';
import 'package:sqlparser/utils/node_to_text.dart';

import '../../analysis/dialect.dart';
import '../../analysis/resolver/drift/element_resolver.dart';
import '../../analysis/results/results.dart';
import '../../analysis/options.dart';
import '../../utils/string_escaper.dart';

/// The expanded sql that we insert into queries whenever an array variable
/// appears. For the query "SELECT * FROM t WHERE x IN ?", we generate
/// ```dart
/// test(List<int> var1) {
///   final expandedvar1 = List.filled(var1.length, '?').join(',');
///   customSelect('SELECT * FROM t WHERE x IN ($expandedvar1)', ...);
/// }
/// ```
String expandedName(FoundVariable v) {
  return 'expanded${v.dartParameterName}';
}

String placeholderContextName(FoundDartPlaceholder placeholder) {
  return 'generated${placeholder.dartParameterName}';
}

extension ToSqlText on AstNode {
  String toSqlWithoutDriftSpecificSyntax(
    DriftOptions options,
    ResolvedDialect dialect,
  ) {
    final writer = SqlWriter(options, dialect: dialect, escapeForDart: false);
    return writer.writeSql(this);
  }
}

final class SqlWriter extends NodeSqlBuilder {
  final StringBuffer _out;
  final SqlQuery? query;
  final DriftOptions options;
  final ResolvedDialect dialect;
  final Map<NestedStarResultColumn, NestedResultTable> _starColumnToResolved;

  bool get _isPostgres => dialect.dialect == KnownSqlDialect.postgres;

  SqlWriter._(
    this.query,
    this.options,
    this.dialect,
    this._starColumnToResolved,
    StringBuffer out,
    bool escapeForDart,
  ) : _out = out,
      super(escapeForDart ? _DartEscapingSink(out) : out);

  factory SqlWriter(
    DriftOptions options, {
    required ResolvedDialect dialect,
    SqlQuery? query,
    bool escapeForDart = true,
    StringBuffer? buffer,
  }) {
    // Index nested results by their syntactic origin for faster lookups later
    var doubleStarColumnToResolvedTable =
        const <NestedStarResultColumn, NestedResultTable>{};

    if (query is SqlSelectQuery) {
      doubleStarColumnToResolvedTable = {
        for (final nestedResult in query.resultSet.nestedResults)
          if (nestedResult is NestedResultTable)
            nestedResult.from: nestedResult,
      };
    }
    return SqlWriter._(
      query,
      options,
      dialect,
      doubleStarColumnToResolvedTable,
      buffer ?? StringBuffer(),
      escapeForDart,
    );
  }

  String write() {
    return writeNodeIntoStringLiteral(query!.root!);
  }

  String writeNodeIntoStringLiteral(AstNode node) {
    _out.write("'");
    visit(node, null);
    _out.write("'");

    return _out.toString();
  }

  String writeSql(AstNode node) {
    visit(node, null);
    return _out.toString();
  }

  @override
  bool isKeyword(String lexeme) {
    return isKeywordLexeme(lexeme) ||
        switch (dialect.dialect) {
          KnownSqlDialect.postgres => isPostgresKeywordLexeme(lexeme),
          KnownSqlDialect.mariadb => _additionalMariaDBKeywords.contains(
            lexeme.toUpperCase(),
          ),
          _ => false,
        };
  }

  @override
  String escapeIdentifier(String identifier) {
    return dialect.identifier(identifier);
  }

  @override
  void stringLiteral(String content, {bool isBinary = false}) {
    if (isBinary) {
      super.stringLiteral(content, isBinary: true);
    } else {
      symbol(dialect.stringLiteral(content), .word);
    }
  }

  FoundVariable? _findVariable(Variable target) {
    return query!.variables.firstWhereOrNull(
      (f) => f.originalIndex == target.resolvedIndex,
    );
  }

  void _writeAnalyzedVariable(FoundVariable variable) {
    if (variable.isArray) {
      openParen(attached: false);
      _raw('\$${expandedName(variable)}', .word);
      closeParen();
    } else {
      final mark = _isPostgres ? '\\\$' : '?';
      final syntax = dialect.dialect.supportsIndexedParameters
          ? '$mark${variable.index}'
          : mark;

      _raw(syntax, .word);
    }
  }

  void _raw(String lexeme, FormattingToken kind) {
    if (FormattingToken.needsSpaceBetween(lastToken, kind)) {
      buffer.writeCharCode($space);
    }

    _out.write(lexeme);
    lastToken = kind;
  }

  @override
  void visitCastExpression(CastExpression e, void arg) {
    final schema = SchemaFromCreateTable(
      driftExtensions: true,
      driftUseTextForDateTime: options.storeDateTimeValuesAsText,
    );

    final type = schema.resolveColumnType(e.typeName);

    String? overriddenTypeName;

    if (type.hint<IsDateTime>() != null) {
      overriddenTypeName = options.storeDateTimeValuesAsText ? 'TEXT' : 'INT';
    } else if (type.hint<IsBoolean>() != null) {
      overriddenTypeName = 'INT';
    } else {
      final enumMatch = FoundReferencesInSql.enumRegex.firstMatch(e.typeName);

      if (enumMatch != null) {
        final isStoredAsText = enumMatch.group(1) != null;
        overriddenTypeName = isStoredAsText ? 'TEXT' : 'INT';
      }
    }

    if (overriddenTypeName != null) {
      keyword(TokenType.cast);
      openParen(attached: true);
      visit(e.operand, arg);
      keyword(TokenType.as);
      symbol(overriddenTypeName, .word);
      closeParen();
    } else {
      super.visitCastExpression(e, arg);
    }
  }

  @override
  void visitColumnConstraint(ColumnConstraint e, void arg) {
    if (e is MappedBy) {
      // Just drop this constraint, it just serves as a type marker to drift
      return;
    }

    super.visitColumnConstraint(e, arg);
  }

  @override
  void visitNamedVariable(NamedVariable e, void arg) {
    final found = _findVariable(e);
    if (found != null) {
      _writeAnalyzedVariable(found);
    } else {
      super.visitNamedVariable(e, arg);
    }
  }

  @override
  void visitNumberedVariable(NumberedVariable e, void arg) {
    final found = _findVariable(e);
    if (found != null) {
      _writeAnalyzedVariable(found);
    } else {
      super.visitNumberedVariable(e, arg);
    }
  }

  @override
  void visitDriftSpecificNode(DriftSpecificNode e, void arg) {
    if (e is NestedStarResultColumn) {
      final result = _starColumnToResolved[e];
      if (result == null) {
        return super.visitDriftSpecificNode(e, arg);
      }

      final select = query as SqlSelectQuery;
      final prefix = select.resultSet.nestedPrefixFor(result);
      final table = e.tableName;

      // Convert foo.** to "foo.a" AS "nested_0.a", ... for all columns in foo
      var isFirst = true;

      for (final column in result.innerResultSet.scalarColumns) {
        if (isFirst) {
          isFirst = false;
        } else {
          _out.write(', ');
        }

        final columnName = column.name;

        final escapedTable = escapeIdentifier(table);
        final escapedColumn = escapeIdentifier(columnName);

        _out.write('$escapedTable.$escapedColumn');
        if (!options.drift3Preview) {
          // We don't need aliases in drift3 because we're referencing columns
          // by their index.
          final escapedAlias = escapeIdentifier('$prefix.$columnName');
          _out.write(' AS $escapedAlias');
        }
      }
    } else if (e is DartPlaceholder) {
      final moorPlaceholder = query!.placeholders.singleWhere(
        (p) => p.astNode == e,
      );

      if (options.drift3Preview) {
        _raw('\${${placeholderContextName(moorPlaceholder)}.buffer}', .word);
      } else {
        _raw('\${${placeholderContextName(moorPlaceholder)}.sql}', .word);
      }
    } else if (e is NestedQueryColumn) {
      assert(
        false,
        'This should be unreachable, because all NestedQueryColumns are '
        'replaced in the NestedQueryTransformer with there required input '
        'variables (or just removed if no variables are required)',
      );
    } else if (e is DriftTableName) {
      // Table name annotations are only used for static analysis purposes and
      // should not appear in generated code.
    } else {
      return super.visitDriftSpecificNode(e, arg);
    }
  }

  static String escapeIdentifierIfNeeded(
    String identifier,
    ResolvedDialect dialect,
  ) {
    final writer = SqlWriter(
      const DriftOptions.defaults(),
      dialect: dialect,
      escapeForDart: false,
    );
    writer.identifier(identifier);
    return writer.buffer.toString();
  }
}

class _DartEscapingSink implements StringSink {
  final StringSink _inner;

  _DartEscapingSink(this._inner);

  @override
  void write(Object? obj) {
    _inner.write(escapeForDart(obj.toString()));
  }

  @override
  void writeAll(Iterable objects, [String separator = '']) {
    var first = true;
    for (final obj in objects) {
      if (!first) write(separator);

      write(obj);
      first = false;
    }
  }

  @override
  void writeCharCode(int charCode) {
    const needsEscape = {$$, $single_quote, $backslash};
    if (needsEscape.contains(charCode)) {
      _inner.writeCharCode($backslash);
    }

    _inner.writeCharCode(charCode);
  }

  @override
  void writeln([Object? obj = '']) {
    write(obj);
    writeCharCode($lf);
  }
}

/// Keywords that need to be escaped for MariaDB that aren't escaped by the
/// default SQL writer.
const _additionalMariaDBKeywords = <String>{
  'ACCESSIBLE',
  'ASENSITIVE',
  'AUTO_INCREMENT',
  'BIGINT',
  'BINARY',
  'BLOB',
  'BOTH',
  'CALL',
  'CHANGE',
  'CHAR',
  'CHARACTER',
  'CONDITION',
  'CONTINUE',
  'CONVERT',
  'CURRENT_ROLE',
  'CURRENT_USER',
  'CURSOR',
  'DATABASES',
  'DAY_HOUR',
  'DAY_MICROSECOND',
  'DAY_MINUTE',
  'DAY_SECOND',
  'DEC',
  'DECIMAL',
  'DECLARE',
  'DELAYED',
  'DELETE_DOMAIN_ID',
  'DESCRIBE',
  'DETERMINISTIC',
  'DISTINCTROW',
  'DIV',
  'DO_DOMAIN_IDS',
  'DOUBLE',
  'DUAL',
  'ELSEIF',
  'ENCLOSED',
  'ESCAPED',
  'EXIT',
  'FETCH',
  'FLOAT',
  'FLOAT4',
  'FLOAT8',
  'FORCE',
  'FULLTEXT',
  'GENERAL',
  'GRANT',
  'HIGH_PRIORITY',
  'HOUR_MICROSECOND',
  'HOUR_MINUTE',
  'HOUR_SECOND',
  'IGNORE_DOMAIN_IDS',
  'IGNORE_SERVER_IDS',
  'INFILE',
  'INOUT',
  'INSENSITIVE',
  'INT',
  'INT1',
  'INT2',
  'INT3',
  'INT4',
  'INT8',
  'INTEGER',
  'INTERVAL',
  'ITERATE',
  'KEYS',
  'KILL',
  'LEADING',
  'LEAVE',
  'LINEAR',
  'LINES',
  'LOAD',
  'LOCALTIME',
  'LOCALTIMESTAMP',
  'LOCK',
  'LONG',
  'LONGBLOB',
  'LONGTEXT',
  'LOOP',
  'LOW_PRIORITY',
  'MASTER_HEARTBEAT_PERIOD',
  'MASTER_SSL_VERIFY_SERVER_CERT',
  'MAXVALUE',
  'MEDIUMBLOB',
  'MEDIUMINT',
  'MEDIUMTEXT',
  'MIDDLEINT',
  'MINUTE_MICROSECOND',
  'MINUTE_SECOND',
  'MOD',
  'MODIFIES',
  'NO_WRITE_TO_BINLOG',
  'NUMERIC',
  'OPTIMIZE',
  'OPTION',
  'OPTIONALLY',
  'OUT',
  'OUTFILE',
  'PAGE_CHECKSUM',
  'PARSE_VCOL_EXPR',
  'POSITION',
  'PRECISION',
  'PROCEDURE',
  'PURGE',
  'READ',
  'READS',
  'READ_WRITE',
  'REAL',
  'REF_SYSTEM_ID',
  'REPEAT',
  'REQUIRE',
  'RESIGNAL',
  'RETURN',
  'RETURNING',
  'REVOKE',
  'RLIKE',
  'ROW_NUMBER',
  'SCHEMA',
  'SCHEMAS',
  'SECOND_MICROSECOND',
  'SENSITIVE',
  'SEPARATOR',
  'SHOW',
  'SIGNAL',
  'SLOW',
  'SMALLINT',
  'SPATIAL',
  'SPECIFIC',
  'SQL',
  'SQLEXCEPTION',
  'SQLSTATE',
  'SQLWARNING',
  'SQL_BIG_RESULT',
  'SQL_CALC_FOUND_ROWS',
  'SQL_SMALL_RESULT',
  'SSL',
  'STARTING',
  'STATS_AUTO_RECALC',
  'STATS_PERSISTENT',
  'STATS_SAMPLE_PAGES',
  'STRAIGHT_JOIN',
  'TERMINATED',
  'TINYBLOB',
  'TINYINT',
  'TINYTEXT',
  'TRAILING',
  'TYPE',
  'UNDO',
  'UNLOCK',
  'UNSIGNED',
  'USAGE',
  'USE',
  'UTC_DATE',
  'UTC_TIME',
  'UTC_TIMESTAMP',
  'VARBINARY',
  'VARCHAR',
  'VARCHARACTER',
  'VARYING',
  'WHILE',
  'WRITE',
  'XOR',
  'YEAR_MONTH',
  'ZEROFILL',
  'BODY',
  'ELSIF',
  'GOTO',
  'HISTORY',
  'MINUS',
  'PACKAGE',
  'PERIOD',
  'ROWNUM',
  'ROWTYPE',
  'SYSDATE',
  'SYSTEM',
  'SYSTEM_TIME',
  'VERSIONING',
};
