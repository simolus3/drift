/// Library to convert AST nodes back to text.
///
/// See the [NodeToText] extension for details.
library;

import 'package:charcode/charcode.dart';
import 'package:meta/meta.dart';
import 'package:sqlparser/sqlparser.dart';

base class NodeSqlBuilder extends AstVisitor<void, void> {
  final StringSink buffer;

  /// The kind of the formatting token written last.
  ///
  /// This is used to decide whether a space is needed before the next token,
  /// see [FormattingToken.needsSpaceBetween].
  FormattingToken lastToken = .none;

  NodeSqlBuilder([StringSink? buffer]) : buffer = buffer ?? StringBuffer();

  bool isKeyword(String lexeme) {
    return isKeywordLexeme(lexeme);
  }

  String escapeIdentifier(String identifier) {
    const escapeChar = '"';
    final source = identifier.replaceAll(escapeChar, escapeChar * 2);

    return '"$source"';
  }

  @override
  void visitAggregateFunctionInvocation(
    AggregateFunctionInvocation e,
    void arg,
  ) {
    identifier(e.name);

    openParen(attached: true);
    visit(e.parameters, arg);
    visitNullable(e.orderBy, arg);
    closeParen();

    if (e.filter != null) {
      keyword(TokenType.filter);
      openParen(attached: false);
      keyword(TokenType.where);
      visit(e.filter!, arg);
      closeParen();
    }
  }

  @override
  void visitWindowFunctionInvocation(WindowFunctionInvocation e, void arg) {
    visitAggregateFunctionInvocation(e, arg);

    if (e.windowDefinition != null) {
      keyword(TokenType.over);
      visit(e.windowDefinition!, arg);
    } else if (e.windowName != null) {
      keyword(TokenType.over);
      identifier(e.windowName!);
    }
  }

  @override
  void visitBeginTransaction(BeginTransactionStatement e, void arg) {
    keyword(TokenType.begin);

    switch (e.mode) {
      case TransactionMode.none:
        break;
      case TransactionMode.deferred:
        keyword(TokenType.deferred);
        break;
      case TransactionMode.immediate:
        keyword(TokenType.immediate);
        break;
      case TransactionMode.exclusive:
        keyword(TokenType.exclusive);
        break;
    }
  }

  @override
  void visitBetweenExpression(BetweenExpression e, void arg) {
    visit(e.check, arg);

    if (e.not) {
      keyword(TokenType.not);
    }

    keyword(TokenType.between);
    visit(e.lower, arg);
    keyword(TokenType.and);
    visit(e.upper, arg);
  }

  @override
  void visitBinaryExpression(BinaryExpression e, void arg) {
    visit(e.left, arg);

    final operatorSymbol = const {
      TokenType.doublePipe: '||',
      TokenType.star: '*',
      TokenType.slash: '/',
      TokenType.percent: '%',
      TokenType.plus: '+',
      TokenType.minus: '-',
      TokenType.shiftLeft: '<<',
      TokenType.shiftRight: '>>',
      TokenType.ampersand: '&',
      TokenType.pipe: '|',
      TokenType.less: '<',
      TokenType.lessEqual: '<=',
      TokenType.more: '>',
      TokenType.moreEqual: '>=',
      TokenType.equal: '=',
      TokenType.doubleEqual: '==',
      TokenType.exclamationEqual: '!=',
      TokenType.lessMore: '<>',
      TokenType.dashRangle: '->',
      TokenType.dashRangleRangle: '->>',
    }[e.operator.type];

    if (operatorSymbol != null) {
      symbol(operatorSymbol, .binaryOperator);
    } else {
      keyword(e.operator.type);
    }

    visit(e.right, arg);
  }

  void _writeStatements(Iterable<Statement> statements) {
    for (final stmt in statements) {
      visit(stmt, null);
      symbol(';', .semicolon);
    }
  }

  @override
  void visitBlock(Block block, void arg) {
    keyword(TokenType.begin);
    _writeStatements(block.statements);
    keyword(TokenType.end);
  }

  @override
  void visitBooleanLiteral(BooleanLiteral e, void arg) {
    keyword(e.value ? TokenType.$true : TokenType.$false);
  }

  @override
  void visitCaseExpression(CaseExpression e, void arg) {
    keyword(TokenType.$case);
    visitNullable(e.base, arg);
    visitList(e.whens, arg);

    final elseExpr = e.elseExpr;
    if (elseExpr != null) {
      keyword(TokenType.$else);
      visit(elseExpr, arg);
    }

    keyword(TokenType.end);
  }

  @override
  void visitCastExpression(CastExpression e, void arg) {
    keyword(TokenType.cast);
    openParen(attached: true);
    visit(e.operand, arg);
    keyword(TokenType.as);
    symbol(e.typeName, .word);
    closeParen();
  }

  @override
  void visitCollateExpression(CollateExpression e, void arg) {
    visit(e.inner, arg);
    keyword(TokenType.collate);
    identifier(e.collation);
  }

  @override
  void visitColumnConstraint(ColumnConstraint e, void arg) {
    if (e.name != null) {
      keyword(TokenType.constraint);
      identifier(e.name!);
    }

    e.when(
      primaryKey: (primaryKey) {
        keyword(TokenType.primary);
        keyword(TokenType.key);
        _orderingMode(primaryKey.mode);
        _conflictClause(primaryKey.onConflict);
        if (primaryKey.autoIncrement) keyword(TokenType.autoincrement);
      },
      notNull: (notNull) {
        keyword(TokenType.not);
        keyword(TokenType.$null);
        _conflictClause(notNull.onConflict);
      },
      nullable: (nullable) {
        keyword(TokenType.$null);
      },
      unique: (unique) {
        keyword(TokenType.unique);
        _conflictClause(unique.onConflict);
      },
      check: (check) {
        keyword(TokenType.check);
        openParen(attached: false);
        visit(check.expression, arg);
        closeParen();
      },
      isDefault: (def) {
        keyword(TokenType.$default);
        final expr = def.expression;
        if (expr is Literal) {
          visit(expr, arg);
        } else {
          openParen(attached: false);
          visit(expr, arg);
          closeParen();
        }
      },
      collate: (collate) {
        keyword(TokenType.collate);
        identifier(collate.collation);
      },
      foreignKey: (foreignKey) {
        visit(foreignKey.clause, arg);
      },
      generatedAs: (generatedAs) {
        keyword(TokenType.generated);
        keyword(TokenType.always);
        keyword(TokenType.as);

        openParen(attached: false);
        visit(generatedAs.expression, arg);
        closeParen();

        if (generatedAs.stored) {
          keyword(TokenType.stored);
        } else {
          keyword(TokenType.virtual);
        }
      },
      mappedBy: (mappedBy) {
        keyword(TokenType.mapped);
        keyword(TokenType.by);
        dartCode(mappedBy.mapper.dartCode);
      },
    );
  }

  @override
  void visitColumnDefinition(ColumnDefinition e, void arg) {
    identifier(e.columnName);
    if (e.typeName != null) {
      symbol(e.typeName!, .word);
    }

    visitList(e.constraints, arg);
  }

  @override
  void visitCommitStatement(CommitStatement e, void arg) {
    keyword(TokenType.commit);
  }

  @override
  void visitCommonTableExpression(CommonTableExpression e, void arg) {
    identifier(e.cteTableName);
    if (e.columnNames != null) {
      openParen(attached: false);

      var first = true;
      for (final columnName in e.columnNames!) {
        if (!first) {
          comma();
        }

        identifier(columnName);

        first = false;
      }

      closeParen();
    }

    keyword(TokenType.as);
    switch (e.materializationHint) {
      case MaterializationHint.notMaterialized:
        keyword(TokenType.not);
        keyword(TokenType.materialized);
        break;
      case MaterializationHint.materialized:
        keyword(TokenType.materialized);
        break;
      case null:
        break;
    }

    openParen(attached: false);
    visit(e.as, arg);
    closeParen();
  }

  @override
  void visitCompoundSelectPart(CompoundSelectPart e, void arg) {
    switch (e.mode) {
      case CompoundSelectMode.union:
        keyword(TokenType.union);
        break;
      case CompoundSelectMode.unionAll:
        keyword(TokenType.union);
        keyword(TokenType.all);
        break;
      case CompoundSelectMode.intersect:
        keyword(TokenType.intersect);
        break;
      case CompoundSelectMode.except:
        keyword(TokenType.except);
        break;
    }

    visit(e.select, arg);
  }

  @override
  void visitCompoundSelectStatement(CompoundSelectStatement e, void arg) {
    visitNullable(e.withClause, arg);
    visit(e.base, arg);
    visitList(e.additional, arg);
  }

  @override
  void visitCreateIndexStatement(CreateIndexStatement e, void arg) {
    keyword(TokenType.create);
    if (e.unique) {
      keyword(TokenType.unique);
    }
    keyword(TokenType.$index);
    _ifNotExists(e.ifNotExists);

    identifier(e.indexName);
    keyword(TokenType.on);
    visit(e.on, arg);

    openParen(attached: false);
    _join(e.columns);
    closeParen();

    _where(e.where);
  }

  @override
  void visitCreateTableStatement(CreateTableStatement e, void arg) {
    keyword(TokenType.create);
    keyword(TokenType.table);
    _ifNotExists(e.ifNotExists);

    identifier(e.tableName);
    openParen(attached: true);
    _join([...e.columns, ...e.tableConstraints]);
    closeParen();

    if (e.withoutRowId) {
      keyword(TokenType.without);
      keyword(TokenType.rowid);
    }

    if (e.isStrict) {
      if (e.withoutRowId) comma();

      keyword(TokenType.strict);
    }

    e.driftTableName?.accept(this, arg);
  }

  @override
  void visitCreateTriggerStatement(CreateTriggerStatement e, void arg) {
    keyword(TokenType.create);
    keyword(TokenType.trigger);
    _ifNotExists(e.ifNotExists);

    identifier(e.triggerName);

    switch (e.mode) {
      case TriggerMode.before:
        keyword(TokenType.before);
        break;
      case TriggerMode.after:
        keyword(TokenType.after);
        break;
      case TriggerMode.insteadOf:
        keyword(TokenType.instead);
        keyword(TokenType.of);
        break;
    }

    visit(e.target, arg);

    keyword(TokenType.on);
    visit(e.onTable, arg);

    if (e.when != null) {
      keyword(TokenType.when);
      visit(e.when!, arg);
    }

    visit(e.action, arg);
  }

  @override
  void visitCreateViewStatement(CreateViewStatement e, void arg) {
    keyword(TokenType.create);
    keyword(TokenType.view);
    _ifNotExists(e.ifNotExists);

    identifier(e.viewName);
    e.driftTableName?.accept(this, arg);

    if (e.columns != null) {
      openParen(attached: false);
      _joinSymbols(e.columns!);
      closeParen();
    }

    keyword(TokenType.as);
    visit(e.query, arg);
  }

  @override
  void visitCreateVirtualTableStatement(
    CreateVirtualTableStatement e,
    void arg,
  ) {
    keyword(TokenType.create);
    keyword(TokenType.virtual);
    keyword(TokenType.table);
    _ifNotExists(e.ifNotExists);

    identifier(e.tableName);
    keyword(TokenType.using);
    identifier(e.moduleName);

    openParen(attached: true);
    symbol(e.argumentContent.join(', '), .word);
    closeParen();
  }

  @override
  void visitDriftSpecificNode(DriftSpecificNode e, void arg) {
    if (e is DartPlaceholder) {
      switch (e) {
        case DartLimitPlaceholder():
          keyword(TokenType.limit);
        case DartOrderByPlaceholder():
          keyword(TokenType.order);
          keyword(TokenType.by);
        case DartExpressionPlaceholder():
        case DartOrderingTermPlaceholder():
        case DartInsertablePlaceholder():
          break;
      }

      symbol('\$${e.name}', .word);
    } else if (e is DeclaredStatement) {
      identifier(e.identifier.name);

      if (e.parameters.isNotEmpty) {
        openParen(attached: true);
        _join(e.parameters);
        closeParen();
      }

      visitNullable(e.as, arg);
      symbol(':', .colon);
      visit(e.statement, arg);
      symbol(';', .semicolon);
    } else if (e is DriftFile) {
      for (final stmt in e.statements) {
        visit(stmt, arg);
        lineBreak();
      }
    } else if (e is ImportStatement) {
      keyword(TokenType.import);
      stringLiteral(e.importedFile);
      symbol(';', .semicolon);
    } else if (e is StatementParameter) {
      if (e is VariableTypeHint) {
        if (e.isRequired) keyword(TokenType.required);

        visit(e.variable, arg);
        final typeName = e.typeName;
        if (typeName != null) {
          keyword(TokenType.as);
          symbol(typeName, .word);
        }

        if (e.orNull) {
          keyword(TokenType.or);
          keyword(TokenType.$null);
        }
      } else if (e is DartPlaceholderDefaultValue) {
        symbol('\$${e.variableName}', .word);
        symbol('=', .binaryOperator);
        visit(e.defaultValue, arg);
      } else {
        throw AssertionError('Unknown StatementParameter: $e');
      }
    } else if (e is DriftTableName) {
      keyword(e.useExistingDartClass ? TokenType.$with : TokenType.as);
      identifier(e.overriddenDataClassName);
      final constructor = e.constructorName;
      if (constructor != null) {
        dot();
        identifier(constructor);
      }
    } else if (e is NestedStarResultColumn) {
      identifier(e.tableName);
      dot();
      symbol('**', .word);
    } else if (e is NestedQueryColumn) {
      symbol('LIST', .word);
      openParen(attached: true);
      visit(e.select, arg);
      closeParen();
      visitNullable(e.as, arg);
    } else if (e is TransactionBlock) {
      visit(e.begin, arg);
      _writeStatements(e.innerStatements);
      visit(e.commit, arg);
    }
  }

  @override
  void visitDropStatement(DropStatement e, void arg) {
    keyword(TokenType.drop);
    keyword(switch (e.type) {
      DropType.$index => TokenType.$index,
      DropType.table => TokenType.table,
      DropType.trigger => TokenType.trigger,
      DropType.view => TokenType.view,
    });
    if (e.ifExists) {
      keyword(TokenType.$if);
      keyword(TokenType.exists);
    }

    if (e.schemaName != null) {
      identifier(e.schemaName!);
      dot();
    }
    identifier(e.elementName);
  }

  @override
  void visitReindexStatement(ReindexStatement e, void arg) {
    keyword(TokenType.reindex);
    if (e.schemaName != null) {
      identifier(e.schemaName!);
      dot();
    }
    identifier(e.elementName);
  }

  @override
  void visitVacuumStatement(VacuumStatement e, void arg) {
    keyword(TokenType.vacuum);
    if (e.schemaName case final schemaName?) {
      identifier(schemaName);
    }

    if (e.into case final into?) {
      keyword(TokenType.into);
      into.accept(this, arg);
    }
  }

  @override
  void visitAttachStatement(AttachStatement e, void arg) {
    keyword(TokenType.attach);
    e.path.accept(this, arg);
    visit(e.as, arg);
  }

  @override
  void visitDetachStatement(DetachStatement e, void arg) {
    keyword(TokenType.detach);
    identifier(e.schemaName);
  }

  @override
  void visitAnalyzeStatement(AnalyzeStatement e, void arg) {
    keyword(TokenType.analyze);
    if (e.schemaName case final schema?) {
      identifier(schema);
      dot();
    }
    if (e.elementName case final element?) {
      identifier(element);
    }
  }

  @override
  void visitPragmaCommand(PragmaCommand e, void arg) {
    keyword(TokenType.pragma);
    if (e.schemaName case final schema?) {
      identifier(schema);
      dot();
    }
    identifier(e.pragmaName);
    if (e.value case final value?) {
      symbol('=', .binaryOperator);
      value.accept(this, arg);
    }
  }

  @override
  void visitSavepointStatement(SavepointStatement e, void arg) {
    keyword(TokenType.savepoint);
    identifier(e.savepointName);
  }

  @override
  void visitReleaseStatement(ReleaseStatement e, void arg) {
    keyword(TokenType.release);
    identifier(e.savepointName);
  }

  @override
  void visitRollbackStatement(RollbackStatement e, void arg) {
    keyword(TokenType.rollback);
    if (e.toSavepoint case final savepoint?) {
      keyword(TokenType.to);
      identifier(savepoint);
    }
  }

  @override
  void visitDefaultValues(DefaultValues e, void arg) {
    keyword(TokenType.$default);
    keyword(TokenType.$values);
  }

  @override
  void visitDeferrableClause(DeferrableClause e, void arg) {
    if (e.not) {
      keyword(TokenType.not);
    }
    keyword(TokenType.deferrable);

    switch (e.declaredInitially) {
      case InitialDeferrableMode.deferred:
        keyword(TokenType.initially);
        keyword(TokenType.deferred);
        break;
      case InitialDeferrableMode.immediate:
        keyword(TokenType.initially);
        keyword(TokenType.immediate);
        break;
      default:
        // declaredInitially == null, don't do anything
        break;
    }
  }

  @override
  void visitDeleteStatement(DeleteStatement e, void arg) {
    visitNullable(e.withClause, arg);

    keyword(TokenType.delete);
    _from(e.from);
    _where(e.where);
    visitNullable(e.returning, arg);
  }

  @override
  void visitDeleteTriggerTarget(DeleteTarget e, void arg) {
    keyword(TokenType.delete);
  }

  @override
  void visitDoNothing(DoNothing e, void arg) {
    keyword(TokenType.nothing);
  }

  @override
  void visitDoUpdate(DoUpdate e, void arg) {
    keyword(TokenType.update);
    keyword(TokenType.set);
    _join(e.set);
    _where(e.where);
  }

  @override
  void visitExists(ExistsExpression e, void arg) {
    keyword(TokenType.exists);
    openParen(attached: false);
    visit(e.select, null);
    closeParen();
  }

  @override
  void visitExpressionFunctionParameters(ExprFunctionParameters e, void arg) {
    if (e.distinct) {
      keyword(TokenType.distinct);
    }
    _join(e.parameters);
  }

  @override
  void visitExpressionResultColumn(ExpressionResultColumn e, void arg) {
    visit(e.expression, arg);
    visitNullable(e.mappedBy, arg);
    visitNullable(e.as, arg);
  }

  @override
  void visitForeignKeyClause(ForeignKeyClause e, void arg) {
    keyword(TokenType.references);
    visit(e.foreignTable, arg);

    if (e.columnNames.isNotEmpty) {
      openParen(attached: true);
      _join(e.columnNames);
      closeParen();
    }

    void referenceAction(ReferenceAction action) {
      switch (action) {
        case ReferenceAction.setNull:
          keyword(TokenType.set);
          keyword(TokenType.$null);
          break;
        case ReferenceAction.setDefault:
          keyword(TokenType.set);
          keyword(TokenType.$default);
          break;
        case ReferenceAction.cascade:
          keyword(TokenType.cascade);
          break;
        case ReferenceAction.restrict:
          keyword(TokenType.restrict);
          break;
        case ReferenceAction.noAction:
          keyword(TokenType.no);
          keyword(TokenType.action);
          break;
      }
    }

    if (e.onUpdate != null) {
      keyword(TokenType.on);
      keyword(TokenType.update);
      referenceAction(e.onUpdate!);
    }
    if (e.onDelete != null) {
      keyword(TokenType.on);
      keyword(TokenType.delete);
      referenceAction(e.onDelete!);
    }
    if (e.matchName case final name?) {
      keyword(TokenType.match);
      identifier(name);
    }

    visitNullable(e.deferrable, arg);
  }

  @override
  void visitFrameSpec(FrameSpec e, void arg) {
    void frameBoundary(FrameBoundary boundary) {
      void precedingOrFollowing(bool preceding) {
        if (boundary.isUnbounded) {
          keyword(TokenType.unbounded);
        } else {
          visit(boundary.offset!, arg);
        }

        keyword(preceding ? TokenType.preceding : TokenType.following);
      }

      if (boundary.isCurrentRow) {
        keyword(TokenType.current);
        keyword(TokenType.row);
      } else if (boundary.preceding) {
        precedingOrFollowing(true);
      } else {
        precedingOrFollowing(false);
      }
    }

    keyword(
      const {
        FrameType.range: TokenType.range,
        FrameType.rows: TokenType.rows,
        FrameType.groups: TokenType.groups,
      }[e.type!]!,
    );

    keyword(TokenType.between);
    frameBoundary(e.start);
    keyword(TokenType.and);
    frameBoundary(e.end);

    if (e.excludeMode != null) {
      keyword(TokenType.exclude);
      switch (e.excludeMode!) {
        case ExcludeMode.noOthers:
          keyword(TokenType.no);
          keyword(TokenType.others);
          break;
        case ExcludeMode.currentRow:
          keyword(TokenType.current);
          keyword(TokenType.row);
          break;
        case ExcludeMode.group:
          keyword(TokenType.group);
          break;
        case ExcludeMode.ties:
          keyword(TokenType.ties);
          break;
      }
    }
  }

  @override
  void visitFunction(FunctionExpression e, void arg) {
    if (e.schemaName != null) {
      identifier(e.schemaName!, fromToken: e.schemaNameToken);
      dot();
    }
    identifier(e.name);
    openParen(attached: true);
    visit(e.parameters, arg);
    closeParen();
  }

  @override
  void visitGroupBy(GroupBy e, void arg) {
    if (e.by.isNotEmpty) {
      keyword(TokenType.group);
      keyword(TokenType.by);

      _join(e.by);
    }

    if (e.having != null) {
      keyword(TokenType.having);
      visit(e.having!, arg);
    }
  }

  @override
  void visitIndexedColumn(IndexedColumn e, void arg) {
    visit(e.expression, arg);
    _orderingMode(e.ordering);
  }

  @override
  void visitInExpression(InExpression e, void arg) {
    visit(e.left, arg);

    if (e.not) {
      keyword(TokenType.not);
    }
    keyword(TokenType.$in);

    visit(e.inside, arg);
  }

  @override
  void visitInsertStatement(InsertStatement e, void arg) {
    visitNullable(e.withClause, arg);

    final mode = e.mode;
    if (mode == InsertMode.insert) {
      keyword(TokenType.insert);
    } else if (mode == InsertMode.replace) {
      keyword(TokenType.replace);
    } else {
      keyword(TokenType.insert);
      keyword(TokenType.or);

      keyword(
        const {
          InsertMode.insertOrReplace: TokenType.replace,
          InsertMode.insertOrRollback: TokenType.rollback,
          InsertMode.insertOrAbort: TokenType.abort,
          InsertMode.insertOrFail: TokenType.fail,
          InsertMode.insertOrIgnore: TokenType.ignore,
        }[mode]!,
      );
    }

    keyword(TokenType.into);
    visit(e.table, arg);

    if (e.targetColumns.isNotEmpty) {
      openParen(attached: false);
      _join(e.targetColumns);
      closeParen();
    }

    visit(e.source, arg);
    visitNullable(e.upsert, arg);
    visitNullable(e.returning, arg);
  }

  @override
  void visitInsertTriggerTarget(InsertTarget e, void arg) {
    keyword(TokenType.insert);
  }

  @override
  void visitInvalidStatement(InvalidStatement e, void arg) {
    throw UnsupportedError(
      'InvalidStatement does not have a textual representation',
    );
  }

  @override
  void visitIsExpression(IsExpression e, void arg) {
    visit(e.left, arg);
    keyword(TokenType.$is);

    // Avoid writing `DISTINCT FROM`, but be aware that it effectively negates
    // the generated `IS` again.
    final negated = e.negated ^ e.distinctFromSyntax;

    if (negated) {
      keyword(TokenType.not);
    }

    // `IS NOT x` would be read as a negated `IS`, so `IS (NOT x)` needs parens.
    final right = e.right;
    if (!negated &&
        right is UnaryExpression &&
        right.operator.type == TokenType.not) {
      openParen(attached: false);
      visit(right, arg);
      closeParen();
    } else {
      visit(right, arg);
    }
  }

  @override
  void visitIsNullExpression(IsNullExpression e, void arg) {
    visit(e.operand, arg);

    if (e.negated) {
      keyword(TokenType.notNull);
    } else {
      keyword(TokenType.isNull);
    }
  }

  @override
  void visitJoin(Join e, void arg) {
    visit(e.operator, null);
    _visitQueryableInJoin(e.query);

    final constraint = e.constraint;
    if (constraint is OnConstraint) {
      keyword(TokenType.on);
      visit(constraint.expression, arg);
    } else if (constraint is UsingConstraint) {
      keyword(TokenType.using);
      openParen(attached: false);
      _joinSymbols(constraint.columnNames);
      closeParen();
    }
  }

  @override
  void visitJoinOperator(JoinOperator e, void arg) {
    if (e.operator == JoinOperatorKind.comma) {
      comma();
    } else {
      if (e.natural) {
        keyword(TokenType.natural);
      }

      switch (e.operator) {
        case JoinOperatorKind.none:
          break;
        case JoinOperatorKind.comma:
          throw AssertionError("Can't happen");
        case JoinOperatorKind.left:
          keyword(TokenType.left);
          break;
        case JoinOperatorKind.right:
          keyword(TokenType.right);
          break;
        case JoinOperatorKind.full:
          keyword(TokenType.full);
          break;
        case JoinOperatorKind.inner:
          keyword(TokenType.inner);
          break;
        case JoinOperatorKind.cross:
          keyword(TokenType.cross);
          break;
      }

      if (e.outer) {
        keyword(TokenType.outer);
      }
      keyword(TokenType.join);
    }
  }

  @override
  void visitJoinClause(JoinClause e, void arg) {
    _visitQueryableInJoin(e.primary);
    visitList(e.joins, arg);
  }

  void _visitQueryableInJoin(Queryable operand) {
    if (operand is JoinClause) {
      // Nested join must be in parentheses
      openParen(attached: false);
      visit(operand, null);
      closeParen();
    } else {
      visit(operand, null);
    }
  }

  @override
  void visitLimit(Limit e, void arg) {
    keyword(TokenType.limit);
    visit(e.count, arg);

    if (e.offset != null) {
      keyword(TokenType.offset);
      visit(e.offset!, arg);
    }
  }

  @override
  void visitNamedVariable(NamedVariable e, void arg) {
    symbol(e.fullName, .word);
  }

  @override
  void visitNullLiteral(NullLiteral e, void arg) {
    keyword(TokenType.$null);
  }

  @override
  void visitNumberedVariable(NumberedVariable e, void arg) {
    symbol('?${e.explicitIndex ?? ''}', .word);
  }

  @override
  void visitNumericLiteral(NumericLiteral e, void arg) {
    final String repr;
    if (e.token case final token?) {
      // SQLite accepts some numeric literals we can't accurately represent as
      // a numeric literal (e.g. the literal in the unary expression
      // -9223372036854775808, which itself overflows an i64). Instead of trying
      // to format those, just preserve the parsed source text.
      repr = token.lexeme;
    } else if (e.isInt) {
      repr = e.value.toInt().toString();
    } else {
      final value = e.value.toDouble();
      if (value.isInfinite) {
        // Infinity is not a valid number format in SQL.
        repr = value.isNegative ? '-1e309' : '1e309';
      } else if (value.isNaN) {
        repr = 'NULL';
      } else {
        repr = value.toString();
      }
    }

    symbol(repr, repr.startsWith('-') ? .negativeNumber : .word);
  }

  @override
  void visitOrderBy(OrderBy e, void arg) {
    keyword(TokenType.order);
    keyword(TokenType.by);
    _join(e.terms);
  }

  @override
  void visitOrderingTerm(OrderingTerm e, void arg) {
    visit(e.expression, arg);
    _orderingMode(e.orderingMode);

    if (e.nulls != null) {
      keyword(TokenType.nulls);

      keyword(
        const {
          OrderingBehaviorForNulls.first: TokenType.first,
          OrderingBehaviorForNulls.last: TokenType.last,
        }[e.nulls!]!,
      );
    }
  }

  @override
  void visitParentheses(Parentheses e, void arg) {
    openParen(attached: false);
    visit(e.expression, arg);
    closeParen();
  }

  @override
  void visitRaiseExpression(RaiseExpression e, void arg) {
    keyword(TokenType.raise);
    openParen(attached: false);
    keyword(
      const {
        RaiseKind.ignore: TokenType.ignore,
        RaiseKind.rollback: TokenType.rollback,
        RaiseKind.abort: TokenType.abort,
        RaiseKind.fail: TokenType.fail,
      }[e.raiseKind]!,
    );

    if (e.errorMessage != null) {
      comma();
      stringLiteral(e.errorMessage!);
    }
    closeParen();
  }

  @override
  void visitReference(Reference e, void arg) {
    if (e.schemaName case final schemaName?) {
      identifier(schemaName, fromToken: e.schemaNameToken);
      dot();
    }
    if (e.entityName case final entityName?) {
      identifier(entityName, fromToken: e.entityNameToken);
      dot();
    }

    identifier(e.columnName, fromToken: e.columnNameToken);
  }

  @override
  visitAliasClause(AliasClause e, void arg) {
    keyword(TokenType.as);
    identifier(e.name, fromToken: e.nameToken);
  }

  @override
  void visitReturning(Returning e, void arg) {
    keyword(TokenType.returning);
    _join(e.columns);
  }

  @override
  void visitSelectInsertSource(SelectInsertSource e, void arg) {
    visit(e.stmt, arg);
  }

  @override
  void visitSelectStatement(SelectStatement e, void arg) {
    visitNullable(e.withClause, arg);
    keyword(TokenType.select);
    if (e.distinct) {
      keyword(TokenType.distinct);
    }

    _join(e.columns);

    _from(e.from);
    _where(e.where);
    visitNullable(e.groupBy, arg);
    if (e.windowDeclarations.isNotEmpty) {
      keyword(TokenType.window);

      _join(e.windowDeclarations);
    }
    visitNullable(e.orderBy, arg);
    visitNullable(e.limit, arg);
  }

  @override
  void visitSelectStatementAsSource(SelectStatementAsSource e, void arg) {
    openParen(attached: false);
    visit(e.statement, arg);
    closeParen();
    visitNullable(e.as, arg);
  }

  @override
  void visitSemicolonSeparatedStatements(
    SemicolonSeparatedStatements e,
    void arg,
  ) {
    for (final stmt in e.statements) {
      visit(stmt, arg);
      symbol(';', .semicolon);
      lineBreak();
    }
  }

  @override
  void visitSingleColumnSetComponent(SingleColumnSetComponent e, void arg) {
    visit(e.column, arg);
    symbol('=', .binaryOperator);
    visit(e.expression, arg);
  }

  @override
  void visitMultiColumnSetComponent(MultiColumnSetComponent e, void arg) {
    openParen(attached: false);
    _join(e.columns);
    closeParen();
    symbol('=', .binaryOperator);
    visit(e.rowValue, arg);
  }

  @override
  void visitStarFunctionParameter(StarFunctionParameter e, void arg) {
    symbol('*', .word);
  }

  @override
  void visitStarResultColumn(StarResultColumn e, void arg) {
    if (e.tableName != null) {
      identifier(e.tableName!, fromToken: e.tableNameToken);
      dot();
    }

    symbol('*', .word);
  }

  @override
  void visitStringComparison(StringComparisonExpression e, void arg) {
    visit(e.left, arg);
    if (e.not) {
      keyword(TokenType.not);
    }

    keyword(e.operator.type);
    visit(e.right, arg);

    if (e.escape != null) {
      keyword(TokenType.escape);
      visit(e.escape!, arg);
    }
  }

  @override
  void visitStringLiteral(StringLiteral e, void arg) {
    stringLiteral(e.value, isBinary: e.isBinary);
  }

  @override
  void visitSubQuery(SubQuery e, void arg) {
    openParen(attached: false);
    visit(e.select, arg);
    closeParen();
  }

  @override
  void visitTableConstraint(TableConstraint e, void arg) {
    if (e.name != null) {
      keyword(TokenType.constraint);
      identifier(e.name!);
    }

    if (e is KeyClause) {
      if (e.isPrimaryKey) {
        keyword(TokenType.primary);
        keyword(TokenType.key);
      } else {
        keyword(TokenType.unique);
      }

      openParen(attached: false);
      _join(e.columns);
      closeParen();
      _conflictClause(e.onConflict);
    } else if (e is CheckTable) {
      keyword(TokenType.check);
      openParen(attached: false);
      visit(e.expression, arg);
      closeParen();
    } else if (e is ForeignKeyTableConstraint) {
      keyword(TokenType.foreign);
      keyword(TokenType.key);
      openParen(attached: false);
      _join(e.columns);
      closeParen();
      visit(e.clause, arg);
    }
  }

  @override
  void visitTableReference(TableReference e, void arg) {
    if (e.schemaName != null) {
      identifier(e.schemaName!, fromToken: e.schemaNameToken);
      dot();
    }
    identifier(e.tableName, fromToken: e.tableNameToken);
    visitNullable(e.as, arg);
  }

  @override
  void visitTableValuedFunction(TableValuedFunction e, void arg) {
    if (e.schemaName case final schema?) {
      identifier(schema);
      symbol('.', .dot);
    }
    identifier(e.name);
    openParen(attached: true);
    visit(e.parameters, arg);
    closeParen();
    visitNullable(e.as, arg);
  }

  @override
  void visitTimeConstantLiteral(TimeConstantLiteral e, void arg) {
    switch (e.kind) {
      case TimeConstantKind.currentTime:
        keyword(TokenType.currentTime);
        break;
      case TimeConstantKind.currentDate:
        keyword(TokenType.currentDate);
        break;
      case TimeConstantKind.currentTimestamp:
        keyword(TokenType.currentTimestamp);
        break;
    }
  }

  @override
  void visitTuple(Tuple e, void arg) {
    openParen(attached: false);
    _join(e.expressions);
    closeParen();
  }

  @override
  void visitUnaryExpression(UnaryExpression e, void arg) {
    switch (e.operator.type) {
      case TokenType.minus:
        symbol('-', .prefixOperator);
        break;
      case TokenType.plus:
        symbol('+', .prefixOperator);
        break;
      case TokenType.tilde:
        symbol('~', .prefixOperator);
        break;
      case TokenType.not:
        keyword(TokenType.not);
        break;
      default:
        throw AssertionError('Unknown unary operator: ${e.operator}');
    }

    visit(e.inner, arg);
  }

  @override
  void visitUpdateStatement(UpdateStatement e, void arg) {
    visitNullable(e.withClause, arg);
    keyword(TokenType.update);

    if (e.or != null) {
      keyword(TokenType.or);

      keyword(
        const {
          FailureMode.rollback: TokenType.rollback,
          FailureMode.abort: TokenType.abort,
          FailureMode.replace: TokenType.replace,
          FailureMode.fail: TokenType.fail,
          FailureMode.ignore: TokenType.ignore,
        }[e.or!]!,
      );
    }

    visit(e.table, arg);
    keyword(TokenType.set);
    _join(e.set);
    _from(e.from);
    _where(e.where);
    visitNullable(e.returning, arg);
  }

  @override
  void visitUpdateTriggerTarget(UpdateTarget e, void arg) {
    keyword(TokenType.update);
    if (e.columnNames.isNotEmpty) {
      keyword(TokenType.of);
      _join(e.columnNames);
    }
  }

  @override
  void visitUpsertClause(UpsertClause e, void arg) {
    _join(e.entries, commaSeparated: false);
  }

  @override
  void visitUpsertClauseEntry(UpsertClauseEntry e, void arg) {
    keyword(TokenType.on);
    keyword(TokenType.conflict);

    if (e.onColumns != null) {
      openParen(attached: false);
      _join(e.onColumns!);
      closeParen();

      _where(e.where);
    }

    keyword(TokenType.$do);
    visit(e.action, arg);
  }

  @override
  void visitValuesSelectStatement(ValuesSelectStatement e, void arg) {
    visitNullable(e.withClause, arg);
    keyword(TokenType.$values);
    _join(e.values);
  }

  @override
  void visitValuesSource(ValuesSource e, void arg) {
    keyword(TokenType.$values);
    _join(e.values);
  }

  @override
  void visitWhen(WhenComponent e, void arg) {
    keyword(TokenType.when);
    visit(e.when, arg);
    keyword(TokenType.then);
    visit(e.then, arg);
  }

  @override
  void visitNamedWindowDefinition(NamedWindowDeclaration e, void arg) {
    identifier(e.name);
    keyword(TokenType.as);
    visitWindowDefinition(e.definition, arg);
  }

  @override
  void visitWindowDefinition(WindowDefinition e, void arg) {
    openParen(attached: false);

    if (e.baseWindowName != null) {
      identifier(e.baseWindowName!);
    }

    if (e.partitionBy.isNotEmpty) {
      keyword(TokenType.partition);
      keyword(TokenType.by);
      _join(e.partitionBy);
    }

    visitNullable(e.orderBy, arg);
    visitNullable(e.frameSpec, arg);

    closeParen();
  }

  @override
  void visitWithClause(WithClause e, void arg) {
    keyword(TokenType.$with);
    if (e.recursive) {
      keyword(TokenType.recursive);
    }

    _join(e.ctes);
  }

  @override
  void visitAlterTableStatement(AlterTableStatement e, void arg) {
    keyword(TokenType.alter);
    keyword(TokenType.table);
    e.table.accept(this, arg);
    e.instruction.accept(this, arg);
  }

  @override
  void visitRenameTo(RenameTo e, void arg) {
    keyword(TokenType.rename);
    keyword(TokenType.to);
    identifier(e.newTableName);
  }

  @override
  void visitRenameColumnTo(RenameColumnTo e, void arg) {
    keyword(TokenType.rename);
    identifier(e.oldName.columnName);
    keyword(TokenType.to);
    identifier(e.newName);
  }

  @override
  void visitAddColumn(AddColumn e, void arg) {
    keyword(TokenType.add);
    e.definition.accept(this, arg);
  }

  @override
  void visitDropColumn(DropColumn e, void arg) {
    keyword(TokenType.drop);
    identifier(e.column.columnName);
  }

  @override
  void visitAlterColumn(AlterColumn e, void arg) {
    keyword(TokenType.alter);
    keyword(TokenType.column);
    identifier(e.columnName, fromToken: e.columnNameToken);
    e.instruction.accept(this, arg);
  }

  @override
  void visitAlterColumnSetNotNull(AlterColumnSetNotNull e, void arg) {
    keyword(TokenType.set);
    keyword(TokenType.not);
    keyword(TokenType.$null);
    _conflictClause(e.onConflict);
  }

  @override
  void visitAlterColumnDropNotNull(AlterColumnDropNotNull e, void arg) {
    keyword(TokenType.drop);
    keyword(TokenType.not);
    keyword(TokenType.$null);
  }

  @override
  void visitAddConstraint(AddConstraint e, void arg) {
    keyword(TokenType.add);
    visitTableConstraint(e.checkTable, arg);
  }

  @override
  void visitDropConstraint(DropConstraint e, void arg) {
    keyword(TokenType.drop);
    keyword(TokenType.constraint);
    identifier(e.name);
  }

  void _conflictClause(ConflictClause? clause) {
    if (clause != null) {
      keyword(TokenType.on);
      keyword(TokenType.conflict);

      keyword(
        const {
          ConflictClause.rollback: TokenType.rollback,
          ConflictClause.abort: TokenType.abort,
          ConflictClause.fail: TokenType.fail,
          ConflictClause.ignore: TokenType.ignore,
          ConflictClause.replace: TokenType.replace,
        }[clause]!,
      );
    }
  }

  void _from(Queryable? from) {
    if (from != null) {
      keyword(TokenType.from);
      visit(from, null);
    }
  }

  @protected
  void comma() => symbol(',', .comma);

  @protected
  void dot() => symbol('.', .dot);

  @protected
  void openParen({required bool attached}) {
    symbol('(', attached ? .attachedOpenParen : .openParen);
  }

  @protected
  void closeParen() => symbol(')', .closeParen);

  /// Writes an identifier, escaping it if necessary.
  void identifier(String identifier, {IdentifierToken? fromToken}) {
    if (isKeyword(identifier) || _notAKeywordRegex.hasMatch(identifier)) {
      identifier = escapeIdentifier(identifier);
    }

    symbol(identifier, .word);
  }

  void dartCode(String code) {
    symbol('`$code`', .word);
  }

  void _ifNotExists(bool ifNotExists) {
    if (ifNotExists) {
      keyword(TokenType.$if);
      keyword(TokenType.not);
      keyword(TokenType.exists);
    }
  }

  void _join(Iterable<AstNode> nodes, {bool commaSeparated = true}) {
    var isFirst = true;

    for (final node in nodes) {
      if (!isFirst && commaSeparated) {
        comma();
      }

      visit(node, null);
      isFirst = false;
    }
  }

  void _joinSymbols(Iterable<String> symbols) {
    var first = true;
    for (final id in symbols) {
      if (!first) comma();
      identifier(id);
      first = false;
    }
  }

  void keyword(TokenType type) {
    symbol(reverseKeywords[type]!, .word);
  }

  void _orderingMode(OrderingMode? mode) {
    if (mode != null) {
      keyword(
        const {
          OrderingMode.ascending: TokenType.asc,
          OrderingMode.descending: TokenType.desc,
        }[mode]!,
      );
    }
  }

  @protected
  void stringLiteral(String content, {bool isBinary = false}) {
    final escapedChars = content.replaceAll("'", "''");
    symbol("${isBinary ? 'X' : ''}'$escapedChars'", .word);
  }

  /// Writes the [lexeme] of a token with the given [kind], unchanged.
  ///
  /// A space is inserted before the [lexeme] if required by
  /// [FormattingToken.needsSpaceBetween].
  void symbol(String lexeme, FormattingToken kind) {
    if (FormattingToken.needsSpaceBetween(lastToken, kind)) {
      buffer.writeCharCode($space);
    }

    buffer.write(lexeme);
    lastToken = kind;
  }

  /// Writes a line break.
  ///
  /// The next token is written without leading whitespace.
  void lineBreak() {
    buffer.writeCharCode($lf);
    lastToken = .none;
  }

  void _where(Expression? where) {
    if (where != null) {
      keyword(TokenType.where);
      visit(where, null);
    }
  }
}

/// A formatting token, used to decide whether a space should appear between
/// symbols emitted by [NodeSqlBuilder].
enum FormattingToken {
  /// The start of the output, or the start of a new line.
  none,

  /// A token consisting of a single word that doesn't start with an operator
  /// character.
  ///
  /// This includes keywords, identifiers, string literals, non-negative
  /// numbers, variables and type names.
  word,

  negativeNumber,
  binaryOperator,
  prefixOperator,

  /// An opening parenthesis written after a space, like in `IN (1, 2, 3)`.
  openParen,

  /// An opening parenthesis attached to the previous token, like in a function
  /// call `foo(1, 2, 3)`.
  attachedOpenParen,

  closeParen,
  comma,
  dot,
  semicolon,

  /// Used for drift statement declarations
  colon;

  /// Whether a space must be written between a token of kind [previous] and
  /// a token of kind [next].
  ///
  /// This returns `true` for all combinations not explicitly known to be safe
  /// without a space.
  static bool needsSpaceBetween(
    FormattingToken previous,
    FormattingToken next,
  ) {
    return switch ((previous, next)) {
      // Nothing to separate from.
      (none, _) => false,
      // Punctuation attached to the previous token.
      (
        _,
        attachedOpenParen || closeParen || comma || dot || colon || semicolon,
      ) =>
        false,
      // Punctuation attached to the next token.
      (openParen || attachedOpenParen || dot, _) => false,
      // Prefix operators are written without a space, unless the next token
      // starts with an operator character too (`- -1` or `- -x`, but not `--1`
      // which would start a comment).
      (prefixOperator, word || openParen) => false,
      _ => true,
    };
  }
}

/// Defines the [toSql] extension method that turns ast nodes into a compatible
/// textual representation.
///
/// Parsing the output of [toSql] will result in an equal AST.
extension NodeToText on AstNode {
  /// Obtains a textual representation for AST nodes.
  ///
  /// Parsing the output of [toSql] will result in an equal AST. Since only the
  /// AST is used, the output will not contain comments. It's possible for the
  /// output to have more than just whitespace changes if there are multiple
  /// ways to represent an equivalent node (e.g. the no-op `FOR EACH ROW` on
  /// triggers).
  String toSql() {
    final builder = NodeSqlBuilder(null);
    builder.visit(this, null);
    return builder.buffer.toString();
  }
}

// Allow 0, 1, 2, 3 in https://github.com/sqlite/sqlite/blob/665b6b6b35f10a46bb72377ade7c2e5d8ea42cb3/src/tokenize.c#L62-L80
final _notAKeywordRegex = RegExp(r'^$|^[0-9]|[^A-Za-z_0-9]');
