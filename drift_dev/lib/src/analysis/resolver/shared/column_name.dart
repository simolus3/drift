import 'package:analyzer/dart/ast/token.dart';
import 'package:recase/recase.dart';

final _illegalChars = RegExp(r'[^0-9a-zA-Z_]');
final _leadingDigits = RegExp(r'^\d*');
final _nonAscii = RegExp(r'[^\x00-\x7F]');

extension type SqlName(String source) implements String {
  /// A suitable Dart name for the SQL identifier.
  ///
  /// Replaces every non-ASCII code unit in this with `u` followed by its
  /// four-digit hex value, e.g. `اسم` becomes `u0627u0633u0645`.
  ///
  /// SQLite allows these code units in identifiers, but Dart doesn't. Unlike
  /// removing them, this keeps names that only differ in them apart.
  String get dartName {
    return source.replaceAllMapped(_nonAscii, (match) {
      final codeUnit = match[0]!.codeUnitAt(0);
      return 'u${codeUnit.toRadixString(16).padLeft(4, '0')}';
    });
  }
}

/// Selects a valid Dart name for a column in SQL.
///
/// This includes:
///  - replacing non-ASCII characters with [escapeNonAscii].
///  - stripping leaading numbers and characters that can't appear in a Dart
///    identifier.
///  - defaulting to `empty` if a column only consists of invalid names.
///  - changing the case of the identifier to `camelCase`.
///  - appending a `$` if the name is a reserved Dart keyword (e.g. `class`),
///    or conflicts with a name defined in a super class (e.g. `text`).
///
/// This transformation may map distinct SQL identifiers to the same Dart name
/// (e.g. `dartNameForSqlColumn('1a') == dartNameForSqlColumn('2a')`). To
/// generate unique names, this function can append numbers to the generated
/// identifier to make them unique. To make use of that, pass an iterable of
/// names already taken in [existingNames].
String dartNameForSqlColumn(
  String name, {
  Iterable<String> existingNames = const Iterable.empty(),
  Set<String> reservedNames = const {},
}) {
  // remove chars which cannot appear in dart identifiers, also strip away
  // leading digits
  var escapedName = SqlName(name).dartName;
  escapedName = escapedName
      .replaceAll(_illegalChars, '')
      .replaceFirst(_leadingDigits, '');

  if (escapedName.isEmpty) {
    escapedName = 'empty';
  }

  escapedName = ReCase(escapedName).camelCase;

  // A reserved keyword like `class` is not a valid Dart identifier, so it can't
  // be used as a getter, field or parameter name. Append a `$` to make it one.
  // Names reserved by the caller (e.g. because they're already used by another
  // member of the generated class) are escaped the same way.
  if ((Keyword.keywords[escapedName]?.isReservedWord ?? false) ||
      reservedNames.contains(escapedName)) {
    escapedName = '$escapedName\$';
  }

  final potentialAmbiguousName = escapedName;
  var counter = 1;
  while (existingNames.contains(escapedName)) {
    escapedName = potentialAmbiguousName + counter.toString();
    counter++;
  }
  return escapedName;
}

/// Returns the names of members that the class generated for a table defined
/// in SQL has in addition to the fields for its columns.
///
/// These classes extend drift's `Table` class and mix in `TableInfo` (or
/// `ResultSet` with the drift3 preview), so a column named like one of their
/// members (e.g. `text`, which is a method on `Table`) would conflict with that
/// member. Passing these names as `reservedNames` to [dartNameForSqlColumn]
/// avoids that.
///
/// `moduleAndArgs` is only a member of the classes for virtual tables (from
/// `VirtualTableInfo`), but it's reserved for all tables so that there is one
/// constant set for each drift version.
Set<String> tableClassMemberNames({required bool drift3}) {
  const alwaysForbidden = {
    // Object
    'hashCode',
    'noSuchMethod',
    'runtimeType',
    'toString',
    // Table
    'blob',
    'boolean',
    'customConstraints',
    'customType',
    'dateTime',
    'dontWriteConstraints',
    'int64',
    'intEnum',
    'integer',
    'isStrict',
    'primaryKey',
    'real',
    'tableName',
    'text',
    'textEnum',
    'uniqueKeys',
    'withoutRowId',
    // VirtualTableInfo
    'moduleAndArgs',
  };

  return drift3
      ? const {
          ...alwaysForbidden,
          // Table
          'col',
          'json',
          // ResultSet
          'alias',
          'aliasOrName',
          'asSelfType',
          'columns',
          'columnsByName',
          'createMapperFromPositions',
          'createMapperToDart',
          'entityName',
          'mapFromCompanion',
          'withAlias',
        }
      : const {
          ...alwaysForbidden,
          // Table
          'sqliteAny',
          // TableInfo
          'actualTableName',
          'aliasedName',
          'asDslTable',
          'attachedDatabase',
          'columnsByName',
          'createAlias',
          'entityName',
          'map',
          'mapFromCompanion',
          'validateIntegrity',
        };
}
