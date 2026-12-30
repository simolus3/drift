import 'dart:async';
import 'dart:js_interop';

import 'package:drift3_preview/drift.dart';
import 'package:meta/meta.dart';
import 'package:sqlite3_web/sqlite3_web.dart';
import 'package:web/web.dart';

import 'protocol.dart';

/// A [StreamQueryStore] receiving and sending table updates to a worker, which
/// then distributes them to other tab.
@internal
final class WorkerStreamQueries extends StreamQueryStore {
  final Database _database;
  final StreamController<Set<TableUpdate>> _localUpdates =
      StreamController.broadcast(sync: true);
  StreamSubscription<MessageEvent>? _receive;

  WorkerStreamQueries(this._database, MessagePort receiveUpdates) {
    receiveUpdates.start();
    _receive = EventStreamProviders.messageEvent
        .forTarget(receiveUpdates)
        .listen((event) {
          if (SerializedTableUpdate.read(event.data) case final updates?) {
            _localUpdates.add(updates);
          }
        });
  }

  @override
  void handleTableUpdates(Set<TableUpdate> updates) {
    _localUpdates.add(updates);
    _database.customRequest(
      SendTableUpdates(
        type: BaseRequest.typeSendTableUpdates,
        updates: updates.map(SerializedTableUpdate.of).toList().toJS,
      ),
    );
  }

  @override
  Stream<Set<TableUpdate>> updatesForSync(TableUpdateQuery query) {
    return _localUpdates.stream.where((tables) => tables.any(query.matches));
  }

  @override
  Future<void> close() {
    _localUpdates.close();
    _receive?.cancel();
    return super.close();
  }
}
