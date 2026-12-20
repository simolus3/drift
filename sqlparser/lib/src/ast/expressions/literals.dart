part of '../ast.dart';

// https://www.sqlite.org/syntax/literal-value.html

sealed class Literal<T, Tkn extends Token> extends Expression {
  Tkn? token;
  T get value;

  Literal();

  @override
  final Iterable<AstNode> childNodes = const <AstNode>[];

  @override
  void transformChildren<A>(Transformer<A> transformer, A arg) {}

  @override
  String toString() {
    return 'Literal with value $value';
  }
}

final class NullLiteral<T> extends Literal {
  @override
  Null get value => null;

  @override
  R accept<A, R>(AstVisitor<A, R> visitor, A arg) {
    return visitor.visitNullLiteral(this, arg);
  }
}

final class NumericLiteral extends Literal<num, NumericToken> {
  @override
  final num value;

  final bool isInt;

  NumericLiteral(this.value, [bool? isInt]) : isInt = isInt ?? value is int;

  @override
  R accept<A, R>(AstVisitor<A, R> visitor, A arg) {
    return visitor.visitNumericLiteral(this, arg);
  }
}

final class BooleanLiteral extends Literal<bool, Token> {
  @override
  final bool value;

  BooleanLiteral(this.value);

  @override
  R accept<A, R>(AstVisitor<A, R> visitor, A arg) {
    return visitor.visitBooleanLiteral(this, arg);
  }
}

final class StringLiteral extends Literal<String, StringLiteralToken> {
  @override
  final String value;
  final bool isBinary;

  StringLiteral(this.value, {this.isBinary = false});

  @override
  R accept<A, R>(AstVisitor<A, R> visitor, A arg) {
    return visitor.visitStringLiteral(this, arg);
  }
}

enum TimeConstantKind { currentTime, currentDate, currentTimestamp }

final class TimeConstantLiteral extends Literal<Never, Token> {
  final TimeConstantKind kind;

  TimeConstantLiteral(this.kind);

  @override
  R accept<A, R>(AstVisitor<A, R> visitor, A arg) {
    return visitor.visitTimeConstantLiteral(this, arg);
  }

  @override
  Never get value => throw UnimplementedError('TimeConstantLiteral.value');

  @override
  String toString() {
    return 'TimeConstantLiteral: $kind';
  }
}
