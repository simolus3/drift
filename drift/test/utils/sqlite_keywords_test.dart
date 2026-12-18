// ignore: deprecated_member_use_from_same_package
import 'package:drift/sqlite_keywords.dart';
import 'package:test/test.dart';

void main() {
  test('escapeIfNeeded', () {
    expect(escapeIfNeeded('foo'), 'foo');
    expect(escapeIfNeeded('c0'), 'c0');
    expect(escapeIfNeeded('select'), '"select"');
    expect(escapeIfNeeded('a b'), '"a b"');
    // Unquoted, these would be a syntax error or an integer literal.
    expect(escapeIfNeeded('2fa'), '"2fa"');
    expect(escapeIfNeeded('1'), '"1"');
    expect(escapeIfNeeded(''), '""');
  });
}
