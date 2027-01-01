part of '../query_builder.dart';

sealed class _BaseInExpression extends Expression<bool> {
  final Expression _expression;
  final bool _not;

  _BaseInExpression(this._expression, this._not);

  @override
  Precedence get precedence => Precedence.comparisonEq;

  @override
  void writeInto(GenerationContext context) {
    writeInner(context, _expression);

    if (_not) {
      context.buffer.write(' NOT');
    }
    context.buffer.write(' IN (');

    _writeValues(context);
    context.buffer.write(')');
  }

  void _writeValues(GenerationContext context);
}

final class _InExpression<T extends Object> extends _BaseInExpression {
  final List<Expression<T>> _values;

  _InExpression(Expression expression, this._values, bool not)
    : super(expression, not);

  @override
  void writeInto(GenerationContext context) {
    // Like for other comparisons, date times stored as text can't be compared
    // directly. This doesn't apply to custom types, which may use a format that
    // julianday can't parse, or to databases without a julianday function.
    if ((_expression, _values)
        case (
          final Expression<DateTime> expression,
          final List<Expression<DateTime>> values,
        )
        when context.typeMapping.storeDateTimesAsText &&
            context.dialect == SqlDialect.sqlite &&
            [
              expression,
              ...values,
            ].every((e) => e.driftSqlType == DriftSqlType.dateTime)) {
      final days = [for (final value in values) value.julianday];
      _InExpression(expression.julianday, days, _not).writeInto(context);
    } else {
      super.writeInto(context);
    }
  }

  @override
  void _writeValues(GenerationContext context) {
    var first = true;
    for (final value in _values) {
      if (first) {
        first = false;
      } else {
        context.buffer.write(', ');
      }

      value.writeInto(context);
    }
  }

  @override
  int get hashCode => Object.hash(_expression, _equality, _not);

  @override
  bool operator ==(Object other) {
    return other is _InExpression &&
        other._expression == _expression &&
        _equality.equals(other._values, _values) &&
        other._not == _not;
  }
}

final class _InSelectExpression extends _BaseInExpression {
  final BaseSelectStatement _select;

  _InSelectExpression(this._select, Expression expression, bool not)
    : super(expression, not);

  @override
  void _writeValues(GenerationContext context) {
    _select.writeInto(context);
  }

  @override
  int get hashCode => Object.hash(_expression, _select, _not);

  @override
  bool operator ==(Object other) {
    return other is _InSelectExpression &&
        other._expression == _expression &&
        other._select == _select &&
        other._not == _not;
  }
}
