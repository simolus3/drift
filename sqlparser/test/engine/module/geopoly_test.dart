import 'package:sqlparser/sqlparser.dart';
import 'package:test/test.dart';

final _geopolyOptions = EngineOptions(
  enabledExtensions: const [GeopolyExtension()],
);

void main() {
  group('creating geopoly tables', () {
    final engine = SqlEngine(_geopolyOptions);

    test('can create geopoly table', () {
      final result = engine.analyze(
        '''CREATE VIRTUAL TABLE geo USING geopoly(a integer not null, b integer, c);''',
      );

      final table = const SchemaFromCreateTable().read(
        result.root as TableInducingStatement,
      );

      expect(table.name, 'geo');
      final columns = table.resultColumns;
      expect(columns, hasLength(4));
      expect(
        columns[0].type,
        const ResolvedType(
          type: BasicType.blob,
          nullable: true,
          hints: [IsGeopolyPolygon()],
        ),
      );
      expect(
        columns[1].type,
        const ResolvedType(type: BasicType.int, nullable: false),
      );
      expect(
        columns[2].type,
        const ResolvedType(type: BasicType.int, nullable: true),
      );
      expect(
        columns[3].type,
        const ResolvedType(type: BasicType.any, nullable: true),
      );
    });
  });
}
