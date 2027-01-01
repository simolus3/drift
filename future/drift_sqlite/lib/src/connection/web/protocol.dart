import 'dart:js_interop';

import 'package:drift3_preview/drift.dart';
import 'package:meta/meta.dart';
import 'package:sqlite3_web/protocol_utils.dart' as utils;
import 'package:web/web.dart' as web;

@JS()
@anonymous
@internal
extension type BaseRequest._(JSObject _) implements JSObject {
  @JS('t')
  external String get type;

  static const String typeExecuteBatch = 'b';
  static const String typeCheckInitialized = 'c';
  static const String typeExecute = 'e';
  static const String typeReceiveTableUpdates = 'r';
  static const String typeSendTableUpdates = 's';
}

/// Asks the worker whether a non-empty database file already exists.
///
/// This is sent when we might have to initialize the database.
@JS()
@anonymous
@internal
extension type CheckExistsRequest._(JSObject _) implements BaseRequest {
  external factory CheckExistsRequest._literal({@JS('t') required String type});

  factory CheckExistsRequest() {
    return CheckExistsRequest._literal(type: BaseRequest.typeCheckInitialized);
  }
}

/// A serialized [StatementInfo].
@JS()
@anonymous
@internal
extension type ExecuteRequest._(JSObject _) implements BaseRequest {
  @JS('a')
  external String get sql;
  @JS('b')
  external JSArray get parameters;
  @JS('c')
  external JSArrayBuffer get parameterTypes;
  @JS('d')
  external bool get needsResultSet;

  @JS('e')
  external bool get requireInTransaction;

  external factory ExecuteRequest({
    @JS('a') required String sql,
    @JS('b') required JSArray parameters,
    @JS('c') required JSArrayBuffer parameterTypes,
    @JS('d') required bool needsResultSet,
    @JS('e') required bool requireInTransaction,
    @JS('t') required String type,
  });

  utils.DecodedTypedValues get decodedParameters =>
      utils.deserializeParameters(parameters, parameterTypes);
}

/// A serialized [StatementBatch].
@JS()
@anonymous
@internal
extension type ExecuteBatchRequest._(JSObject _) implements BaseRequest {
  @JS('a')
  external JSArray<JSString> get sql;
  @JS('b')
  external JSArray<ExecuteBatchEntry> get entries;
  @JS('e')
  external bool requireInTransaction;

  external factory ExecuteBatchRequest({
    @JS('a') required JSArray<JSString> sql,
    @JS('b') required JSArray<ExecuteBatchEntry> entries,
    @JS('e') required bool requireInTransaction,
    @JS('t') required String type,
  });
}

/// A serialized [StatementInBatch].
@JS()
@anonymous
@internal
extension type ExecuteBatchEntry._(JSObject _) implements JSObject {
  @JS('a')
  external int sqlIndex;
  @JS('b')
  external JSArray get parameters;
  @JS('c')
  external JSArrayBuffer get parameterTypes;
  @JS('d')
  external bool get needsResultSet;

  external factory ExecuteBatchEntry({
    @JS('a') required int sqlIndex,
    @JS('b') required JSArray parameters,
    @JS('c') required JSArrayBuffer parameterTypes,
    @JS('d') required bool needsResultSet,
  });

  utils.DecodedTypedValues get decodedParameters =>
      utils.deserializeParameters(parameters, parameterTypes);
}

/// A serialized [QueryResult].
@JS()
@anonymous
@internal
extension type SerializedQueryResult._(JSObject _) implements JSObject {
  @JS('a')
  external JSNumber? get affectedRows;
  @JS('b')
  external JSNumber? get lastInsertRowId;
  @JS('c')
  external JSObject? get serializedResultSet;

  external factory SerializedQueryResult({
    @JS('a') required JSNumber? affectedRows,
    @JS('b') required JSNumber? lastInsertRowId,
    @JS('c') required JSObject? serializedResultSet,
  });

  QueryResult asQueryResult() {
    RawResultSet? resultSet;
    if (serializedResultSet case final serialized?) {
      final rawResultSet = utils.deserializeResultSet(serialized);
      resultSet = RawResultSet.fromRows(
        columnNames: rawResultSet.columnNames,
        rows: rawResultSet.rows,
      );
    }

    return QueryResult(
      resultSet: resultSet,
      affectedRows: affectedRows?.toDartInt,
      lastInsertRowId: lastInsertRowId?.toDartInt,
    );
  }
}

/// Requests that the database worker sends update notifications to the
/// indicated message port.
extension type ReceiveTableUpdates._(JSObject _) implements BaseRequest {
  external factory ReceiveTableUpdates._literal({
    @JS('t') required String type,

    /// The name of a broadcast channel used to share update notifications.
    @JS('n') required JSString? name,

    @JS('p') required web.MessagePort port,
  });

  /// The name for the channel to listen on.
  @JS('n')
  external JSString? get name;

  /// The name for the channel to listen on.
  @JS('p')
  external web.MessagePort get port;

  /// @nodoc
  factory ReceiveTableUpdates(
    web.MessagePort port, {
    String? broadcastChannel,
  }) => ReceiveTableUpdates._literal(
    type: BaseRequest.typeReceiveTableUpdates,
    port: port,
    name: broadcastChannel?.toJS,
  );
}

/// Sends a set of table updates to the worker.
extension type SendTableUpdates._(JSObject _) implements BaseRequest {
  /// @nodoc
  external factory SendTableUpdates({
    @JS('t') required String type,
    @JS('u') required JSArray<SerializedTableUpdate> updates,
  });

  /// Serialized updates to send.
  @JS('u')
  external JSArray<SerializedTableUpdate> get updates;
}

@JS()
@anonymous
@internal
extension type SerializedTableUpdate._(JSObject _) implements JSObject {
  external factory SerializedTableUpdate({
    required JSString? kind,
    required JSString table,
  });

  factory SerializedTableUpdate.of(TableUpdate update) {
    return SerializedTableUpdate(
      kind: update.kind?.name.toJS,
      table: update.table.toJS,
    );
  }

  external JSString? get kind;
  external JSString get table;

  TableUpdate get toTableUpdate {
    final updateKind = _updateKindByName[kind?.toDart];

    return TableUpdate(table.toDart, kind: updateKind);
  }

  static final _updateKindByName = UpdateKind.values.asNameMap();

  static Set<TableUpdate>? read(JSAny? fromJs) {
    if (!_ArrayWrapper.isArray(fromJs).toDart) {
      return null;
    }

    final asList = (fromJs as JSArray).toDart;
    if (asList.isEmpty) return null;

    return {
      for (final entry in asList.cast<SerializedTableUpdate>())
        entry.toTableUpdate,
    };
  }
}

@JS('Array')
extension type _ArrayWrapper._(JSArray _) implements JSObject {
  external static JSBoolean isArray(JSAny? value);
}
