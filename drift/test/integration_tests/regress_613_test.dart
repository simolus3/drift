import 'package:drift/drift.dart';
import 'package:test/test.dart';

part 'regress_613_test.g.dart';

class NullableFlags extends Table {
  BoolColumn get nullToAbsent => boolean().nullable()();
}

class RequiredFlags extends Table {
  BoolColumn get nullToAbsent => boolean()();
}

class NullableTexts extends Table {
  TextColumn get nullToAbsent => text().nullable()();
}

@DriftDatabase(tables: [NullableFlags, RequiredFlags, NullableTexts])
class Database extends _$Database {
  Database(super.e);

  @override
  int get schemaVersion => 1;
}

void main() {
  group('toCompanion with a column named nullToAbsent', () {
    test('nullable bool', () {
      const unset = NullableFlag();
      expect(unset.toCompanion(true).nullToAbsent, const Value<bool?>.absent());
      expect(unset.toCompanion(false).nullToAbsent, const Value<bool?>(null));

      const set = NullableFlag(nullToAbsent: false);
      expect(set.toCompanion(true).nullToAbsent, const Value<bool?>(false));
      expect(set.toCompanion(false).nullToAbsent, const Value<bool?>(false));
    });

    test('non-nullable bool', () {
      const row = RequiredFlag(nullToAbsent: false);
      expect(row.toCompanion(true).nullToAbsent, const Value(false));
      expect(row.toCompanion(false).nullToAbsent, const Value(false));
    });

    test('nullable text', () {
      const unset = NullableText();
      expect(
        unset.toCompanion(true).nullToAbsent,
        const Value<String?>.absent(),
      );
      expect(unset.toCompanion(false).nullToAbsent, const Value<String?>(null));

      const set = NullableText(nullToAbsent: 'a');
      expect(set.toCompanion(true).nullToAbsent, const Value<String?>('a'));
      expect(set.toCompanion(false).nullToAbsent, const Value<String?>('a'));
    });
  });
}
