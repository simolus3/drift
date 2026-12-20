import 'dart:js_interop';

import 'package:drift/drift.dart';
import 'package:drift_sqlite/drift_sqlite.dart';
import 'package:drift_sqlite/web.dart';
import 'package:web/web.dart';
import 'package:web_worker_example/database.dart';

void main() async {
  final client = WasmDatabase.withWorker(
      databaseWorker: '/worker.dart.js', sqlite3Uri: '/sqlite3.wasm');
  final opened = await client.open('worker');

  print('Opened WASM database: ${opened.result.implementation}');

  final db = MyDatabase(DriftConnection(
      dialect: SqliteDialect.new, openConnection: (_) async => opened.session));

  final output = document.getElementById('output')!;
  final input = document.getElementById('field')! as HTMLInputElement;
  final submit = document.getElementById('submit')! as HTMLButtonElement;

  db.allEntries().watch().listen((rows) {
    output.innerHTML = ''.toJS;

    for (final row in rows) {
      output.appendChild(HTMLLIElement()..textContent = row.value);
    }
  });

  submit.onClick.listen((event) {
    db.addEntry(input.value);
    input.value = '';
  });
}
