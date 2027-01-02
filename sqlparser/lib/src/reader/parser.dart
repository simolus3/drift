import 'package:collection/collection.dart';
import 'package:meta/meta.dart';
import 'package:source_span/source_span.dart';

import '../ast/ast.dart';
import '../engine/autocomplete/engine.dart';
import '../engine/options.dart';
import 'recovery.dart';
import 'tokenizer/token.dart';
import 'tokenizer/token_source.dart';

class ParsingError implements Exception {
  final Token token;
  final String message;

  ParsingError(this.token, this.message);

  @override
  String toString() {
    return token.span.message('Error: $message');
  }
}

@internal
final class ParserState {
  final TokenSource tokens;
  final List<ParsingError> errors;
  final AutoCompleteEngine? autoComplete;

  final EngineOptions options;

  final List<ErrorRecoveryScope> _errorRecovery;

  ParserState(this.tokens, {EngineOptions? options, this.autoComplete})
    : options = options ?? EngineOptions(),
      errors = [],
      _errorRecovery = [];

  ParserState.fromParent(ParserState parent)
    : tokens = parent.tokens,
      errors = parent.errors,
      autoComplete = parent.autoComplete,
      options = parent.options,
      _errorRecovery = parent._errorRecovery;
}

extension Parser on ParserState {
  bool get _reportAutoComplete => autoComplete != null;

  bool get enableDriftExtensions => options.useDriftExtensions;

  void _suggestHint(HintDescription description) {
    autoComplete?.addHint(Hint(tokens.lastConsumedToken, description));
  }

  void _suggestHintForTokens(Iterable<TokenType> types) {
    final relevant = types.where(isKeyword).map(HintDescription.token);
    final description = CombinedDescription()..descriptions.addAll(relevant);
    _suggestHint(description);
  }

  void _suggestHintForToken(TokenType type) {
    if (isKeyword(type)) {
      _suggestHint(HintDescription.token(type));
    }
  }

  bool get _isAtEnd => _peek.type == TokenType.eof;
  Token get _peek => tokens.lookahead1();

  Token get _previous => tokens.lastConsumedToken!;

  bool _match(Iterable<TokenType> types) {
    if (_reportAutoComplete) _suggestHintForTokens(types);
    for (final type in types) {
      if (_check(type)) {
        _advance();
        return true;
      }
    }
    return false;
  }

  bool _matchOne(TokenType type) {
    if (_reportAutoComplete) _suggestHintForToken(type);
    if (_check(type)) {
      _advance();
      return true;
    }
    return false;
  }

  Token? _matchOneAndGet(TokenType type) {
    if (_matchOne(type)) {
      return _previous;
    }
    return null;
  }

  /// Returns true if the next token is [type] or if the next two tokens are
  /// "NOT" followed by [type]. Does not consume any tokens.
  bool _checkWithNot(TokenType type) {
    if (_check(type)) return true;
    final (peek, next) = tokens.keywordLookahead2();
    return peek.type == TokenType.not && next?.type == type;
  }

  bool _check(TokenType type) {
    if (_reportAutoComplete) _suggestHintForToken(type);
    if (_isAtEnd) return false;
    return _peek.type == type;
  }

  bool _checkAny(Iterable<TokenType> type) {
    if (_isAtEnd) return false;
    return type.contains(_peek.type);
  }

  /// Returns whether the next token is an [TokenType.identifier] or a
  /// [KeywordToken]. If this method returns true, calling [_consumeIdentifier]
  /// with same [lenient] parameter will now throw.
  bool _checkIdentifier({bool lenient = false}) {
    final next = _peek;
    if (next.type == TokenType.identifier) return true;

    return next is KeywordToken && (next.canConvertToIdentifier() || lenient);
  }

  Token _advance() {
    if (!_isAtEnd) {
      tokens.consume();
    }
    return _previous;
  }

  Never _error(String message) {
    final error = ParsingError(_peek, message);
    errors.add(error);
    throw error;
  }

  Token _consume(TokenType type, [String? message]) {
    if (_check(type)) return _advance();

    _error(message ?? 'Expected $type');
  }

  /// Consumes an identifier.
  IdentifierToken _consumeIdentifier(String message, {bool lenient = false}) {
    final next = _peek;
    // non-standard keywords can be parsed as an identifier, we allow all
    // keywords when lenient is true
    if (next is KeywordToken && (next.canConvertToIdentifier() || lenient)) {
      return (_advance() as KeywordToken).convertToIdentifier();
    }

    if (next is KeywordToken) {
      message =
          '$message (got keyword ${reverseKeywords[next.type]}, '
          'try wrapping it in double quotes to escape it).';
    } else if (next is StringLiteralToken && !next.binary) {
      message = '$message. Use double quotes for quoted identifiers.';
    }

    return _consume(TokenType.identifier, message) as IdentifierToken;
  }

  /// Parses a statement without throwing when there's a parsing error.
  Statement safeStatement() {
    final first = _peek;
    final stmt =
        _parseAsStatement(_statement, requireSemicolon: false) ??
        InvalidStatement();
    if (tokens.lastConsumedToken case final last?) {
      stmt.setSpan(first, last);
    }
    return stmt;
  }

  SemicolonSeparatedStatements safeStatements() {
    final first = _peek;
    final statements = <Statement>[];
    while (!_isAtEnd) {
      final firstForStatement = _peek;
      final statement = _parseAsStatement(() {
        final withoutSemicolon = _statementWithoutSemicolon();
        if (withoutSemicolon == null) {
          if (_check(TokenType.semicolon)) {
            // Empty statement
            return InvalidStatement();
          } else {
            _error('Expected a statement to begin here');
          }
        }

        return withoutSemicolon;
      });

      if (statement != null) {
        statements.add(statement);
      } else {
        statements.add(
          InvalidStatement()..setSpan(firstForStatement, _previous),
        );
      }
    }

    final stmts = SemicolonSeparatedStatements(statements);
    if (tokens.lastConsumedToken case final last?) {
      stmts.setSpan(first, last);
    }
    return stmts;
  }

  /// Parses the remaining input as column constraints.
  List<ColumnConstraint> columnConstraintsUntilEnd() {
    final constraints = <ColumnConstraint>[];

    try {
      while (!_isAtEnd) {
        constraints.add(_columnConstraint()!);
      }
    } on ParsingError {
      // ignore, it's also logged in [errors]
    }

    return constraints;
  }

  Statement? _statementWithoutSemicolon() {
    if (_checkAny(const [
      TokenType.$with,
      TokenType.select,
      TokenType.$values,
      TokenType.delete,
      TokenType.update,
      TokenType.insert,
      TokenType.replace,
    ])) {
      return _crud()!;
    }

    if (_check(TokenType.create)) {
      return _create()!;
    }

    if (_check(TokenType.drop)) {
      return _drop();
    }

    if (_check(TokenType.reindex)) {
      return _reindex();
    }

    if (_check(TokenType.vacuum)) {
      return _vacuum();
    }

    if (_check(TokenType.attach)) {
      return _attach();
    }

    if (_check(TokenType.detach)) {
      return _detach();
    }

    if (_check(TokenType.analyze)) {
      return _analyze();
    }

    if (_check(TokenType.pragma)) {
      return _pragma();
    }

    if (_check(TokenType.begin)) {
      return _beginStatement();
    }
    if (_checkAny(const [TokenType.commit, TokenType.end])) {
      return _commit();
    }
    if (_check(TokenType.savepoint)) {
      return _savepoint();
    }
    if (_check(TokenType.release)) {
      return _release();
    }
    if (_check(TokenType.rollback)) {
      return _rollback();
    }
    if (_check(TokenType.alter)) {
      return _alterTable();
    }

    if (enableDriftExtensions) {
      if (_check(TokenType.import)) {
        return _import()!;
      }
      if (_check(TokenType.identifier) || _peek is KeywordToken) {
        return _declaredStatement()!;
      }
    }

    return null;
  }

  Statement _statement() {
    final first = _peek;
    final parsed = _statementWithoutSemicolon();
    final stmt = parsed ?? InvalidStatement();

    if (_matchOne(TokenType.semicolon)) {
      stmt.semicolon = _previous;
    }

    if (!_isAtEnd) {
      _error(
        parsed == null
            ? 'Expected a statement here'
            : 'Expected the statement to finish here',
      );
    }

    if (tokens.lastConsumedToken case final last?) {
      stmt.setSpan(first, last);
    }
    return stmt;
  }

  DriftFile driftFile() {
    tokens.scanner.isInTopLevelDriftFile = true;
    final first = _peek;
    final foundComponents = <PartOfDriftFile>[];

    while (true) {
      tokens.scanner.isInTopLevelDriftFile = true;
      if (_isAtEnd) break;

      if (_parseAsStatement(_partOfDriftFile) case final component?) {
        foundComponents.add(component);
      }
    }

    final file = DriftFile(foundComponents);
    if (foundComponents.isNotEmpty) {
      file.setSpan(first, _previous);
    } else {
      _suggestHintForTokens([TokenType.create, TokenType.import]);

      file.setSpan(first, first); // empty file
    }
    return file;
  }

  PartOfDriftFile _partOfDriftFile() {
    _peek;
    tokens.scanner.isInTopLevelDriftFile = false;

    final found = _import() ?? _create() ?? _declaredStatement();

    if (found != null) {
      return found;
    }

    _error(
      'Expected `IMPORT`, `CREATE`, or an identifier starting a compiled '
      'query.',
    );
  }

  ImportStatement? _import() {
    if (_matchOne(TokenType.import)) {
      final importToken = _previous;
      final import =
          _consume(
                TokenType.stringLiteral,
                'Expected import file as a string literal (single quoted)',
              )
              as StringLiteralToken;

      return ImportStatement(import.value)
        ..importToken = importToken
        ..importString = import;
    }
    return null;
  }

  DeclaredStatement? _declaredStatement() {
    DeclaredStatementIdentifier identifier;

    if (_check(TokenType.identifier) || _peek is KeywordToken) {
      final name = _consumeIdentifier(
        'Expected a name for a declared query',
        lenient: true,
      );

      identifier = SimpleName(name.identifier)..identifier = name;
    } else if (_matchOne(TokenType.atSignVariable)) {
      final previous = _previous as AtSignVariableToken;

      identifier = SpecialStatementIdentifier(previous.name)
        ..nameToken = previous;
    } else {
      return null;
    }

    final parameters = <StatementParameter>[];
    if (_matchOne(TokenType.leftParen)) {
      do {
        parameters.add(_statementParameter());
      } while (_matchOne(TokenType.comma));

      _consume(TokenType.rightParen, 'Expected closing parenthesis');
    }

    final as = _driftTableName();

    final colon = _consume(
      TokenType.colon,
      'Expected a colon (:) followed by a query. Imports and CREATE '
      'statements must appear before the first query.',
    );

    AstNode? stmt;
    if (_check(TokenType.begin)) {
      stmt = _transactionBlock();
    } else {
      stmt = _crud();
    }

    if (stmt == null) {
      _error(
        'Expected a sql statement here (SELECT, UPDATE, INSERT or DELETE)',
      );
    }

    return DeclaredStatement(identifier, stmt, parameters: parameters, as: as)
      ..colon = colon;
  }

  StatementParameter _statementParameter() {
    final first = _peek;
    final isRequired = _matchOne(TokenType.required);
    final variable = _variableOrNull();

    if (variable != null) {
      // Type hint for a variable
      Token? as;
      String? typeName;
      if (_matchOne(TokenType.as)) {
        as = _previous;
        final typeNameTokens =
            _typeName() ?? _error('Expected a type name here');
        typeName = typeNameTokens.lexeme;
      }

      var orNull = false;
      if (_matchOne(TokenType.or)) {
        _consume(TokenType.$null, 'Expected NULL to finish OR NULL');
        orNull = true;
      }

      return VariableTypeHint(
          variable,
          typeName,
          orNull: orNull,
          isRequired: isRequired,
        )
        ..as = as
        ..setSpan(first, _previous);
    } else if (_matchOne(TokenType.dollarSignVariable)) {
      final placeholder = _previous as DollarSignVariableToken;
      _consume(TokenType.equal, 'Expected an equals sign here');
      final defaultValue = expression();

      return DartPlaceholderDefaultValue(placeholder.name, defaultValue)
        ..setSpan(placeholder, _previous)
        ..variableToken = placeholder;
    } else {
      _error('Expected a variable or a Dart placeholder here');
    }
  }

  void _withErrorRecovery(ErrorRecoveryScope scope, void Function() inner) {
    _errorRecovery.add(scope);

    try {
      inner();
    } on ParsingError {
      while (!_isAtEnd) {
        final next = _peek;
        final leftScope = _errorRecovery.lastWhereOrNull(
          (scope) => scope.indicatesEnd(next),
        );
        if (leftScope == null) {
          _advance();
          continue;
        }

        if (leftScope != scope) {
          rethrow; // The parent error recovery handler needs to deal with this.
        } else {
          break;
        }
      }
    } finally {
      final removed = _errorRecovery.removeLast();
      assert(identical(removed, scope));
    }
  }

  /// Invokes [parser], sets the appropriate source span and attaches a
  /// semicolon if one exists.
  T? _parseAsStatement<T extends Statement>(
    T Function() parser, {
    bool requireSemicolon = true,
  }) {
    final first = _peek;
    T? result;

    _withErrorRecovery(const InStatement(), () {
      result = parser();
    });

    if (_matchOne(TokenType.semicolon)) {
      result?.semicolon = _previous;
      result?.setSpan(first, _previous);
    } else if (result != null && requireSemicolon) {
      try {
        result!.semicolon = _consume(
          TokenType.semicolon,
          'Expected a semicolon after the statement ended',
        );
      } on ParsingError {
        // Ignore
      }
    }

    return result;
  }

  List<CrudStatement> _crudStatements(bool Function() reachedEnd) {
    final stmts = <CrudStatement>[];

    while (!_isAtEnd && !reachedEnd()) {
      final stmt = _parseAsStatement(() {
        final stmt = _crud();
        if (stmt == null) {
          _error(
            'Invalid statement, expected SELECT, INSERT, UPDATE or DELETE.',
          );
        }
        return stmt;
      });

      if (stmt != null) {
        stmts.add(stmt);
      }
    }

    return stmts;
  }

  /// Parses a block, which consists of statements between `BEGIN` and `END`.
  Block _consumeBlock() {
    final begin = _consume(TokenType.begin, 'Expected BEGIN');
    final stmts = _crudStatements(() => _check(TokenType.end));
    final end = _consume(TokenType.end, 'Expected END');

    return Block(stmts)
      ..setSpan(begin, end)
      ..begin = begin
      ..end = end;
  }

  TransactionBlock _transactionBlock() {
    final first = _peek;
    final begin = _beginStatement();
    final stmts = _crudStatements(
      () => _checkAny(const [TokenType.commit, TokenType.end]),
    );
    final end = _commit();

    return TransactionBlock(begin: begin, innerStatements: stmts, commit: end)
      ..setSpan(first, _previous);
  }

  Expression expression() {
    final subParser = _ExpressionParser(this);
    return subParser._fullExpression();
  }

  Literal? _literalOrNull() {
    final token = _peek;

    Literal? parseInner() {
      if (_check(TokenType.numberLiteral)) {
        return _numericLiteral();
      }
      if (_matchOne(TokenType.stringLiteral)) {
        token as StringLiteralToken;
        return StringLiteral(token.value, isBinary: token.binary)
          ..token = token;
      }
      if (_matchOne(TokenType.$null)) {
        return NullLiteral()..token = token;
      }
      if (_matchOne(TokenType.$true)) {
        return BooleanLiteral(true)..token = token;
      }
      if (_matchOne(TokenType.$false)) {
        return BooleanLiteral(false)..token = token;
      }

      const timeLiterals = {
        TokenType.currentTime: TimeConstantKind.currentTime,
        TokenType.currentDate: TimeConstantKind.currentDate,
        TokenType.currentTimestamp: TimeConstantKind.currentTimestamp,
      };

      if (_match(timeLiterals.keys)) {
        final token = _previous;
        return TimeConstantLiteral(timeLiterals[token.type]!)..token = token;
      }

      return null;
    }

    final literal = parseInner();
    literal?.setSpan(token, token);
    return literal;
  }

  NumericLiteral _numericLiteral() {
    final number =
        _consume(TokenType.numberLiteral, 'Expected a number here')
            as NumericToken;

    switch (number.invalid) {
      case InvalidNumericToken.hexLiteralTooBig:
        errors.add(ParsingError(number, 'Hex literal too big'));
      case null:
    }

    return NumericLiteral(number.parsedNumber, !number.isReal)
      ..token = number
      ..setSpan(number, number);
  }

  Variable? _variableOrNull() {
    if (_matchOne(TokenType.questionMarkVariable)) {
      final token = _previous as QuestionMarkVariableToken;
      return NumberedVariable(token.explicitIndex)
        ..token = token
        ..setSpan(token, token);
    } else if (_matchOne(TokenType.colonVariable)) {
      return NamedVariable(_previous as ColonVariableToken)
        ..setSpan(_previous, _previous);
    } else if (!enableDriftExtensions) {
      // These have special meanings in drift files, but are general variables
      // otherwise.
      if (_match(const [
        TokenType.atSignVariable,
        TokenType.dollarSignVariable,
      ])) {
        return NamedVariable(_previous as NamedVariableToken)
          ..setSpan(_previous, _previous);
      }
    }

    return null;
  }

  /// Parses function parameters, without the surrounding parentheses.
  FunctionParameters _functionParameters() {
    if (_matchOne(TokenType.star)) {
      return StarFunctionParameter()
        ..starToken = _previous
        ..setSpan(_previous, _previous);
    }

    if (_check(TokenType.rightParen)) {
      // nothing between the brackets -> empty parameter list. We mark it as
      // synthetic because it has an empty span in the file
      return ExprFunctionParameters(parameters: const [])..synthetic = true;
    }

    final distinct = _matchOneAndGet(TokenType.distinct);
    final parameters = <Expression>[];
    final first = _peek;

    do {
      parameters.add(expression());
    } while (_matchOne(TokenType.comma));

    return ExprFunctionParameters(
        distinct: distinct != null,
        parameters: parameters,
      )
      ..distinctKeyword = distinct
      ..setSpan(first, _previous);
  }

  /// Parses a [Tuple]. If [orSubQuery] is set (defaults to false), a [SubQuery]
  /// (in brackets) will be accepted as well. If parsing a [Tuple], [usedAsRowValue] is
  /// passed into the [Tuple] constructor.
  Expression _consumeTuple({
    bool orSubQuery = false,
    bool usedAsRowValue = false,
  }) {
    final firstToken = _consume(
      TokenType.leftParen,
      'Expected opening parenthesis for tuple',
    );
    final expressions = <Expression>[];

    // if desired, attempt to parse select statement
    final subQuery = orSubQuery ? _fullSelect() : null;
    if (subQuery == null) {
      // no sub query found. read expressions that form the tuple.
      // tuples can be empty `()`, so only start parsing values when it's not
      if (_peek.type != TokenType.rightParen) {
        do {
          expressions.add(expression());
        } while (_matchOne(TokenType.comma));
      }

      _consume(
        TokenType.rightParen,
        'Expected right parenthesis to close tuple',
      );
      return Tuple(expressions: expressions, usedAsRowValue: usedAsRowValue)
        ..setSpan(firstToken, _previous);
    } else {
      _consume(
        TokenType.rightParen,
        'Expected right parenthesis to finish subquery',
      );
      return SubQuery(select: subQuery)..setSpan(firstToken, _previous);
    }
  }

  BeginTransactionStatement _beginStatement() {
    final begin = _consume(TokenType.begin);
    Token? modeToken;
    var mode = TransactionMode.none;

    if (_match(const [
      TokenType.deferred,
      TokenType.immediate,
      TokenType.exclusive,
    ])) {
      modeToken = _previous;

      switch (modeToken.type) {
        case TokenType.deferred:
          mode = TransactionMode.deferred;
          break;
        case TokenType.immediate:
          mode = TransactionMode.immediate;
          break;
        case TokenType.exclusive:
          mode = TransactionMode.exclusive;
          break;
        default:
          throw AssertionError('unreachable');
      }
    }

    Token? transaction;
    if (_matchOne(TokenType.transaction)) {
      transaction = _previous;
    }

    return BeginTransactionStatement(mode)
      ..setSpan(begin, _previous)
      ..begin = begin
      ..modeToken = modeToken
      ..transaction = transaction;
  }

  CommitStatement _commit() {
    Token commitOrEnd;
    if (_match(const [TokenType.commit, TokenType.end])) {
      commitOrEnd = _previous;
    } else {
      _error('Expected COMMIT or END here');
    }

    Token? transaction;
    if (_matchOne(TokenType.transaction)) {
      transaction = _previous;
    }

    return CommitStatement()
      ..setSpan(commitOrEnd, _previous)
      ..commitOrEnd = commitOrEnd
      ..transaction = transaction;
  }

  CrudStatement? _crud() {
    final withClause = _withClause();

    if (_check(TokenType.select) || _check(TokenType.$values)) {
      return select(withClause: withClause);
    } else if (_check(TokenType.delete)) {
      return _deleteStmt(withClause);
    } else if (_check(TokenType.update)) {
      return _update(withClause);
    } else if (_check(TokenType.insert) || _check(TokenType.replace)) {
      return _insertStmt(withClause);
    }

    // A WITH clause without a following select, insert, delete or update
    // is invalid!
    if (withClause != null) {
      _error(
        'Expected a SELECT, INSERT, UPDATE or DELETE statement to '
        'follow this WITH clause.',
      );
    }

    return null;
  }

  WithClause? _withClause() {
    if (!_matchOne(TokenType.$with)) return null;
    final withToken = _previous;

    final recursive = _matchOne(TokenType.recursive);
    final recursiveToken = recursive ? _previous : null;

    final ctes = <CommonTableExpression>[];
    do {
      final name = _consumeIdentifier('Expected name for common table');
      List<String>? columnNames;

      // can optionally declare the column names in (foo, bar, baz) syntax
      if (_matchOne(TokenType.leftParen)) {
        columnNames = [];
        do {
          final identifier = _consumeIdentifier('Expected column name');
          columnNames.add(identifier.identifier);
        } while (_matchOne(TokenType.comma));

        _consume(
          TokenType.rightParen,
          'Expected closing bracket after column names',
        );
      }

      final asToken = _consume(TokenType.as, 'Expected AS');
      MaterializationHint? hint;
      Token? not, materialized;

      if (_matchOne(TokenType.not)) {
        not = _previous;
        materialized = _consume(TokenType.materialized);
        hint = MaterializationHint.notMaterialized;
      } else if (_matchOne(TokenType.materialized)) {
        materialized = _previous;
        hint = MaterializationHint.materialized;
      }

      const msg = 'Expected select statement in brackets';
      _consume(TokenType.leftParen, msg);
      final selectStmt = select() ?? _error(msg);
      _consume(TokenType.rightParen, msg);

      ctes.add(
        CommonTableExpression(
            cteTableName: name.identifier,
            materializationHint: hint,
            columnNames: columnNames,
            as: selectStmt,
          )
          ..setSpan(name, _previous)
          ..asToken = asToken
          ..tableNameToken = name
          ..not = not
          ..materialized = materialized,
      );
    } while (_matchOne(TokenType.comma));

    return WithClause(recursive: recursive, ctes: ctes)
      ..setSpan(withToken, _previous)
      ..recursiveToken = recursiveToken
      ..withToken = withToken;
  }

  /// Parses a select statement as defined in [the sqlite documentation][s-d],
  /// which means that compound selects and a with clause is supported.
  ///
  /// [s-d]: https://sqlite.org/syntax/select-stmt.html
  BaseSelectStatement? _fullSelect() {
    final clause = _withClause();
    return select(withClause: clause);
  }

  /// Parses a [BaseSelectStatement], which is either a [SelectStatement] or a
  /// [CompoundSelectStatement]. If [noCompound] is set to true, the parser will
  /// only attempt to parse a [SelectStatement].
  ///
  /// This method doesn't parse WITH clauses, most users would probably want to
  /// use [_fullSelect] instead.
  ///
  /// See also:
  /// https://www.sqlite.org/lang_select.html
  BaseSelectStatement? select({bool? noCompound, WithClause? withClause}) {
    if (noCompound == true) {
      return _selectNoCompound(withClause);
    } else {
      final firstTokenOfBase = _peek;
      final first = _selectNoCompound(withClause);

      if (first == null) {
        // _selectNoCompound returns null if there's no select statement at the
        // current position. That's fine if we didn't encounter an with clause
        // already
        if (withClause != null) {
          _error('Expected a SELECT statement to follow the WITH clause here');
        }
        return null;
      }

      final parts = <CompoundSelectPart>[];

      for (;;) {
        final part = _compoundSelectPart();
        if (part != null) {
          parts.add(part);
        } else {
          break;
        }
      }

      if (parts.isEmpty) {
        // no compound parts, just return the simple select statement.
        return first;
      } else {
        // remove with clause from base select, it belongs to the compound
        // select.
        first.withClause = null;
        first.first = firstTokenOfBase;

        return CompoundSelectStatement(
          withClause: withClause,
          base: first,
          additional: parts,
        )..setSpan(withClause?.first ?? first.first!, _previous);
      }
    }
  }

  SelectStatementNoCompound? _selectNoCompound([WithClause? withClause]) {
    if (_peek.type == TokenType.$values) return _valuesSelect(withClause);
    if (!_match(const [TokenType.select])) return null;
    final selectToken = _previous;

    var distinct = false;
    if (_matchOne(TokenType.distinct)) {
      distinct = true;
    } else if (_matchOne(TokenType.all)) {
      distinct = false;
    }

    final resultColumns = _resultColumns();
    final from = _from();

    final where = _whereOrNull();
    final groupBy = _groupBy();
    final windowDecls = _windowDeclarations();
    final orderBy = _orderBy();
    final limit = _limit();

    final first = withClause?.first ?? selectToken;
    return SelectStatement(
      withClause: withClause,
      distinct: distinct,
      columns: resultColumns,
      from: from,
      where: where,
      groupBy: groupBy,
      windowDeclarations: windowDecls,
      orderBy: orderBy,
      limit: limit,
    )..setSpan(first, _previous);
  }

  ValuesSelectStatement? _valuesSelect([WithClause? withClause]) {
    if (!_matchOne(TokenType.$values)) return null;
    final firstToken = _previous;

    final tuples = <Tuple>[];
    do {
      tuples.add(_consumeTuple() as Tuple);
    } while (_matchOne(TokenType.comma));

    return ValuesSelectStatement(tuples, withClause: withClause)
      ..setSpan(firstToken, _previous);
  }

  CompoundSelectPart? _compoundSelectPart() {
    if (_match(const [
      TokenType.union,
      TokenType.intersect,
      TokenType.except,
    ])) {
      final firstModeToken = _previous;
      var mode = const {
        TokenType.union: CompoundSelectMode.union,
        TokenType.intersect: CompoundSelectMode.intersect,
        TokenType.except: CompoundSelectMode.except,
      }[firstModeToken.type];
      Token? allToken;

      if (firstModeToken.type == TokenType.union && _matchOne(TokenType.all)) {
        allToken = _previous;
        mode = CompoundSelectMode.unionAll;
      }

      final select = _selectNoCompound();
      if (select == null) {
        _error('Expected a select statement here!');
      }

      return CompoundSelectPart(mode: mode!, select: select)
        ..firstModeToken = firstModeToken
        ..allToken = allToken
        ..setSpan(firstModeToken, _previous);
    }
    return null;
  }

  /// Parses an otional [AliasClause].
  AliasClause? _as() {
    Token? as;
    IdentifierToken id;

    if (_match(const [TokenType.as])) {
      as = _previous;
      id = _consumeIdentifier('Expected an identifier');
    } else if (_match(const [TokenType.identifier])) {
      id = _previous as IdentifierToken;
    } else {
      return null;
    }

    return AliasClause(id.identifier)
      ..as = as
      ..nameToken = id
      ..setSpan(as ?? id, id);
  }

  Queryable? _from() {
    if (!_matchOne(TokenType.from)) return null;
    return _queryable();
  }

  Queryable _queryable() {
    final start = _tableOrSubquery();
    // parse join, if there is one
    return _joinClause(start) ?? start;
  }

  Queryable _tableOrSubquery({bool allowAlias = true}) {
    // this is what we're parsing: https://www.sqlite.org/syntax/table-or-subquery.html
    // we currently only support regular tables, table functions and nested
    // selects
    final tableRef = _tableReferenceOrNull(allowAlias: allowAlias);
    if (tableRef != null) {
      // this is a bit hacky. If the table reference only consists of one
      // identifer and it's followed by a (, it's a table-valued function
      if (tableRef.as == null && _matchOne(TokenType.leftParen)) {
        final params = _functionParameters();
        _consume(TokenType.rightParen, 'Expected closing parenthesis');
        final alias = allowAlias ? _as() : null;

        return TableValuedFunction(
          tableRef.tableName,
          params,
          as: alias,
          schemaName: tableRef.schemaName,
        )..setSpan(tableRef.first!, _previous);
      }

      return tableRef;
    } else if (_matchOne(TokenType.leftParen)) {
      final first = _previous;
      Queryable source;

      if (_fullSelect() case final subquery?) {
        _consume(
          TokenType.rightParen,
          'Expected a right bracket to terminate the inner select',
        );

        final alias = allowAlias ? _as() : null;
        source = SelectStatementAsSource(statement: subquery, as: alias);
      } else {
        source = _queryable();
        _consume(TokenType.rightParen);

        // SQLite also allows a parenthesized table (or table-valued function)
        // to have an alias, e.g. `SELECT * FROM (t) AS x`. If there is an
        // alias inside the parentheses as well, the outer one wins.
        final alias = allowAlias ? _as() : null;
        if (alias != null) {
          switch (source) {
            case TableReference ref:
              ref.as = alias;
            case TableValuedFunction function:
              function.as = alias;
            default:
              // SQLite also accepts aliases for joins (e.g.
              // `FROM (t1 JOIN t2) AS x`), but these behave weirdly.
              errors.add(
                ParsingError(
                  alias.as ?? _previous,
                  'AS is not currently supported here',
                ),
              );
          }
        }
      }

      return source..setSpan(first, _previous);
    }

    _error('Expected a table name or a nested select statement');
  }

  TableReference? _tableReferenceOrNull({bool allowAlias = true}) {
    _suggestHint(const TableNameDescription());
    final token = _peek;
    // Let _consumeIdentifier report a quoting error for string literals.
    if (_check(TokenType.identifier) ||
        (token is StringLiteralToken && !token.binary)) {
      return _tableReference(allowAlias: allowAlias);
    }
    return null;
  }

  JoinClause? _joinClause(Queryable start) {
    var operator = _optionalJoinOperator();
    if (operator == null) {
      return null;
    }

    final joins = <Join>[];

    while (operator != null) {
      final first = _peek;

      final subquery = _tableOrSubquery();
      final constraint = _joinConstraint();

      joins.add(
        Join(operator: operator, query: subquery, constraint: constraint)
          ..setSpan(first, _previous),
      );

      // parse the next operator, if there is more than one join
      operator = _optionalJoinOperator();
    }

    return JoinClause(primary: start, joins: joins)
      ..setSpan(start.first!, _previous);
  }

  /// Parses https://www.sqlite.org/syntax/join-operator.html
  JoinOperator? _optionalJoinOperator() {
    if (_matchOne(TokenType.comma) || _matchOne(TokenType.join)) {
      return JoinOperator(
        _previous.type == TokenType.comma
            ? JoinOperatorKind.comma
            : JoinOperatorKind.none,
      )..setSpan(_previous, _previous);
    }

    const canAppearAfterNatural = {
      TokenType.left: JoinOperatorKind.left,
      TokenType.right: JoinOperatorKind.right,
      TokenType.full: JoinOperatorKind.full,
      TokenType.inner: JoinOperatorKind.inner,
    };

    final first = _peek;
    var kind = JoinOperatorKind.none;
    var natural = false;
    var outer = false;

    if (_matchOne(TokenType.natural)) {
      natural = true;
      if (_match(canAppearAfterNatural.keys)) {
        kind = canAppearAfterNatural[_previous.type]!;
      }
    } else if (_match(canAppearAfterNatural.keys)) {
      kind = canAppearAfterNatural[_previous.type]!;
    } else if (_matchOne(TokenType.cross)) {
      kind = JoinOperatorKind.cross;
    } else {
      return null;
    }

    if (kind.supportsOuterKeyword && _matchOne(TokenType.outer)) {
      outer = true;
    }

    _consume(TokenType.join);
    return JoinOperator(kind, natural: natural, outer: outer)
      ..setSpan(first, _previous);
  }

  /// Parses https://www.sqlite.org/syntax/join-constraint.html
  JoinConstraint? _joinConstraint() {
    if (_matchOne(TokenType.on)) {
      return OnConstraint(expression: expression());
    } else if (_matchOne(TokenType.using)) {
      _consume(TokenType.leftParen, 'Expected an opening paranthesis');

      final columnNames = <String>[];
      do {
        final identifier = _consume(
          TokenType.identifier,
          'Expected a column name',
        );
        columnNames.add((identifier as IdentifierToken).identifier);
      } while (_matchOne(TokenType.comma));

      _consume(TokenType.rightParen, 'Expected an closing paranthesis');

      return UsingConstraint(columnNames: columnNames);
    } else {
      return null;
    }
  }

  /// Parses a where clause if there is one at the current position
  Expression? _whereOrNull() {
    if (_matchOne(TokenType.where)) {
      return expression();
    }
    return null;
  }

  GroupBy? _groupBy() {
    if (_matchOne(TokenType.group)) {
      final groupToken = _previous;

      _consume(TokenType.by, 'Expected a "BY"');
      final by = <Expression>[];
      Expression? having;

      do {
        by.add(expression());
      } while (_matchOne(TokenType.comma));

      if (_matchOne(TokenType.having)) {
        having = expression();
      }

      return GroupBy(by: by, having: having)..setSpan(groupToken, _previous);
    } else if (_matchOne(TokenType.having)) {
      // Since SQLite 3.39, HAVING can be used without GROUP BY. The query is
      // then an aggregate over a single group.
      final havingToken = _previous;
      return GroupBy(by: [], having: expression())
        ..setSpan(havingToken, _previous);
    }
    return null;
  }

  List<NamedWindowDeclaration> _windowDeclarations() {
    final declarations = <NamedWindowDeclaration>[];
    if (_matchOne(TokenType.window)) {
      do {
        final name = _consumeIdentifier('Expected a name for the window');
        _consume(
          TokenType.as,
          'Expected AS between the window name and its definition',
        );
        final window = _windowDefinition();

        declarations.add(
          NamedWindowDeclaration(name.identifier, window)
            ..setSpan(name, _previous),
        );
      } while (_matchOne(TokenType.comma));
    }
    return declarations;
  }

  OrderByBase? _orderBy() {
    if (_matchOne(TokenType.order)) {
      final orderToken = _previous;
      _consume(TokenType.by, 'Expected "BY" after "ORDER" token');
      final terms = <OrderingTermBase>[];
      do {
        terms.add(_orderingTerm());
      } while (_matchOne(TokenType.comma));

      // If we only hit a single ordering term and that term is a Dart
      // placeholder, we can upgrade that term to a full order by placeholder.
      // This gives users more control at runtime (they can specify multiple
      // terms).
      if (terms.length == 1 && terms.single is DartOrderingTermPlaceholder) {
        final termPlaceholder = terms.single as DartOrderingTermPlaceholder;
        return DartOrderByPlaceholder(name: termPlaceholder.name)
          ..setSpan(orderToken, termPlaceholder.last!);
      }

      return OrderBy(terms: terms)..setSpan(orderToken, _previous);
    }
    return null;
  }

  OrderingTermBase _orderingTerm() {
    final expr = expression();
    final mode = _orderingModeOrNull();

    OrderingBehaviorForNulls? nulls;

    if (_matchOne(TokenType.nulls)) {
      if (_matchOne(TokenType.first)) {
        nulls = OrderingBehaviorForNulls.first;
      } else if (_matchOne(TokenType.last)) {
        nulls = OrderingBehaviorForNulls.last;
      } else {
        _error('Expected FIRST or LAST here');
      }
    }

    // if there is nothing (asc/desc, nulls first/last) after a Dart
    // placeholder, we can upgrade the expression to an ordering term
    // placeholder and let users define the mode at runtime.
    if (mode == null && nulls == null && expr is DartExpressionPlaceholder) {
      return DartOrderingTermPlaceholder(name: expr.name)
        ..setSpan(expr.first!, expr.last!);
    }

    return OrderingTerm(expression: expr, orderingMode: mode, nulls: nulls)
      ..setSpan(expr.first!, _previous);
  }

  OrderingMode? _orderingModeOrNull() {
    if (_match(const [TokenType.asc, TokenType.desc])) {
      final mode = _previous.type == TokenType.asc
          ? OrderingMode.ascending
          : OrderingMode.descending;
      return mode;
    }
    return null;
  }

  /// Parses a [Limit] clause, or returns null if there is no limit token after
  /// the current position.
  LimitBase? _limit() {
    if (!_matchOne(TokenType.limit)) return null;

    final limitToken = _previous;

    // Unintuitive, it's "$amount OFFSET $offset", but "$offset, $amount"
    // the order changes between the separator tokens.
    final first = expression();

    if (_matchOne(TokenType.comma)) {
      final separator = _previous;
      final count = expression();
      return Limit(count: count, offsetSeparator: separator, offset: first)
        ..setSpan(limitToken, _previous);
    } else if (_matchOne(TokenType.offset)) {
      final separator = _previous;
      final offset = expression();
      return Limit(count: first, offsetSeparator: separator, offset: offset)
        ..setSpan(limitToken, _previous);
    } else {
      // no offset or comma was parsed (so just LIMIT $expr). In that case, we
      // want to provide additional flexibility to the user by interpreting the
      // expression as a whole limit clause.
      if (first is DartExpressionPlaceholder) {
        return DartLimitPlaceholder(name: first.name)
          ..setSpan(limitToken, _previous);
      }
      return Limit(count: first)..setSpan(limitToken, _previous);
    }
  }

  DeleteStatement? _deleteStmt([WithClause? withClause]) {
    if (!_matchOne(TokenType.delete)) return null;
    final deleteToken = _previous;

    _consume(TokenType.from, 'Expected a FROM here');

    final table = _tableReference();

    final where = _whereOrNull();
    final returning = _returningOrNull();

    return DeleteStatement(
      withClause: withClause,
      from: table,
      where: where,
      returning: returning,
    )..setSpan(withClause?.first ?? deleteToken, _previous);
  }

  UpdateStatement? _update([WithClause? withClause]) {
    if (!_matchOne(TokenType.update)) return null;
    final updateToken = _previous;

    FailureMode? failureMode;
    if (_matchOne(TokenType.or)) {
      failureMode = UpdateStatement.failureModeFromToken(_advance().type);
    }

    final table = _tableReference();
    _consume(TokenType.set, 'Expected SET after the table name');

    final set = _setComponents();
    final from = _from();

    final where = _whereOrNull();
    final returning = _returningOrNull();
    return UpdateStatement(
      withClause: withClause,
      or: failureMode,
      table: table,
      set: set,
      from: from,
      where: where,
      returning: returning,
    )..setSpan(withClause?.first ?? updateToken, _previous);
  }

  SingleColumnSetComponent _singleColumnSetComponent() {
    final columnName = _consumeIdentifier('Expected a column name to set');
    final reference = Reference.fromTokens(columnName: columnName);
    _consume(TokenType.equal, 'Expected = after the column name');
    final expr = expression();

    return SingleColumnSetComponent(column: reference, expression: expr)
      ..setSpan(columnName, _previous);
  }

  MultiColumnSetComponent _multiColumnSetComponent() {
    final first = _consume(
      TokenType.leftParen,
      'Expected opening parenthesis before column list',
    );

    final targetColumns = <Reference>[];
    do {
      final columnName = _consumeIdentifier('Expected a column');
      targetColumns.add(Reference.fromTokens(columnName: columnName));
    } while (_matchOne(TokenType.comma));

    _consume(
      TokenType.rightParen,
      'Expected closing parenthesis after column list',
    );
    _consume(TokenType.equal, 'Expected = after the column name list');
    final tupleOrSubQuery = _consumeTuple(
      orSubQuery: true,
      usedAsRowValue: true,
    );

    return MultiColumnSetComponent(
      columns: targetColumns,
      rowValue: tupleOrSubQuery,
    )..setSpan(first, _previous);
  }

  List<SetComponent> _setComponents() {
    if (enableDriftExtensions && _matchOne(TokenType.dollarSignVariable)) {
      final token = _previous as DollarSignVariableToken;
      final placeholder = DartInsertablePlaceholder(name: token.name)
        ..token = token
        ..setSpan(token, token);

      return [placeholder];
    }

    final set = <SetComponent>[];
    do {
      if (_check(TokenType.leftParen)) {
        set.add(_multiColumnSetComponent());
      } else {
        set.add(_singleColumnSetComponent());
      }
    } while (_matchOne(TokenType.comma));

    return set;
  }

  InsertStatement? _insertStmt([WithClause? withClause]) {
    if (!_match(const [TokenType.insert, TokenType.replace])) return null;

    final firstToken = _previous;
    InsertMode? insertMode;
    if (_previous.type == TokenType.insert) {
      // insert modes can have a failure clause (INSERT OR xxx)
      if (_matchOne(TokenType.or)) {
        const tokensToModes = {
          TokenType.replace: InsertMode.insertOrReplace,
          TokenType.rollback: InsertMode.insertOrRollback,
          TokenType.abort: InsertMode.insertOrAbort,
          TokenType.fail: InsertMode.insertOrFail,
          TokenType.ignore: InsertMode.insertOrIgnore,
        };

        if (_match(tokensToModes.keys)) {
          insertMode = tokensToModes[_previous.type];
        } else {
          _error(
            'After the INSERT OR, expected an insert mode '
            '(REPLACE, ROLLBACK, etc.)',
          );
        }
      } else {
        insertMode = InsertMode.insert;
      }
    } else {
      // if it wasn't an insert, it must have been a replace
      insertMode = InsertMode.replace;
    }
    assert(insertMode != null);
    _consume(TokenType.into, 'Expected INSERT INTO');

    final table = _tableReference();
    final targetColumns = <Reference>[];

    if (_matchOne(TokenType.leftParen)) {
      do {
        final columnRef = _consumeIdentifier('Expected a column');
        targetColumns.add(Reference.fromTokens(columnName: columnRef));
      } while (_matchOne(TokenType.comma));

      _consume(
        TokenType.rightParen,
        'Expected closing parenthesis after column list',
      );
    }
    final source = _insertSource();
    final upsert = <UpsertClauseEntry>[];
    while (_check(TokenType.on)) {
      upsert.add(_upsertClauseEntry());
    }
    final returning = _returningOrNull();

    return InsertStatement(
      withClause: withClause,
      mode: insertMode!,
      table: table,
      targetColumns: targetColumns,
      source: source,
      upsert: upsert.isEmpty
          ? null
          : (UpsertClause(upsert)
              ..setSpan(upsert.first.first!, upsert.last.last!)),
      returning: returning,
    )..setSpan(withClause?.first ?? firstToken, _previous);
  }

  InsertSource _insertSource() {
    if (_matchOne(TokenType.$values)) {
      final first = _previous;
      final values = <Tuple>[];
      do {
        // it will be a tuple, we don't turn on "orSubQuery"
        values.add(_consumeTuple() as Tuple);
      } while (_matchOne(TokenType.comma));

      return ValuesSource(values)..setSpan(first, _previous);
    } else if (_matchOne(TokenType.$default)) {
      final first = _previous;
      _consume(TokenType.$values, 'Expected DEFAULT VALUES');
      return DefaultValues()..setSpan(first, _previous);
    } else if (enableDriftExtensions &&
        _matchOne(TokenType.dollarSignVariable)) {
      final token = _previous as DollarSignVariableToken;
      return DartInsertablePlaceholder(name: token.name)
        ..token = token
        ..setSpan(token, token);
    } else {
      final first = _previous;
      return SelectInsertSource(
        _fullSelect() ?? _error('Expeced a select statement'),
      )..setSpan(first, _previous);
    }
  }

  UpsertClauseEntry _upsertClauseEntry() {
    final first = _consume(TokenType.on);
    _consume(TokenType.conflict, 'Expected CONFLICT keyword for upsert clause');

    List<IndexedColumn>? indexedColumns;
    Expression? where;
    if (_matchOne(TokenType.leftParen)) {
      indexedColumns = _indexedColumns();

      _consume(TokenType.rightParen, 'Expected closing paren here');
      if (_matchOne(TokenType.where)) {
        where = expression();
      }
    }

    _consume(
      TokenType.$do,
      'Expected DO, followed by the action (NOTHING or UPDATE SET)',
    );

    final UpsertAction action;
    if (_matchOne(TokenType.nothing)) {
      action = DoNothing()..setSpan(_previous, _previous);
    } else if (_check(TokenType.update)) {
      action = _doUpdate();
    } else {
      _error('Expected NOTHING or UPDATE SET after DO');
    }

    return UpsertClauseEntry(
      onColumns: indexedColumns,
      where: where,
      action: action,
    )..setSpan(first, _previous);
  }

  DoUpdate _doUpdate() {
    _consume(TokenType.update, 'Expected UPDATE SET keyword here');
    final first = _previous;
    _consume(TokenType.set, 'Expected UPDATE SET keyword here');

    final set = _setComponents();
    Expression? where;
    if (_matchOne(TokenType.where)) {
      where = expression();
    }

    return DoUpdate(set, where: where)..setSpan(first, _previous);
  }

  /// https://www.sqlite.org/syntax/window-defn.html
  WindowDefinition _windowDefinition() {
    _consume(TokenType.leftParen, 'Expected opening parenthesis');
    final leftParen = _previous;

    String? baseWindowName;
    OrderByBase? orderBy;

    final partitionBy = <Expression>[];
    if (_matchOne(TokenType.identifier)) {
      baseWindowName = (_previous as IdentifierToken).identifier;
    }

    if (_matchOne(TokenType.partition)) {
      _consume(TokenType.by, 'Expected PARTITION BY');
      do {
        partitionBy.add(expression());
      } while (_matchOne(TokenType.comma));
    }

    if (_peek.type == TokenType.order) {
      orderBy = _orderBy();
    }

    final spec = _frameSpec();

    _consume(TokenType.rightParen, 'Expected closing parenthesis');
    return WindowDefinition(
      baseWindowName: baseWindowName,
      partitionBy: partitionBy,
      orderBy: orderBy,
      frameSpec: spec,
    )..setSpan(leftParen, _previous);
  }

  /// https://www.sqlite.org/syntax/frame-spec.html
  FrameSpec? _frameSpec() {
    if (!_match(const [TokenType.range, TokenType.rows, TokenType.groups])) {
      return null;
    }

    final typeToken = _previous;

    final frameType = const {
      TokenType.range: FrameType.range,
      TokenType.rows: FrameType.rows,
      TokenType.groups: FrameType.groups,
    }[typeToken.type];

    FrameBoundary start, end;

    // if there is no between token, we just read the start boundary and set the
    // end to currentRow. See the link in the docs
    if (_matchOne(TokenType.between)) {
      start = _frameBoundary(isStartBounds: true, parseExprFollowing: true);
      _consume(TokenType.and, 'Expected AND followed by the ending boundary');
      end = _frameBoundary(isStartBounds: false, parseExprFollowing: true);
    } else {
      // <expr> FOLLOWING is not supported in the short-hand syntax
      start = _frameBoundary(isStartBounds: true, parseExprFollowing: false);
      end = FrameBoundary.currentRow();
    }

    var exclude = ExcludeMode.noOthers;
    if (_matchOne(TokenType.exclude)) {
      if (_matchOne(TokenType.ties)) {
        exclude = ExcludeMode.ties;
      } else if (_matchOne(TokenType.group)) {
        exclude = ExcludeMode.group;
      } else if (_matchOne(TokenType.current)) {
        _consume(TokenType.row, 'Expected EXCLUDE CURRENT ROW');
        exclude = ExcludeMode.currentRow;
      } else if (_matchOne(TokenType.no)) {
        _consume(TokenType.others, 'Expected EXCLUDE NO OTHERS');
        exclude = ExcludeMode.noOthers;
      }
    }

    return FrameSpec(
      type: frameType,
      excludeMode: exclude,
      start: start,
      end: end,
    )..setSpan(typeToken, _previous);
  }

  FrameBoundary _frameBoundary({
    bool isStartBounds = true,
    bool parseExprFollowing = true,
  }) {
    // the CURRENT ROW boundary is supported for all modes
    if (_matchOne(TokenType.current)) {
      _consume(TokenType.row, 'Expected ROW to finish CURRENT ROW boundary');
      return FrameBoundary.currentRow();
    }
    if (_matchOne(TokenType.unbounded)) {
      // if this is a start boundary, only UNBOUNDED PRECEDING makes sense.
      // Otherwise, only UNBOUNDED FOLLOWING makes sense
      if (isStartBounds) {
        _consume(TokenType.preceding, 'Expected UNBOUNDED PRECEDING');
        return FrameBoundary.unboundedPreceding();
      } else {
        _consume(TokenType.following, 'Expected UNBOUNDED FOLLOWING');
        return FrameBoundary.unboundedFollowing();
      }
    }

    // ok, not unbounded or CURRENT ROW. It must be <expr> PRECEDING|FOLLOWING
    // then
    final amount = expression();
    if (parseExprFollowing && _matchOne(TokenType.following)) {
      return FrameBoundary.following(amount);
    } else if (_matchOne(TokenType.preceding)) {
      return FrameBoundary.preceding(amount);
    }

    _error('Expected either PRECEDING or FOLLOWING here');
  }

  Returning? _returningOrNull() {
    if (!_matchOne(TokenType.returning)) return null;

    final previous = _previous;
    return Returning(_resultColumns())..setSpan(previous, _previous);
  }

  List<ResultColumn> _resultColumns() {
    final columns = <ResultColumn>[];
    var isFirst = true;

    do {
      // While there must be at least one column, making the first optional
      // allows for better error recovery in queries like `SELECT   FROM ...`.
      final column = _resultColumn(optional: isFirst);
      if (column == null) {
        errors.add(ParsingError(_peek, 'Expected a result column here.'));
        break;
      }

      columns.add(column);
      isFirst = false;
    } while (_matchOne(TokenType.comma));

    return columns;
  }

  /// Parses a [ResultColumn] or throws if none is found.
  /// https://www.sqlite.org/syntax/result-column.html
  ResultColumn? _resultColumn({bool optional = false}) {
    if (_matchOne(TokenType.star)) {
      return StarResultColumn(null)..setSpan(_previous, _previous);
    }

    // parsing for the nested query column
    if (enableDriftExtensions && _matchOne(TokenType.list)) {
      final list = _previous;

      _consume(TokenType.leftParen, 'Expected opening parenthesis after LIST');

      final statement = _fullSelect();
      if (statement == null || statement is! SelectStatement) {
        _error('Expected a select statement here');
      }

      _consume(
        TokenType.rightParen,
        'Expected closing parenthesis to finish LIST expression',
      );

      final as = _as();
      return NestedQueryColumn(select: statement, as: as)
        ..setSpan(list, _previous);
    }

    final tokenBefore = _peek;
    Expression expr;

    {
      final parser = _ExpressionParser(
        this,
        allowResultColumn: true,
        optional: optional,
      );
      try {
        expr = parser._fullExpression();
      } on _ParsedResultColumn catch (e) {
        return e._resultColumn;
      } on _NoExpressionFound {
        return null;
      }
    }

    MappedBy? mappedBy;
    if (enableDriftExtensions && _matchOne(TokenType.mapped)) {
      final mapped = _previous;
      _consume(TokenType.by, 'Expected `BY` to follow `MAPPED` here');

      final dart = _consume(
        TokenType.inlineDart,
        'Expected Dart converter in backticks',
      );
      mappedBy = MappedBy(null, dart as InlineDartToken)..setSpan(mapped, dart);
    }

    final as = _as();

    return ExpressionResultColumn(expression: expr, mappedBy: mappedBy, as: as)
      ..setSpan(tokenBefore, _previous);
  }

  SchemaStatement? _create() {
    if (!_matchOne(TokenType.create)) return null;

    if (_check(TokenType.table) || _check(TokenType.virtual)) {
      return _createTable();
    } else if (_check(TokenType.trigger)) {
      return _createTrigger();
    } else if (_check(TokenType.unique) || _check(TokenType.$index)) {
      return _createIndex();
    } else if (_check(TokenType.view)) {
      return _createView();
    }

    _error(
      'Expected a TABLE, TRIGGER, INDEX or VIEW to be defined after the CREATE keyword.',
    );
  }

  /// Parses a `CREATE TABLE` statement, assuming that the `CREATE` token has
  /// already been matched.
  TableInducingStatement _createTable() {
    final first = _previous;
    assert(first.type == TokenType.create);

    final virtual = _matchOne(TokenType.virtual);

    _consume(TokenType.table, 'Expected TABLE keyword here');

    final ifNotExists = _ifNotExists();

    final tableIdentifier = _consumeIdentifier('Expected a table name');

    if (virtual) {
      return _virtualTable(first, ifNotExists, tableIdentifier);
    }

    // we don't currently support CREATE TABLE x AS SELECT ... statements
    final leftParen = _consume(
      TokenType.leftParen,
      'Expected opening parenthesis to list columns',
    );

    final columns = <ColumnDefinition>[];
    final tableConstraints = <TableConstraint>[];
    // the columns must come before the table constraints!
    var encounteredTableConstraint = false;

    _withErrorRecovery(InParentheses(leftParen), () {
      do {
        _withErrorRecovery(InCommaSeparatedList(), () {
          final tableConstraint = tableConstraintOrNull();

          if (tableConstraint != null) {
            encounteredTableConstraint = true;
            tableConstraints.add(tableConstraint);
          } else {
            if (encounteredTableConstraint) {
              _error('Expected another table constraint');
            } else {
              columns.add(columnDefinition());
            }
          }

          if (!_checkAny([TokenType.comma, TokenType.rightParen])) {
            _error(
              'Unrecognized table or column constraint, expected comma or '
              'closing parenthesis here.',
            );
          }
        });
      } while (_matchOne(TokenType.comma));
    });

    final rightParen = _consume(
      TokenType.rightParen,
      'Expected closing parenthesis',
    );

    var withoutRowId = false;
    var isStrict = false;
    Token? strict;

    // Parses a `WITHOUT ROWID` or a `STRICT` keyword. Returns if either such
    // option has been parsed.
    bool tableOptions() {
      if (_matchOne(TokenType.strict)) {
        isStrict = true;
        strict = _previous;
        return true;
      } else if (_matchOne(TokenType.without)) {
        _consume(
          TokenType.rowid,
          'Expected ROWID to complete the WITHOUT ROWID part',
        );
        withoutRowId = true;
        return true;
      }

      return false;
    }

    // Table options can be seperated by comma, but they're not required either.
    if (tableOptions()) {
      while (_matchOne(TokenType.comma)) {
        if (!tableOptions()) {
          _error('Expected WITHOUT ROWID or STRICT here!');
        }
      }
    }

    final overriddenName = _driftTableName();

    return CreateTableStatement(
        ifNotExists: ifNotExists,
        tableName: tableIdentifier.identifier,
        withoutRowId: withoutRowId,
        columns: columns,
        tableConstraints: tableConstraints,
        isStrict: isStrict,
        driftTableName: overriddenName,
      )
      ..setSpan(first, _previous)
      ..openingBracket = leftParen
      ..tableNameToken = tableIdentifier
      ..closingBracket = rightParen
      ..strict = strict;
  }

  /// Parses a `CREATE VIRTUAL TABLE` statement, after the `CREATE VIRTUAL TABLE <name>`
  /// tokens have already been read.
  CreateVirtualTableStatement _virtualTable(
    Token first,
    bool ifNotExists,
    IdentifierToken nameToken,
  ) {
    _consume(TokenType.using, 'Expected USING for virtual table declaration');
    final moduleName = _consumeIdentifier('Expected a module name');
    final args = <FileSpan>[];

    if (_matchOne(TokenType.leftParen) && !_matchOne(TokenType.rightParen)) {
      // SQLite allows empty parentheses, which pass no arguments.
      // Module arguments may contain any token, including semicolons. Only
      // a top-level comma or the matching closing parenthesis ends one.
      Token? currentStart;
      var levelOfParens = 0;

      void addCurrent() {
        if (currentStart == null) {
          _error('Expected at least one token for the previous argument');
        } else {
          args.add(currentStart!.span.expand(_previous.span));
          currentStart = null;
        }
      }

      for (;;) {
        // begin reading a single argument, which is stopped by a comma at the
        // top level or maybe with a ), if the current depth is one
        while (_peek.type != TokenType.rightParen &&
            (_peek.type != TokenType.comma || levelOfParens > 0) &&
            !_isAtEnd) {
          _advance();
          if (_previous.type == TokenType.leftParen) {
            levelOfParens++;
          }
          currentStart ??= _previous;
        }

        if (_isAtEnd) {
          // The statement ended before the argument list was closed.
          _error('Expected closing parenthesis');
        }

        // if we just read the last ) of the argument list, finish. Otherwise
        // just handle the ) and continue reading the same argument
        if (_peek.type == TokenType.rightParen) {
          levelOfParens--;
          if (levelOfParens < 0) {
            addCurrent();
            _advance(); // consume the rightParen
            break;
          } else {
            _advance(); // add the rightParen to the current argument
            continue;
          }
        }

        // finished while loop above, but not with a ), so it must be a comma
        // that finishes the current argument
        assert(_peek.type == TokenType.comma);
        addCurrent();
        _advance(); // consume the comma
      }
    }

    final driftTableName = _driftTableName();
    return CreateVirtualTableStatement(
        ifNotExists: ifNotExists,
        tableName: nameToken.identifier,
        moduleName: moduleName.identifier,
        arguments: args,
        driftTableName: driftTableName,
      )
      ..setSpan(first, _previous)
      ..tableNameToken = nameToken
      ..moduleNameToken = moduleName;
  }

  DriftTableName? _driftTableName({bool supportAs = true}) {
    final types = supportAs
        ? const [TokenType.as, TokenType.$with]
        : [TokenType.$with];

    if (enableDriftExtensions && (_match(types))) {
      return _startedDriftTableName(_previous);
    }
    return null;
  }

  DriftTableName _startedDriftTableName(Token first) {
    final useExisting = _previous.type == TokenType.$with;
    final name = _consumeIdentifier(
      'Expected the name for the data class',
    ).identifier;
    String? constructorName;

    if (_matchOne(TokenType.dot)) {
      constructorName = _consumeIdentifier(
        'Expected name of the constructor to use after the dot',
      ).identifier;
    }

    return DriftTableName(
      useExistingDartClass: useExisting,
      overriddenDataClassName: name,
      constructorName: constructorName,
    )..setSpan(first, _previous);
  }

  /// Parses a "CREATE TRIGGER" statement, assuming that the create token has
  /// already been consumed.
  CreateTriggerStatement _createTrigger() {
    final create = _previous;
    assert(create.type == TokenType.create);

    _consume(TokenType.trigger);

    final ifNotExists = _ifNotExists();
    final trigger = _consumeIdentifier('Expected a name for the identifier');

    TriggerMode mode;
    if (_matchOne(TokenType.before)) {
      mode = TriggerMode.before;
    } else if (_matchOne(TokenType.after)) {
      mode = TriggerMode.after;
    } else if (_matchOne(TokenType.instead)) {
      _consume(TokenType.of, 'Expected OF after INSTEAD');
      mode = TriggerMode.insteadOf;
    } else {
      mode = TriggerMode.before;
    }

    TriggerTarget target;
    if (_matchOne(TokenType.delete)) {
      target = DeleteTarget()
        ..deleteToken = _previous
        ..setSpan(_previous, _previous);
    } else if (_matchOne(TokenType.insert)) {
      target = InsertTarget()
        ..insertToken = _previous
        ..setSpan(_previous, _previous);
    } else {
      final updateToken = _consume(
        TokenType.update,
        'Expected DELETE, INSERT or UPDATE as a trigger',
      );
      final names = <Reference>[];

      if (_matchOne(TokenType.of)) {
        do {
          final name = _consumeIdentifier('Expected column name in ON clause');
          final reference = Reference.fromTokens(columnName: name);
          names.add(reference);
        } while (_matchOne(TokenType.comma));
      }

      target = UpdateTarget(names)
        ..updateToken = updateToken
        ..setSpan(updateToken, _previous);
    }

    _consume(TokenType.on, 'Expected ON');
    final tableRef = _tableReference(allowAlias: false);

    if (_matchOne(TokenType.$for)) {
      const msg = 'Expected FOR EACH ROW';
      _consume(TokenType.each, msg);
      _consume(TokenType.row, msg);
    }

    Expression? when;
    if (_matchOne(TokenType.when)) {
      when = expression();
    }

    final block = _consumeBlock();

    return CreateTriggerStatement(
        ifNotExists: ifNotExists,
        triggerName: trigger.identifier,
        mode: mode,
        target: target,
        onTable: tableRef,
        when: when,
        action: block,
      )
      ..setSpan(create, _previous)
      ..triggerNameToken = trigger;
  }

  /// Parses a [CreateViewStatement]. The `CREATE` token must have already been
  /// accepted.
  CreateViewStatement _createView() {
    final create = _previous;
    assert(create.type == TokenType.create);

    _consume(TokenType.view);

    final ifNotExists = _ifNotExists();
    final name = _consumeIdentifier('Expected a name for this view');

    DriftTableName? driftTableName;
    var skippedToSelect = false;

    if (enableDriftExtensions) {
      if (_check(TokenType.$with)) {
        driftTableName = _driftTableName();
      } else if (_matchOne(TokenType.as)) {
        // This can either be a data class name or the beginning of the select
        if (_check(TokenType.identifier)) {
          // It's a data class name
          driftTableName = _startedDriftTableName(_previous);
        } else {
          // No, we'll expect the SELECT next.
          skippedToSelect = true;
        }
      }
    }

    List<String>? columnNames;
    if (!skippedToSelect) {
      if (_matchOne(TokenType.leftParen)) {
        columnNames = _columnNames();
        _consume(TokenType.rightParen, 'Expected closing bracket');
      }

      _consume(TokenType.as, 'Expected AS SELECT');
    }

    final query = _fullSelect();
    if (query == null) {
      _error('Expected a SELECT statement here');
    }

    return CreateViewStatement(
        ifNotExists: ifNotExists,
        viewName: name.identifier,
        columns: columnNames,
        query: query,
        driftTableName: driftTableName,
      )
      ..viewNameToken = name
      ..setSpan(create, _previous);
  }

  /// Parses a [CreateIndexStatement]. The `CREATE` token must have already been
  /// accepted.
  CreateIndexStatement _createIndex() {
    final create = _previous;
    assert(create.type == TokenType.create);

    final unique = _matchOne(TokenType.unique);
    _consume(TokenType.$index, 'Expected INDEX keyword here');

    final ifNotExists = _ifNotExists();
    final name = _consumeIdentifier('Expected a name for this index');

    _consume(TokenType.on, 'Expected ON table');
    final tableRef = _tableReference(allowAlias: false);
    _consume(TokenType.leftParen, 'Expected indexed columns in parentheses');

    final indexes = _indexedColumns();

    _consume(TokenType.rightParen, 'Expected closing bracket');

    Expression? where;
    if (_matchOne(TokenType.where)) {
      where = expression();
    }

    return CreateIndexStatement(
        indexName: name.identifier,
        unique: unique,
        ifNotExists: ifNotExists,
        on: tableRef,
        columns: indexes,
        where: where,
      )
      ..nameToken = name
      ..setSpan(create, _previous);
  }

  List<String> _columnNames() {
    final columns = <String>[];
    do {
      final colName = _consumeIdentifier('Expected a name for this column');

      columns.add(colName.identifier);
    } while (_matchOne(TokenType.comma));

    return columns;
  }

  List<IndexedColumn> _indexedColumns() {
    final indexes = <IndexedColumn>[];
    do {
      final expr = expression();
      final mode = _orderingModeOrNull();

      indexes.add(IndexedColumn(expr, mode)..setSpan(expr.first!, _previous));
    } while (_matchOne(TokenType.comma));

    return indexes;
  }

  DropStatement _drop() {
    _consume(TokenType.drop);
    final first = _previous;
    if (!_match(const [
      TokenType.$index,
      TokenType.table,
      TokenType.trigger,
      TokenType.view,
    ])) {
      _error('Expected INDEX, TABLE, TRIGGER or VIEW here');
    }

    final typeToken = _previous;
    final type = switch (_previous.type) {
      TokenType.$index => DropType.$index,
      TokenType.table => DropType.table,
      TokenType.trigger => DropType.trigger,
      TokenType.view => DropType.view,
      _ => throw AssertionError(),
    };

    var ifExists = _matchOne(TokenType.$if);
    if (ifExists) {
      _consume(TokenType.exists);
    }

    final TableReference(:schemaName, :tableName) = _tableReference(
      allowAlias: false,
    );

    return DropStatement(
        type: type,
        schemaName: schemaName,
        elementName: tableName,
        ifExists: ifExists,
      )
      ..setSpan(first, _previous)
      ..typeToken = typeToken;
  }

  ReindexStatement _reindex() {
    final first = _consume(TokenType.reindex);
    final TableReference(:schemaName, :tableName) = _tableReference(
      allowAlias: false,
    );

    return ReindexStatement(elementName: tableName, schemaName: schemaName)
      ..setSpan(first, _previous);
  }

  VacuumStatement _vacuum() {
    final first = _consume(TokenType.vacuum);
    final schemaName =
        _matchOneAndGet(TokenType.identifier) as IdentifierToken?;
    final into = _matchOne(TokenType.into) ? expression() : null;

    return VacuumStatement(schemaName: schemaName?.identifier, into: into)
      ..setSpan(first, _previous);
  }

  AttachStatement _attach() {
    final first = _consume(TokenType.attach);
    _matchOne(TokenType.database);
    final path = expression();
    final as = _as() ?? _error('Expected AS');

    return AttachStatement(path: path, as: as)..setSpan(first, _previous);
  }

  DetachStatement _detach() {
    final first = _consume(TokenType.detach);
    _matchOne(TokenType.database);

    final schemaName = _consumeIdentifier('Expected name of schema');
    return DetachStatement(schemaName.identifier)..setSpan(first, schemaName);
  }

  AnalyzeStatement _analyze() {
    final first = _consume(TokenType.analyze);
    final tableRef = _tableReferenceOrNull(allowAlias: false);

    return AnalyzeStatement(
      schemaName: tableRef?.schemaName,
      elementName: tableRef?.tableName,
    )..setSpan(first, _previous);
  }

  PragmaCommand _pragma() {
    final first = _consume(TokenType.pragma);
    final name = _tableReference(allowAlias: false);

    Expression? value;
    void readValue() {
      if (_signedNumberOrNull() ?? _literalOrNull() case final literal?) {
        value = literal;
      } else {
        final id = _consumeIdentifier('Expected value', lenient: true);
        value = Reference.fromTokens(columnName: id);
      }
    }

    if (_matchOne(TokenType.equal)) {
      readValue();
    } else if (_matchOne(TokenType.leftParen)) {
      readValue();
      _consume(TokenType.rightParen);
    }

    return PragmaCommand(
      schemaName: name.schemaName,
      pragmaName: name.tableName,
      value: value,
    )..setSpan(first, _previous);
  }

  SavepointStatement _savepoint() {
    final first = _consume(TokenType.savepoint);
    final name = _consumeIdentifier('Expected SAVEPOINT name');

    return SavepointStatement(name.identifier)..setSpan(first, name);
  }

  ReleaseStatement _release() {
    final first = _consume(TokenType.release);
    _matchOne(TokenType.savepoint);
    final name = _consumeIdentifier('Expected SAVEPOINT name');
    return ReleaseStatement(name.identifier)..setSpan(first, name);
  }

  RollbackStatement _rollback() {
    final first = _consume(TokenType.rollback);
    _matchOne(TokenType.transaction);

    String? name;
    if (_matchOne(TokenType.to)) {
      _matchOne(TokenType.savepoint);
      name = _consumeIdentifier('Expected SAVEPOINT name').identifier;
    }

    return RollbackStatement(toSavepoint: name)..setSpan(first, _previous);
  }

  AlterTableStatement _alterTable() {
    final first = _consume(TokenType.alter);
    _consume(TokenType.table);

    final name = _tableReference(allowAlias: false);
    final instruction = _alterTableInstruction();

    return AlterTableStatement(name, instruction)..setSpan(first, _previous);
  }

  AlterTableInstruction _alterTableInstruction() {
    if (_matchOne(TokenType.rename)) {
      final first = _previous;

      if (_matchOne(TokenType.to)) {
        final name = _consumeIdentifier('Expected new table name');
        return RenameTo(name.identifier)
          ..setSpan(first, _previous)
          ..newTableNameToken = name;
      } else {
        _matchOne(TokenType.column);
        final oldName = _consumeIdentifier('Expected old name');
        _consume(TokenType.to);
        final newName = _consumeIdentifier('Expected new name');
        return RenameColumnTo(
            Reference.fromTokens(columnName: oldName),
            newName.identifier,
          )
          ..setSpan(first, _previous)
          ..newNameToken = newName;
      }
    }

    if (_matchOne(TokenType.add)) {
      final first = _previous;

      final constraint = tableConstraintOrNull(parseOnlyCheckConstraints: true);
      if (constraint != null) {
        return AddConstraint(checkTable: constraint as CheckTable)
          ..setSpan(first, _previous);
      }

      _matchOne(TokenType.column);
      return AddColumn(columnDefinition())..setSpan(first, _previous);
    }

    if (_matchOne(TokenType.drop)) {
      final first = _previous;

      final constraintName = _constraintNameOrNull();
      if (constraintName != null) {
        return DropConstraint(name: constraintName.identifier)
          ..setSpan(first, _previous);
      }

      _matchOne(TokenType.column);
      final name = _consumeIdentifier(
        'Expected column to drop or CONSTRAINT keyword',
      );
      return DropColumn(Reference.fromTokens(columnName: name))
        ..setSpan(first, _previous);
    }

    if (_matchOne(TokenType.alter)) {
      final first = _previous;
      _matchOne(TokenType.column);
      final name = _consumeIdentifier('Expected column to alter');
      AlterColumnInstruction instr;
      if (_matchOne(TokenType.set)) {
        final first = _previous;
        _consume(TokenType.not);
        _consume(TokenType.$null);
        final conflictClause = _conflictClauseOrNull();
        instr = AlterColumnSetNotNull(onConflict: conflictClause)
          ..setSpan(first, _previous);
      } else if (_matchOne(TokenType.drop)) {
        final first = _previous;
        _consume(TokenType.not);
        _consume(TokenType.$null);
        instr = AlterColumnDropNotNull()..setSpan(first, _previous);
      } else {
        _error('Expected SET NOT NULL or DROP NOT NULL here');
      }

      return AlterColumn(columnName: name.identifier, instruction: instr)
        ..columnNameToken = name
        ..setSpan(first, _previous);
    }

    _error('Expected RENAME, ADD or DROP instruction here');
  }

  /// Parses `IF NOT EXISTS` | epsilon
  bool _ifNotExists() {
    if (_matchOne(TokenType.$if)) {
      _consume(TokenType.not, 'Expected IF to be followed by NOT EXISTS');
      _consume(TokenType.exists, 'Expected IF NOT to be followed by EXISTS');
      return true;
    }
    return false;
  }

  ColumnDefinition columnDefinition() {
    final name = _consumeIdentifier('Expected a column name');

    final typeTokens = _typeName();
    String? typeName;

    if (typeTokens != null) {
      typeName = typeTokens.lexeme;
    }

    final constraints = <ColumnConstraint>[];
    ColumnConstraint? constraint;
    while ((constraint = _columnConstraint(orNull: true)) != null) {
      constraints.add(constraint!);
    }

    return ColumnDefinition(
        columnName: name.identifier,
        typeName: typeName,
        constraints: constraints,
      )
      ..setSpan(name, _previous)
      ..typeNames = typeTokens
      ..nameToken = name;
  }

  List<Token>? _typeName({bool multipleWords = true}) {
    if (enableDriftExtensions && _matchOne(TokenType.inlineDart)) {
      return [_previous];
    }

    // sqlite doesn't really define what a type name is and has very loose rules
    // at turning them into a type affinity. We support this pattern:
    // typename = identifier+ [ "(" { identifier | comma | signed_number } ")" ]
    // Multiple words are allowed, like `DOUBLE PRECISION`.
    if (!_matchOne(TokenType.identifier)) return null;

    final typeNames = [_previous];
    // SQLite would read MySQL's `AUTO_INCREMENT` as part of the type, but that's
    // almost certainly a mistake that we want to keep reporting.
    while (multipleWords &&
        _peek.lexeme.toUpperCase() != 'AUTO_INCREMENT' &&
        _matchOne(TokenType.identifier)) {
      typeNames.add(_previous);
    }

    if (_matchOne(TokenType.leftParen)) {
      typeNames.add(_previous);

      const inBrackets = [
        TokenType.identifier,
        TokenType.comma,
        TokenType.numberLiteral,
        TokenType.plus,
        TokenType.minus,
      ];
      while (_match(inBrackets)) {
        typeNames.add(_previous);
      }

      _consume(
        TokenType.rightParen,
        'Expected closing parenthesis to finish type name',
      );
      typeNames.add(_previous);
    }

    return typeNames;
  }

  Expression? _signedNumberOrNull() {
    if (_match(const [TokenType.plus, TokenType.minus])) {
      // Signed number
      final operator = _previous;
      return UnaryExpression(operator, _numericLiteral())
        ..setSpan(operator, _previous);
    } else {
      return null;
    }
  }

  ColumnConstraint? _columnConstraint({bool orNull = false}) {
    final first = _peek;

    final resolvedName = _constraintNameOrNull()?.identifier;

    if (_matchOne(TokenType.primary)) {
      _suggestHint(HintDescription.token(TokenType.key));
      _consume(TokenType.key, 'Expected KEY to complete PRIMARY KEY clause');

      final mode = _orderingModeOrNull();
      final conflict = _conflictClauseOrNull();

      _suggestHint(HintDescription.token(TokenType.autoincrement));
      final hasAutoInc = _matchOne(TokenType.autoincrement);

      return PrimaryKeyColumn(
        resolvedName,
        autoIncrement: hasAutoInc,
        mode: mode,
        onConflict: conflict,
      )..setSpan(first, _previous);
    }
    if (_matchOne(TokenType.$null)) {
      final nullToken = _previous;
      return NullColumnConstraint(resolvedName, $null: nullToken)
        ..setSpan(nullToken, nullToken);
    }
    if (_matchOne(TokenType.not)) {
      _suggestHint(HintDescription.token(TokenType.$null));

      final notToken = _previous;
      final nullToken = _consume(
        TokenType.$null,
        'Expected NULL to complete NOT NULL',
      );

      return NotNull(resolvedName, onConflict: _conflictClauseOrNull())
        ..setSpan(first, _previous)
        ..not = notToken
        ..$null = nullToken;
    }
    if (_matchOne(TokenType.unique)) {
      return UniqueColumn(resolvedName, _conflictClauseOrNull())
        ..setSpan(first, _previous);
    }
    if (_matchOne(TokenType.check)) {
      final expr = _expressionInParentheses();
      return CheckColumn(resolvedName, expr)..setSpan(first, _previous);
    }
    if (_matchOne(TokenType.$default)) {
      final expr =
          _signedNumberOrNull() ??
          _literalOrNull() ??
          _expressionInParentheses();

      return Default(resolvedName, expr)..setSpan(first, _previous);
    }
    if (_matchOne(TokenType.collate)) {
      final collation = _consumeIdentifier('Expected the collation name');

      return CollateConstraint(resolvedName, collation.identifier)
        ..setSpan(first, _previous);
    }
    final generated = _matchOne(TokenType.generated);
    if (generated) _consume(TokenType.always);
    // `GENERATED ALWAYS` is optional. Without it, only look at `AS` when a
    // parenthesis follows, since drift uses `AS name` for the Dart name.
    if (generated ||
        (_peek.type == TokenType.as &&
            tokens.keywordLookahead2().$2?.type == TokenType.leftParen)) {
      _consume(TokenType.as);

      _consume(TokenType.leftParen);
      final expr = expression();
      _consume(TokenType.rightParen);
      bool isStored;

      if (_matchOne(TokenType.stored)) {
        isStored = true;
      } else if (_matchOne(TokenType.virtual)) {
        isStored = false;
      } else {
        isStored = false;
      }

      return GeneratedAs(expr, name: resolvedName, stored: isStored)
        ..setSpan(first, _previous);
    }
    if (_peek.type == TokenType.references) {
      final clause = _foreignKeyClause();
      return ForeignKeyColumnConstraint(resolvedName, clause)
        ..setSpan(first, _previous);
    }

    if (enableDriftExtensions && _matchOne(TokenType.mapped)) {
      _consume(TokenType.by, 'Expected a MAPPED BY constraint');

      final dartExpr = _consume(
        TokenType.inlineDart,
        'Expected Dart expression in backticks',
      );

      return MappedBy(resolvedName, dartExpr as InlineDartToken)
        ..setSpan(first, _previous);
    }
    if (enableDriftExtensions && _matchOne(TokenType.json)) {
      final jsonToken = _previous;
      final keyToken = _consume(
        TokenType.key,
        'Expected a JSON KEY constraint',
      );
      final name = _consumeIdentifier('Expected a name for for the json key');

      return JsonKey(resolvedName, name)
        ..setSpan(first, _previous)
        ..json = jsonToken
        ..key = keyToken;
    }
    if (enableDriftExtensions && _matchOne(TokenType.as)) {
      final asToken = _previous;
      final nameToken = _consumeIdentifier('Expected Dart getter name');

      return DriftDartName(resolvedName, nameToken)
        ..setSpan(first, _previous)
        ..as = asToken;
    }

    // no known column constraint matched. If orNull is set and we're not
    // guaranteed to be in a constraint clause (started with CONSTRAINT), we
    // can return null
    if (orNull && resolvedName == null) {
      return null;
    }
    _error('Expected a constraint (primary key, nullability, etc.)');
  }

  TableConstraint? tableConstraintOrNull({
    bool requireConstraint = false,
    bool parseOnlyCheckConstraints = false,
  }) {
    final first = _peek;
    final nameToken = _constraintNameOrNull();
    final name = nameToken?.identifier;

    TableConstraint? result;
    if (_matchOne(TokenType.check)) {
      final expr = _expressionInParentheses();
      result = CheckTable(name, expr);
    } else if (parseOnlyCheckConstraints) {
      return null;
    } else if (_match([TokenType.unique, TokenType.primary])) {
      final isPrimaryKey = _previous.type == TokenType.primary;

      if (isPrimaryKey) {
        _consume(TokenType.key, 'Expected KEY to start PRIMARY KEY clause');
      }

      _consume(
        TokenType.leftParen,
        'Expected a left parenthesis to start key columns',
      );
      final columns = _indexedColumns();
      _consume(
        TokenType.rightParen,
        'Expected a closing parenthesis after columns',
      );
      final conflictClause = _conflictClauseOrNull();

      result = KeyClause(
        name,
        isPrimaryKey: isPrimaryKey,
        columns: columns,
        onConflict: conflictClause,
      );
    } else if (_matchOne(TokenType.foreign)) {
      _consume(TokenType.key, 'Expected KEY to start FOREIGN KEY clause');
      final columns = _listColumnsInParentheses(allowEmpty: false);
      final clause = _foreignKeyClause();

      result = ForeignKeyTableConstraint(
        name,
        columns: columns,
        clause: clause,
      );
    }

    if (result != null) {
      result
        ..setSpan(first, _previous)
        ..nameToken = nameToken;
      return result;
    }

    if (name != null || requireConstraint) {
      // if a constraint was started with CONSTRAINT <name> but then we didn't
      // find a constraint, that's an syntax error
      _error('Expected a table constraint (e.g. a primary key)');
    }
    return null;
  }

  IdentifierToken? _constraintNameOrNull() {
    if (_matchOne(TokenType.constraint)) {
      final name = _consumeIdentifier('Expect a name for the constraint here');
      return name;
    }
    return null;
  }

  Expression _expressionInParentheses() {
    _consume(TokenType.leftParen, 'Expected opening parenthesis');
    final expr = expression();
    _consume(TokenType.rightParen, 'Expected closing parenthesis');
    return expr;
  }

  ConflictClause? _conflictClauseOrNull() {
    _suggestHint(HintDescription.token(TokenType.on));
    if (_matchOne(TokenType.on)) {
      _consume(
        TokenType.conflict,
        'Expected CONFLICT to complete ON CONFLICT clause',
      );

      const modes = {
        TokenType.rollback: ConflictClause.rollback,
        TokenType.abort: ConflictClause.abort,
        TokenType.fail: ConflictClause.fail,
        TokenType.ignore: ConflictClause.ignore,
        TokenType.replace: ConflictClause.replace,
      };
      _suggestHint(HintDescription.tokens(modes.keys.toList()));

      if (_match(modes.keys)) {
        return modes[_previous.type];
      } else {
        _error('Expected a conflict handler (rollback, abort, etc.) here');
      }
    }

    return null;
  }

  TableReference _tableReference({bool allowAlias = true}) {
    _suggestHint(const TableNameDescription());

    var tableName = _consumeIdentifier('Expected table or schema name here');

    IdentifierToken? schemaName;
    AliasClause? as;
    if (_matchOne(TokenType.dot)) {
      schemaName = tableName;
      tableName = _consumeIdentifier('Expected a table name here');
    }

    if (allowAlias) {
      as = _as();
    }

    return TableReference(
        tableName.identifier,
        as: as,
        schemaName: schemaName?.identifier,
      )
      ..setSpan(schemaName ?? tableName, _previous)
      ..schemaNameToken = schemaName
      ..tableNameToken = tableName;
  }

  ForeignKeyClause _foreignKeyClause() {
    // https://www.sqlite.org/syntax/foreign-key-clause.html
    _consume(TokenType.references, 'Expected REFERENCES');
    final firstToken = _previous;

    final foreignTable = _tableReference(allowAlias: false);
    final columnNames = _listColumnsInParentheses(allowEmpty: true);

    ReferenceAction? onDelete, onUpdate;
    IdentifierToken? matchName;

    _suggestHint(HintDescription.token(TokenType.on));
    while (_match(const [TokenType.on, TokenType.match])) {
      if (_previous.type == TokenType.match) {
        matchName = _consumeIdentifier(
          'Expected a name after MATCH',
          // The name can be FULL, which is also a keyword.
          lenient: true,
        );
        continue;
      }

      _suggestHint(
        const HintDescription.tokens([TokenType.delete, TokenType.update]),
      );
      if (_matchOne(TokenType.delete)) {
        onDelete = _referenceAction();
      } else if (_matchOne(TokenType.update)) {
        onUpdate = _referenceAction();
      } else {
        _error('Expected either DELETE or UPDATE');
      }
    }

    DeferrableClause? deferrable;
    if (_checkWithNot(TokenType.deferrable)) {
      final not = _matchOneAndGet(TokenType.not);
      final deferrableToken = _consume(TokenType.deferrable);

      InitialDeferrableMode? mode;
      if (_matchOne(TokenType.initially)) {
        if (_matchOne(TokenType.deferred)) {
          mode = InitialDeferrableMode.deferred;
        } else if (_matchOne(TokenType.immediate)) {
          mode = InitialDeferrableMode.immediate;
        } else {
          _error('Expected DEFERRED or IMMEDIATE here');
        }
      }

      deferrable = DeferrableClause(not != null, mode)
        ..setSpan(not ?? deferrableToken, _previous);
    }

    return ForeignKeyClause(
        foreignTable: foreignTable,
        columnNames: columnNames,
        onUpdate: onUpdate,
        onDelete: onDelete,
        matchName: matchName?.identifier,
        deferrable: deferrable,
      )
      ..matchNameToken = matchName
      ..setSpan(firstToken, _previous);
  }

  ReferenceAction _referenceAction() {
    if (_matchOne(TokenType.cascade)) {
      return ReferenceAction.cascade;
    } else if (_matchOne(TokenType.restrict)) {
      return ReferenceAction.restrict;
    } else if (_matchOne(TokenType.no)) {
      _consume(TokenType.action, 'Expect ACTION to complete NO ACTION clause');
      return ReferenceAction.noAction;
    } else if (_matchOne(TokenType.set)) {
      if (_matchOne(TokenType.$null)) {
        return ReferenceAction.setNull;
      } else if (_matchOne(TokenType.$default)) {
        return ReferenceAction.setDefault;
      } else {
        _error('Expected either NULL or DEFAULT as set action here');
      }
    } else {
      _error('Not a valid action, expected CASCADE, SET NULL, etc..');
    }
  }

  List<Reference> _listColumnsInParentheses({bool allowEmpty = false}) {
    final columnNames = <Reference>[];
    if (_matchOne(TokenType.leftParen)) {
      do {
        final referenceId = _consumeIdentifier('Expected a column name');
        final reference = Reference.fromTokens(columnName: referenceId);
        columnNames.add(reference);
      } while (_matchOne(TokenType.comma));

      _consume(
        TokenType.rightParen,
        'Expected closing paranthesis after column names',
      );
    } else {
      if (!allowEmpty) {
        _error('Expected a list of columns in parantheses');
      }
    }

    return columnNames;
  }
}

final class _ExpressionParser extends ParserState {
  /// Whether this parser should also support parsing result columns.
  ///
  /// Result columns can have the form `foo.*`, while expressions can have the
  /// form `foo.bar = ...`. This means that after consuming `foo.`, we don't
  /// know if we have a star result column or a regular expression.
  ///
  /// To avoid having to backtrace in the parser, we support parsing result
  /// columns in the expression parser by throwing an [_ParsedResultColumn]
  /// instead of returning regularly if this is enabled.
  final bool allowResultColumn;

  /// Whether the expression being parsed is optional, meaning that it's
  /// acceptable for no expression to be parsed too.
  ///
  /// The parser throws a [_NoExpressionFound] exception in this case instead of
  /// emitting a syntax error.
  final bool optional;

  _ExpressionParser(
    super.state, {
    this.allowResultColumn = false,
    this.optional = false,
  }) : super.fromParent();

  Expression _fullExpression() => _expressionWithPrecedence(_Precedence.or);

  /// Parses an expression only containing operators with a precedence of at
  /// least [minPrecedence] at the top level.
  Expression _expressionWithPrecedence(_Precedence minPrecedence) {
    var expression = _prefixOperatorOrOperand();

    for (;;) {
      if (_reportAutoComplete) {
        _suggestHintForTokens(const [
          TokenType.or,
          TokenType.and,
          TokenType.not,
          TokenType.$is,
          TokenType.between,
          TokenType.$in,
          TokenType.match,
          TokenType.like,
          TokenType.regexp,
          TokenType.glob,
          TokenType.isNull,
          TokenType.notNull,
          TokenType.collate,
        ]);
      }

      final precedence = _Precedence.peekBinaryOrPostfixOperator(this);
      if (precedence == null || precedence < minPrecedence) {
        return expression;
      }

      expression = _infixOperator(expression, precedence);
    }
  }

  /// Parses the binary or postfix operator with the given [precedence]
  /// following the [left] expression.
  Expression _infixOperator(Expression left, _Precedence precedence) {
    final first = left.first!;

    if (precedence == _Precedence.postgresqlCast) {
      _advance(); // the :: token
      // Only one word, what follows can be an alias: `a::text name`
      final type =
          _typeName(multipleWords: false) ?? _error('Expected a type here');
      return CastExpression(left, type.lexeme)..setSpan(first, type.last);
    }

    if (precedence == _Precedence.collate) {
      final collateOp = _advance();
      final collateFun =
          _consume(TokenType.identifier, 'Expected a collating sequence')
              as IdentifierToken;
      return CollateExpression(
        inner: left,
        operator: collateOp,
        collateFunction: collateFun,
        collation: collateFun.identifier,
      )..setSpan(first, _previous);
    }

    Expression rightOperand() {
      return _expressionWithPrecedence(precedence.nextHigher);
    }

    if (precedence != _Precedence.equals) {
      // All other operators are simple left-associative binary operators.
      final operator = _advance();
      final right = rightOperand();
      return BinaryExpression(left, operator, right)..setSpan(first, _previous);
    }

    final not = _matchOne(TokenType.not);
    final operator = _advance();

    switch (operator.type) {
      case TokenType.$in:
        InExpressionTarget inside;
        if (_variableOrNull() case var variable?) {
          inside = variable;
        } else if (_check(TokenType.leftParen)) {
          inside = _consumeTuple(orSubQuery: true) as InExpressionTarget;
        } else {
          final target = _tableOrSubquery(allowAlias: false);
          // TableOrSubquery is either a table reference, a table-valued
          // function, or a Subquery. We don't support subqueries, but they
          // can't be parsed here because we would have entered the tuple case
          // above.
          assert(target is! SubQuery);
          inside = target as InExpressionTarget;
        }

        return InExpression(left: left, inside: inside, not: not)
          ..setSpan(first, _previous);
      case TokenType.between:
        final lower = _expressionWithPrecedence(_Precedence.not);
        _consume(TokenType.and, 'expected AND');
        final upper = rightOperand();

        return BetweenExpression(
          not: not,
          check: left,
          lower: lower,
          upper: upper,
        )..setSpan(first, _previous);
      case TokenType.$is:
        final not = _matchOne(TokenType.not);
        // Ansi sql `DISTINCT FROM` syntax introduced by sqlite 3.39
        var distinctFrom = false;
        Token? distinct, from;

        if (_matchOne(TokenType.distinct)) {
          distinct = _previous;
          from = _consume(TokenType.from, 'Expected DISTINCT FROM');
          distinctFrom = true;
        }

        return IsExpression(
            not,
            left,
            rightOperand(),
            distinctFromSyntax: distinctFrom,
          )
          ..setSpan(first, _previous)
          ..$is = operator
          ..distinct = distinct
          ..from = from;
      case TokenType.isNull:
        return IsNullExpression(left)..setSpan(first, _previous);
      case TokenType.notNull:
      // `x NOT NULL`, the two-token form of NOTNULL
      case TokenType.$null:
        return IsNullExpression(left, true)..setSpan(first, _previous);
      case TokenType.like ||
          TokenType.glob ||
          TokenType.match ||
          TokenType.regexp:
        final right = rightOperand();
        Expression? escape;
        if (_matchOne(TokenType.escape)) {
          escape = rightOperand();
        }

        return StringComparisonExpression(
          not: not,
          left: left,
          operator: operator,
          right: right,
          escape: escape,
        )..setSpan(first, _previous);
      default:
        // Remaining operators (`=`, `==`, `!=`, `<>`) are binary operators.
        assert(!not);
        return BinaryExpression(left, operator, rightOperand())
          ..setSpan(first, _previous);
    }
  }

  Expression _prefixOperatorOrOperand() {
    if (_match(const [
      TokenType.not,
      TokenType.minus,
      TokenType.plus,
      TokenType.tilde,
    ])) {
      final operator = _previous;
      final expression = _expressionWithPrecedence(
        operator.type == TokenType.not ? _Precedence.not : _Precedence.unary,
      );
      return UnaryExpression(operator, expression)
        ..setSpan(operator, expression.last!);
    } else if (_matchOne(TokenType.exists)) {
      final existsToken = _previous;
      _consume(
        TokenType.leftParen,
        'Expected opening parenthesis after EXISTS',
      );
      final selectStmt = _fullSelect() ?? _error('Expected a select statement');
      _consume(
        TokenType.rightParen,
        'Expected closing paranthesis to finish EXISTS expression',
      );
      return ExistsExpression(select: selectStmt)
        ..setSpan(existsToken, _previous);
    }

    return _prefix();
  }

  Expression _prefix() {
    if (_matchOne(TokenType.$case)) {
      final caseToken = _previous;

      final base = _check(TokenType.when) ? null : _fullExpression();
      final whens = <WhenComponent>[];
      Expression? $else;

      while (_matchOne(TokenType.when)) {
        final whenToken = _previous;

        final whenExpr = _fullExpression();
        _consume(TokenType.then, 'Expected THEN');
        final then = expression();
        whens.add(
          WhenComponent(when: whenExpr, then: then)
            ..setSpan(whenToken, _previous),
        );
      }

      if (_matchOne(TokenType.$else)) {
        $else = expression();
      }

      _consume(TokenType.end, 'Expected END to finish the case operator');
      return CaseExpression(whens: whens, base: base, elseExpr: $else)
        ..setSpan(caseToken, _previous);
    } else if (_matchOne(TokenType.raise)) {
      final raiseToken = _previous;
      _consume(TokenType.leftParen, 'Expected a left parenthesis after RAISE');

      RaiseKind kind;
      const tokenToRaiseKind = {
        TokenType.ignore: RaiseKind.ignore,
        TokenType.rollback: RaiseKind.rollback,
        TokenType.abort: RaiseKind.abort,
        TokenType.fail: RaiseKind.fail,
      };
      if (_match(tokenToRaiseKind.keys)) {
        kind = tokenToRaiseKind[_previous.type]!;
      } else {
        _error('Expected IGNORE, ROLLBACK, ABORT or FAIL here');
      }

      String? message;
      if (kind != RaiseKind.ignore) {
        _consume(TokenType.comma, 'Expected a comma here');

        final messageToken =
            _consume(TokenType.stringLiteral, 'Expected an error message here')
                as StringLiteralToken;
        message = messageToken.value;
      }

      final end = _consume(
        TokenType.rightParen,
        'Expected a right parenthesis to finish RAISE',
      );
      return RaiseExpression(kind, message)..setSpan(raiseToken, end);
    }

    return _primary();
  }

  Expression _primary() {
    final literal = _literalOrNull();
    if (literal != null) return literal;

    final variable = _variableOrNull();
    if (variable != null) return variable;

    if (_matchOne(TokenType.leftParen)) {
      final left = _previous;

      final selectStmt = _fullSelect(); // returns null if there's no select
      if (selectStmt != null) {
        _consume(TokenType.rightParen, 'Expected a closing bracket');
        return SubQuery(select: selectStmt)..setSpan(left, _previous);
      } else {
        final expr = expression();

        if (_matchOne(TokenType.comma)) {
          // It's a row value!
          final expressions = [expr];

          do {
            expressions.add(expression());
          } while (_matchOne(TokenType.comma));

          _consume(TokenType.rightParen, 'Expected a closing bracket');
          return Tuple(expressions: expressions, usedAsRowValue: true)
            ..setSpan(left, _previous);
        }

        _consume(TokenType.rightParen, 'Expected a closing bracket');
        return Parentheses(expr)
          ..openingLeft = left
          ..closingRight = _previous
          ..setSpan(left, _previous);
      }
    } else if (_matchOne(TokenType.dollarSignVariable)) {
      if (enableDriftExtensions) {
        final typedToken = _previous as DollarSignVariableToken;
        return DartExpressionPlaceholder(name: typedToken.name)
          ..token = typedToken
          ..setSpan(_previous, _previous);
      }
    } else if (_matchOne(TokenType.cast)) {
      final first = _previous;

      _consume(TokenType.leftParen, 'Expected opening parenthesis after CAST');
      final operand = expression();
      _consume(TokenType.as, 'Expected AS operator here');
      final type = _typeName();
      final typeName = type?.lexeme ?? '';
      _consume(TokenType.rightParen, 'Expected closing parenthesis here');

      return CastExpression(operand, typeName)..setSpan(first, _previous);
    } else if (_checkIdentifier() ||
        (_peek.type == TokenType.$if &&
            tokens.keywordLookahead2().$2?.type == TokenType.leftParen)) {
      return _referenceOrFunctionCall();
    }

    if (optional) {
      throw const _NoExpressionFound();
    }

    if (_peek is KeywordToken) {
      // Improve error messages for possible function calls, https://github.com/simolus3/drift/discussions/2277
      final (_, next) = tokens.keywordLookahead2();
      if (next?.type == TokenType.leftParen) {
        _error(
          'Expected an expression here, but got a reserved keyword. Did you '
          'mean to call a function? Try wrapping the keyword in double quotes.',
        );
      } else {
        _error(
          'Expected an expression here, but got a reserved keyword. Did you '
          'mean to use it as a column? Try wrapping it in double quotes '
          '("${_peek.lexeme}").',
        );
      }
    } else {
      _error('Could not parse this expression');
    }
  }

  Expression _referenceOrFunctionCall() {
    final first = _consumeIdentifier(
      'This error message should never be displayed. Please report.',
      // IF is a keyword, but also a function name since SQLite 3.48.
      lenient: _peek.type == TokenType.$if,
    );

    // An expression starting with an identifier could be three things:
    //  - a simple reference: "foo"
    //  - a reference with a table: "foo.bar"
    //  - a reference with a table and a schema: "foo.bar.baz"
    //  - a function call: "foo()" or "bar.foo()"

    // If allowResultColumn is set, this also parses:
    // - foo.*

    Expression functionIfParens(IdentifierToken? second) {
      if (_matchOne(TokenType.leftParen)) {
        // We have something like "foo(" -> that's a function!
        final parameters = _functionParameters();

        // Aggregate functions can use `ORDER BY` in their argument list.
        final orderBy = _orderBy();

        final rightParen = _consume(
          TokenType.rightParen,
          'Expected closing bracket after argument list',
        );

        final nameToken = second ?? first;
        final schemaNameToken = second != null ? first : null;

        if (schemaNameToken != null && !options.supportSchemaInFunctionNames) {
          final error = ParsingError(
            schemaNameToken,
            'Invalid schema name for function call',
          );
          errors.add(error);
        }

        if (orderBy != null ||
            _peek.type == TokenType.filter ||
            _peek.type == TokenType.over) {
          return _aggregate(schemaNameToken, first, parameters, orderBy);
        }

        return FunctionExpression(
            schemaName: schemaNameToken?.identifier,
            name: nameToken.identifier,
            parameters: parameters,
          )
          ..nameToken = nameToken
          ..schemaNameToken = schemaNameToken
          ..setSpan(first, rightParen);
      } else {
        // Ok, so it's a reference.
        return second == null
            ? (Reference.fromTokens(columnName: first))
            : (Reference.fromTokens(entityName: first, columnName: second));
      }
    }

    if (_matchOne(TokenType.dot)) {
      if (allowResultColumn) {
        if (_matchOne(TokenType.star)) {
          final column = StarResultColumn(first.identifier)
            ..setSpan(first, _previous)
            ..tableNameToken = first;
          throw _ParsedResultColumn(column);
        } else if (enableDriftExtensions && _matchOne(TokenType.doubleStar)) {
          final as = _as();

          final column = NestedStarResultColumn(
            tableName: first.identifier,
            as: as,
          )..setSpan(first, _previous);
          throw _ParsedResultColumn(column);
        }
      }

      // Ok, we're down to two here. it's either a table or a schema ref
      final second = _consumeIdentifier(
        'Expected a column or table name here',
        lenient: true,
      );

      if (_matchOne(TokenType.dot)) {
        // Three identifiers, that's a schema reference
        final third = _consumeIdentifier(
          'Expected a column name here',
          lenient: true,
        );
        return Reference.fromTokens(
          schemaName: first,
          entityName: second,
          columnName: third,
        );
      } else {
        return functionIfParens(second);
      }
    } else {
      return functionIfParens(null);
    }
  }

  AggregateFunctionInvocation _aggregate(
    IdentifierToken? schemaName,
    IdentifierToken name,
    FunctionParameters params,
    OrderByBase? orderBy,
  ) {
    Expression? filter;

    // https://www.sqlite.org/syntax/filter.html (it's optional)
    if (_matchOne(TokenType.filter)) {
      _consume(
        TokenType.leftParen,
        'Expected opening parenthesis after filter statement',
      );
      _consume(TokenType.where, 'Expected WHERE clause');
      filter = expression();
      _consume(TokenType.rightParen, 'Expecteded closing parenthes');
    }

    if (_matchOne(TokenType.over)) {
      String? windowName;
      WindowDefinition? window;

      if (_matchOne(TokenType.identifier)) {
        windowName = (_previous as IdentifierToken).identifier;
      } else {
        window = _windowDefinition();
      }

      return WindowFunctionInvocation(
          function: name,
          parameters: params,
          orderBy: orderBy,
          filter: filter,
          windowDefinition: window,
          windowName: windowName,
          schemaName: schemaName?.lexeme,
        )
        ..setSpan(name, _previous)
        ..schemaNameToken = schemaName;
    } else {
      return AggregateFunctionInvocation(
          schemaName: schemaName?.lexeme,
          function: name,
          parameters: params,
          orderBy: orderBy,
          filter: filter,
        )
        ..setSpan(name, _previous)
        ..schemaNameToken = schemaName;
    }
  }
}

/// Operator precedence, as defined in https://sqlite.org/lang_expr.html#operators_and_parse_affecting_attributes.
enum _Precedence implements Comparable<_Precedence> {
  or,
  and,
  not,
  equals,
  comparison,
  bitwise,
  addition,
  multiplication,
  concatenation,
  collate,
  unary,
  postgresqlCast;

  @override
  int compareTo(_Precedence other) {
    return index.compareTo(other.index);
  }

  bool operator <(_Precedence other) {
    return index < other.index;
  }

  _Precedence get nextHigher =>
      this == postgresqlCast ? this : values[index + 1];

  /// If the parser is at a token defining a binary or postfix operator, returns
  /// its precedence.
  static _Precedence? peekBinaryOrPostfixOperator(ParserState state) {
    return switch (state._peek.type) {
      TokenType.or => _Precedence.or,
      TokenType.and => _Precedence.and,
      TokenType.equal ||
      TokenType.doubleEqual ||
      TokenType.lessMore ||
      TokenType.exclamationEqual ||
      TokenType.$is ||
      TokenType.between ||
      TokenType.$in ||
      TokenType.match ||
      TokenType.like ||
      TokenType.regexp ||
      TokenType.glob ||
      TokenType.isNull ||
      TokenType.notNull => _Precedence.equals,
      TokenType.not => switch (state.tokens.keywordLookahead2().$2?.type) {
        TokenType.$in ||
        TokenType.$null ||
        TokenType.between ||
        TokenType.match ||
        TokenType.like ||
        TokenType.regexp ||
        TokenType.glob => _Precedence.equals,
        _ => null,
      },
      TokenType.less ||
      TokenType.more ||
      TokenType.lessEqual ||
      TokenType.moreEqual => _Precedence.comparison,
      TokenType.ampersand ||
      TokenType.pipe ||
      TokenType.shiftLeft ||
      TokenType.shiftRight => _Precedence.bitwise,
      TokenType.plus || TokenType.minus => _Precedence.addition,
      TokenType.star ||
      TokenType.slash ||
      TokenType.percent => _Precedence.multiplication,
      TokenType.doublePipe ||
      TokenType.dashRangle ||
      TokenType.dashRangleRangle => _Precedence.concatenation,
      TokenType.collate => _Precedence.collate,
      // Only scanned with compatibility options PostgreSQL support enabled.
      TokenType.colonColon => _Precedence.postgresqlCast,
      _ => null,
    };
  }
}

final class _ParsedResultColumn implements Exception {
  final ResultColumn _resultColumn;

  _ParsedResultColumn(this._resultColumn);
}

final class _NoExpressionFound implements Exception {
  const _NoExpressionFound();
}

extension on List<Token> {
  String get lexeme => first.span.expand(last.span).text;
}
