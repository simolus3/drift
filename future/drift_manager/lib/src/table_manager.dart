import 'dart:async';

import 'package:collection/collection.dart';
import 'package:drift3_preview/drift.dart';
import 'package:drift_sqlite/drift_sqlite.dart';
// ignore: depend_on_referenced_packages, implementation_imports
import 'package:drift/src/drift3_preview/src/utils/single_transformer.dart';
// ignore: depend_on_referenced_packages, implementation_imports
import 'package:drift/src/drift3_preview/src/database/connection_user.dart'
    show
        // ignore: invalid_use_of_internal_member
        InternalConnectionUser;
// ignore: depend_on_referenced_packages, implementation_imports
import 'package:drift/src/drift3_preview/src/connection/streams/store.dart';
import 'package:meta/meta.dart';

import 'composer.dart';
import 'computed_fields.dart';
import 'internal.dart';
import 'join_builder.dart';
import 'ordering.dart';
import 'references.dart';
import 'row.dart';

/// Defines a class that holds the state for a [BaseTableManager]
///
/// It holds the state for manager of [$Table] table in [$Database] database.
/// It holds the [$FilterComposer] Filters and [$OrderingComposer] Orderings and [$ComputedFieldComposer] ComputedFields for the manager.
///
/// There are 3 Dataclass generics:
///   - [$Dataclass] is the dataclass that is used to interact with the table
///   - [$DataclassWithReferences] is the dataclass that is returned when the manager is used with the [withReferences] method, this contains the dataclass and any referenced dataclasses
///   - [$ActiveDataclass] is the dataclass that is returned when the manager is used, this is either [$Dataclass] or [$DataclassWithReferences], depending if the manager has had the [withReferences] method called on it
///
/// It also holds the [$CreateCompanionCallback] and [$UpdateCompanionCallback] functions that are used to create companion builders for inserting and updating data.
/// E.G Instead of `CategoriesCompanion.insert(name: "School")` you would use `(f) => f(name: "School")`
///
/// The [$CreatePrefetchHooksCallback] refers to the function which the user will use to create a [PrefetchHooks] in `withReferences`
/// See the [BaseReferences] class for more information on how this is used.
///
/// E.G.
/// ```dart
/// users.withReferences((prefetch) => prefetch(group: true))
/// ```
@immutable
class TableManagerState<
  $Database extends GeneratedDatabase,
  $Table extends GeneratedTable<$Dataclass, $Table>,
  $Dataclass extends Object,
  $FilterComposer extends Composer<$Database, $Table>,
  $OrderingComposer extends Composer<$Database, $Table>,
  $ComputedFieldComposer extends Composer<$Database, $Table>,
  $CreateCompanionCallback extends Function,
  $UpdateCompanionCallback extends Function,
  $DataclassWithReferences,
  $ActiveDataclass,
  $CreatePrefetchHooksCallback extends Function
> {
  /// The database used to run the query.
  final $Database db;

  /// The table that the manager is for
  final $Table table;

  /// The expression that will be applied to the query
  final Expression<bool>? filter;

  /// A set of [OrderingBuilder] which will be used to apply
  /// [OrderingTerm]s to the statement when it's eventually built
  final Set<OrderingBuilder> orderingBuilders;

  /// A set of [JoinBuilder] which will be used to create [Join]s
  /// that will be applied to the build statement
  final Set<JoinBuilder> joinBuilders;

  /// Whether the query should return distinct results
  final bool? distinct;

  /// If set, the maximum number of rows that will be returned
  final int? limit;

  /// If set, the number of rows that will be skipped
  final int? offset;

  /// The [FilterComposer] for this [TableManagerState]
  /// This class will be used to create filtering [Expression]s
  /// which will be applied to the statement when its eventually created
  final $FilterComposer Function() createFilteringComposer;

  /// The [OrderingComposer] for this [TableManagerState]
  /// This class will be used to create [OrderingTerm]s
  /// which will be applied to the statement when its eventually created
  final $OrderingComposer Function() createOrderingComposer;

  /// The callback that will be used to create the composer which
  /// will be used to create computed fields for the query
  final $ComputedFieldComposer Function() createComputedFieldComposer;

  /// This function is passed to the user to create a companion
  /// for inserting data into the table
  final $CreateCompanionCallback _createCompanionCallback;

  /// This function is passed to the user to create a companion
  /// for updating data in the table
  final $UpdateCompanionCallback _updateCompanionCallback;

  /// This function is used internally to convert a simple [$Dataclass] into one which has its references attached [$DataclassWithReferences].
  /// This is used internally by [toActiveDataclass] and should not be used outside of this class.
  final List<$DataclassWithReferences> Function(List<ManagerResultRow>)
  _withReferenceMapper;

  /// Additional columns/expression that will be added to the query with computed fields
  final Set<Expression> addedColumns;

  /// This function is used to ensure that the correct dataclass type is returned by the manager.
  ///
  /// Depending on if `withReferences` was called, we will either return a list of [$Dataclass] or [$DataclassWithReferences]
  List<$ActiveDataclass> toActiveDataclass(List<ManagerResultRow> items) {
    if ($DataclassWithReferences == $ActiveDataclass) {
      return _withReferenceMapper(items) as List<$ActiveDataclass>;
    } else {
      return items.map((e) => e.readTable(table)).toList()
          as List<$ActiveDataclass>;
    }
  }

  /// If this table has references, this field will contain the function that the user will use to create a [PrefetchHooks]
  ///
  /// E.G.
  /// If the prefetch function would look like
  /// ```dart
  /// users.withReferences((prefetch) => prefetch(group: true))
  /// ```
  /// Then [_prefetchHooksCallback] would be
  /// ```dart
  /// ({bool group = false}) {
  ///   return PrefetchHooks(...)
  /// }
  /// ```
  final $CreatePrefetchHooksCallback? _prefetchHooksCallback;

  /// Prefetched data, if references with prefetching enabled were added to this manager
  ///
  /// E.G.
  /// ```dart
  /// final (group,refs) = await groups.withReferences((prefetch) => prefetch(users: true)).getSingle();
  /// final users = refs.users.prefetchedData;
  /// /// For references which were not prefetched, this field will be null
  /// final users = refs.admin.prefetchedData; // Returns null
  /// ```
  List<$ActiveDataclass>? get prefetchedData {
    if (_prefetchedData == null) {
      return null;
    }
    return toActiveDataclass(_prefetchedData);
  }

  final List<ManagerResultRow>? _prefetchedData;

  /// Once `withReferences` is called, this field will be set to the function that will be used to get the prefetched data
  late final PrefetchHooks prefetchHooks;

  /// Defines a class which holds the state for a table manager
  /// It contains the database instance, the table instance, and any filters/orderings that will be applied to the query
  /// This is held in a separate class than the [BaseTableManager] so that the state can be passed down from the root manager to the lower level managers
  ///
  /// This class is used internally by the [BaseTableManager] and should not be used directly
  TableManagerState({
    required this.db,
    required this.table,
    required this.createFilteringComposer,
    required this.createOrderingComposer,
    required this.createComputedFieldComposer,
    required $CreateCompanionCallback createCompanionCallback,
    required $UpdateCompanionCallback updateCompanionCallback,
    required List<$DataclassWithReferences> Function(List<ManagerResultRow>)
    withReferenceMapper,
    required $CreatePrefetchHooksCallback? prefetchHooksCallback,
    PrefetchHooks? prefetchHooks,
    List<ManagerResultRow>? prefetchedData,
    this.filter,
    this.distinct,
    this.limit,
    this.offset,
    this.addedColumns = const {},
    this.orderingBuilders = const {},
    this.joinBuilders = const {},
  }) : prefetchHooks = prefetchHooks ?? PrefetchHooks(db: db),
       _prefetchedData = prefetchedData,
       _prefetchHooksCallback = prefetchHooksCallback,
       _withReferenceMapper = withReferenceMapper,
       _createCompanionCallback = createCompanionCallback,
       _updateCompanionCallback = updateCompanionCallback;

  /// Copy this state with the given values
  TableManagerState<
    $Database,
    $Table,
    $Dataclass,
    $FilterComposer,
    $OrderingComposer,
    $ComputedFieldComposer,
    $CreateCompanionCallback,
    $UpdateCompanionCallback,
    $DataclassWithReferences,
    $ActiveDataclass,
    $CreatePrefetchHooksCallback
  >
  copyWith({
    bool? distinct,
    int? limit,
    int? offset,
    Expression<bool>? filter,
    Set<OrderingBuilder>? orderingBuilders,
    Set<JoinBuilder>? joinBuilders,
    List<$Dataclass>? prefetchedData,
    PrefetchHooks? prefetchHooks,
    Set<Expression>? addedColumns,
  }) {
    /// When we import prefetchedData, it's already in its Row Class,
    /// we need to place it into a result row for the manager to work with it
    final prefetchedDataAsTypedResult = prefetchedData
        ?.map((e) => ManagerResultRow.fromValues(tables: {table: e}))
        .toList();

    return TableManagerState(
      db: db,
      table: table,
      createFilteringComposer: createFilteringComposer,
      createOrderingComposer: createOrderingComposer,
      createComputedFieldComposer: createComputedFieldComposer,
      createCompanionCallback: _createCompanionCallback,
      updateCompanionCallback: _updateCompanionCallback,
      withReferenceMapper: _withReferenceMapper,
      prefetchHooksCallback: _prefetchHooksCallback,
      addedColumns: addedColumns ?? this.addedColumns,
      prefetchedData: prefetchedDataAsTypedResult ?? _prefetchedData,
      prefetchHooks: prefetchHooks ?? this.prefetchHooks,
      filter: filter ?? this.filter,
      joinBuilders: joinBuilders ?? this.joinBuilders,
      orderingBuilders: orderingBuilders ?? this.orderingBuilders,
      distinct: distinct ?? this.distinct,
      limit: limit ?? this.limit,
      offset: offset ?? this.offset,
    );
  }

  /// When a user calls `withReferences` on a manager, we return a copy which is
  /// set to return a `$DataclassWithReferences` instead of just a `$Dataclass`
  ///
  /// This function is used to make that copy.
  TableManagerState<
    $Database,
    $Table,
    $Dataclass,
    $FilterComposer,
    $OrderingComposer,
    $ComputedFieldComposer,
    $CreateCompanionCallback,
    $UpdateCompanionCallback,
    $DataclassWithReferences,
    $DataclassWithReferences,
    $CreatePrefetchHooksCallback
  >
  copyWithActiveDataclass() {
    return TableManagerState(
      db: db,
      table: table,
      createFilteringComposer: createFilteringComposer,
      createOrderingComposer: createOrderingComposer,
      createComputedFieldComposer: createComputedFieldComposer,
      createCompanionCallback: _createCompanionCallback,
      updateCompanionCallback: _updateCompanionCallback,
      withReferenceMapper: _withReferenceMapper,
      filter: filter,
      joinBuilders: joinBuilders,
      orderingBuilders: orderingBuilders,
      distinct: distinct,
      limit: limit,
      offset: offset,
      prefetchHooksCallback: _prefetchHooksCallback,
      prefetchedData: _prefetchedData,
      addedColumns: addedColumns,
    );
  }

  /// This method creates a copy of this manager state with a join added to the query.
  ///
  /// If the join already exists in the [joinBuilders], but has `useColumns: false`, we update the JoinBuilder.
  TableManagerState<
    $Database,
    $Table,
    $Dataclass,
    $FilterComposer,
    $OrderingComposer,
    $ComputedFieldComposer,
    $CreateCompanionCallback,
    $UpdateCompanionCallback,
    $DataclassWithReferences,
    $ActiveDataclass,
    $CreatePrefetchHooksCallback
  >
  withJoin({
    required GeneratedTable currentTable,
    required GeneratedTable referencedTable,
    required TableColumn currentColumn,
    required TableColumn referencedColumn,
  }) {
    final joinBuilder = JoinBuilder(
      currentTable: currentTable,
      referencedTable: referencedTable,
      currentColumn: currentColumn,
      referencedColumn: referencedColumn,
      useColumns: true,
    );
    // If there is already a join builder for this table, we will replace it
    // to ensure that we have `useColumns` set to true
    final newJoinBuilders =
        joinBuilders
            .whereNot(
              (element) =>
                  element.currentColumn == currentColumn &&
                  element.referencedColumn == referencedColumn,
            )
            .toSet()
          ..add(joinBuilder);
    return TableManagerState(
      db: db,
      table: table,
      createFilteringComposer: createFilteringComposer,
      createOrderingComposer: createOrderingComposer,
      createComputedFieldComposer: createComputedFieldComposer,
      createCompanionCallback: _createCompanionCallback,
      updateCompanionCallback: _updateCompanionCallback,
      withReferenceMapper: _withReferenceMapper,
      filter: filter,
      joinBuilders: newJoinBuilders,
      orderingBuilders: orderingBuilders,
      distinct: distinct,
      limit: limit,
      offset: offset,
      prefetchHooksCallback: _prefetchHooksCallback,
      prefetchedData: _prefetchedData,
      addedColumns: addedColumns,
    );
  }

  /// Builds a select statement with the given target columns, or all columns if none are provided
  SelectStatement buildSelectStatement({Iterable<Expression>? targetColumns}) {
    final joins = joinBuilders.map((e) => e.buildJoin()).toList();

    SelectStatement joinedStatement;
    // If we are only selecting specific columns, we can use a selectOnly statement
    if (targetColumns != null) {
      joinedStatement = (db.selectOnly(table, distinct: distinct ?? false)
        ..addColumns(targetColumns));
      // Add the joins to the statement
      joinedStatement = joinedStatement.join(joins);
    } else {
      joinedStatement = db
          .select(table, distinct: distinct ?? false)
          .join(joins);
    }

    // Add any additional columns/expression that were added
    joinedStatement.addColumns(addedColumns);

    // If there are any added column, then group by primary key and apply filter to it
    // other wise add the filter to the select directly
    if (addedColumns.isNotEmpty) {
      // ignore: invalid_use_of_visible_for_overriding_member
      joinedStatement.groupBy(table.resolvedPrimaryKey, having: filter);
    } else if (filter != null) {
      joinedStatement.where(filter!);
    }

    // Apply orderings and limits
    joinedStatement.orderBy(
      orderingBuilders.map((e) => e.buildTerm()).toList(),
    );
    if (limit != null) {
      joinedStatement.limit(limit!, offset: offset);
    }

    return joinedStatement;
  }

  /// Build an update statement based on the manager state
  UpdateStatement<$Dataclass, $Table> buildUpdateStatement() {
    final UpdateStatement<$Dataclass, $Table> updateStatement;
    if (joinBuilders.isEmpty) {
      updateStatement = db.update(table);
      if (filter != null) {
        updateStatement.where((_) => filter!);
      }
    } else {
      updateStatement = db.update(table);

      final identity = _rowIdentity();
      final subquery = buildSelectStatement(targetColumns: [identity]);
      updateStatement.where((tbl) => identity.isInQuery(subquery));
    }
    return updateStatement;
  }

  /// The column used to find the rows matched by a [filter] that needs joins
  /// when updating or deleting them.
  ///
  /// A single-column primary key identifies a row on its own, and other tables
  /// on sqlite use the rowid. Matching the columns of a composite primary key
  /// one by one would also match combinations of values from different rows,
  /// so those tables, and tables without a primary key or rowid, are not
  /// supported.
  Expression<Object> _rowIdentity() {
    final primaryKey = table.resolvedPrimaryKey;

    if (primaryKey.length == 1) {
      return primaryKey.single;
    } else if (!table.withoutRowId && db.dialect is SqliteDialect) {
      return SchemaColumn<int>(name: '_rowid_', sqlType: SqlType.int)
        ..owningResultSet = table;
    }

    throw UnsupportedError(
      'Cannot update or delete rows of `${table.entityName}` with a filter on '
      'a referenced table, because the table has no single-column primary key '
      'or rowid to identify the matching rows.',
    );
  }

  /// Count the number of rows that would be returned by the built statement
  Future<int> count() async {
    final countExpression = countAll();
    final SelectStatement statement;
    if (joinBuilders.isEmpty) {
      statement = buildSelectStatement(targetColumns: [countExpression]);
    } else {
      final subquery = Subquery(buildSelectStatement(), 'subquery');
      statement = db.selectOnly(subquery)..addColumns([countExpression]);
    }
    return await statement
        .map((row) => row.read(countExpression)!)
        .get()
        .then((value) => value.firstOrNull ?? 0);
  }

  /// Check if any rows exists using the built statement
  Future<bool> exists() async {
    final BaseSelectStatement statement = buildSelectStatement();
    final query = existsQuery(statement);
    final existsStatement = db.selectOnly(table)..addColumns([query]);
    return (await existsStatement.map((p0) => p0.read(query)).get().then((
      value,
    ) {
      return value.firstOrNull ?? false;
    }));
  }

  /// Build a delete statement based on the manager state
  DeleteStatement buildDeleteStatement() {
    final DeleteStatement<$Dataclass, $Table> deleteStatement;
    if (joinBuilders.isEmpty) {
      deleteStatement = db.delete(table);
      if (filter != null) {
        deleteStatement.where((_) => filter!);
      }
    } else {
      deleteStatement = db.delete(table);

      final identity = _rowIdentity();
      final subquery = buildSelectStatement(targetColumns: [identity]);
      deleteStatement.where((tbl) => identity.isInQuery(subquery));
    }
    return deleteStatement;
  }
}

/// Base class for all table managers
/// Most of this classes functionality is kept in a separate [TableManagerState] class
/// This is so that the state can be passed down to lower level managers
@immutable
abstract class BaseTableManager<
  $Database extends GeneratedDatabase,
  $Table extends GeneratedTable<$Dataclass, $Table>,
  $Dataclass extends Object,
  $FilterComposer extends Composer<$Database, $Table>,
  $OrderingComposer extends Composer<$Database, $Table>,
  $ComputedFieldComposer extends Composer<$Database, $Table>,
  $CreateCompanionCallback extends Function,
  $UpdateCompanionCallback extends Function,
  $DataclassWithReferences,
  $ActiveDataclass,
  $CreatePrefetchHooksCallback extends Function
>
    extends Selectable<$ActiveDataclass> {
  /// The state for this manager
  final TableManagerState<
    $Database,
    $Table,
    $Dataclass,
    $FilterComposer,
    $OrderingComposer,
    $ComputedFieldComposer,
    $CreateCompanionCallback,
    $UpdateCompanionCallback,
    $DataclassWithReferences,
    $ActiveDataclass,
    $CreatePrefetchHooksCallback
  >
  $state;

  /// Create a new [BaseTableManager] instance
  ///
  /// {@macro manager_internal_use_only}
  BaseTableManager(this.$state);

  /// This function with return a new manager which will return each item in the database with its references
  ///
  /// The references are returned as a prefiltered manager, which will only return the items which are related to the item
  ///
  /// For example:
  /// ```dart
  /// for (final (group,refs) in await groups.withReferences().get()) {
  ///   final usersInGroup = await refs.users.get();
  ///   /// Is identical to:
  ///   final usersInGroup = await users.filter((f) => f.group.id(group.id)).get();
  /// }
  /// ```
  /// ### Prefetching
  ///
  /// The keen among you may notice that the above code is extremely inefficient, as it will run a query for each group to get the users in that group.
  /// This could mean hundreds of queries for a single page of data, grinding your application to a halt.
  ///
  /// The solution to this is to use prefetching, which will run a single query to get all the data you need.
  ///
  /// For example:
  /// ```dart
  /// for (final (group,refs) in await groups.withReferences((prefetch) => prefetch(users: true)).get()) {
  ///   final usersInGroup = refs.users.prefetchedData;
  /// }
  /// ```
  ///
  /// Note that `prefetchedData` will be null if the reference was not prefetched.
  ProcessedTableManager<
    $Database,
    $Table,
    $Dataclass,
    $FilterComposer,
    $OrderingComposer,
    $ComputedFieldComposer,
    $CreateCompanionCallback,
    $UpdateCompanionCallback,
    $DataclassWithReferences,
    $DataclassWithReferences,
    $CreatePrefetchHooksCallback
  >
  withReferences([
    final PrefetchHooks Function($CreatePrefetchHooksCallback prefetch)?
    prefetch,
  ]) {
    // Build the prefetch hooks based on the user's input
    final prefetchHooks = ($state._prefetchHooksCallback != null)
        ? prefetch?.call($state._prefetchHooksCallback!)
        : null;

    // Return a new manager which is configured to return a
    // `$DataclassWithReferences` instead of a `$Dataclass`
    return ProcessedTableManager(
      $state.copyWithActiveDataclass().copyWith(prefetchHooks: prefetchHooks),
    );
  }

  /// Add computed fields to the statement which will be used to add additional columns to the query
  /// These columns will be returned in the result set and can be used in filters/orderings
  ///
  /// {@macro computed_field_example}
  ProcessedTableManager<
    $Database,
    $Table,
    $Dataclass,
    $FilterComposer,
    $OrderingComposer,
    $ComputedFieldComposer,
    $CreateCompanionCallback,
    $UpdateCompanionCallback,
    $DataclassWithReferences,
    $DataclassWithReferences,
    $CreatePrefetchHooksCallback
  >
  withFields(Iterable<BaseComputedField<Object>> computedFields) {
    final joinBuilders = computedFields
        .map((e) => e.joinBuilders)
        .expand((e) => e)
        .toSet();
    final addedColumns = computedFields.map((e) => e.expression).toSet();
    return ProcessedTableManager(
      $state.copyWith(
        addedColumns: $state.addedColumns.union(addedColumns),
        joinBuilders: $state.joinBuilders.union(joinBuilders),
      ),
    ).withReferences();
  }

  /// Add a limit to the statement
  ProcessedTableManager<
    $Database,
    $Table,
    $Dataclass,
    $FilterComposer,
    $OrderingComposer,
    $ComputedFieldComposer,
    $CreateCompanionCallback,
    $UpdateCompanionCallback,
    $DataclassWithReferences,
    $ActiveDataclass,
    $CreatePrefetchHooksCallback
  >
  limit(int limit, {int? offset}) {
    return ProcessedTableManager($state.copyWith(limit: limit, offset: offset));
  }

  /// Add ordering to the statement
  ProcessedTableManager<
    $Database,
    $Table,
    $Dataclass,
    $FilterComposer,
    $OrderingComposer,
    $ComputedFieldComposer,
    $CreateCompanionCallback,
    $UpdateCompanionCallback,
    $DataclassWithReferences,
    $ActiveDataclass,
    $CreatePrefetchHooksCallback
  >
  orderBy(ComposableOrdering Function($OrderingComposer o) o) {
    final composer = $state.createOrderingComposer();

    final orderings = o(composer);
    return ProcessedTableManager(
      $state.copyWith(
        orderingBuilders: $state.orderingBuilders.union(
          orderings.orderingBuilders,
        ),
        joinBuilders: $state.joinBuilders.union(composer.$joinBuilders.toSet()),
      ),
    );
  }

  /// Add a filter to the statement
  ///
  /// Any filters that were previously applied will be combined with an AND operator
  ProcessedTableManager<
    $Database,
    $Table,
    $Dataclass,
    $FilterComposer,
    $OrderingComposer,
    $ComputedFieldComposer,
    $CreateCompanionCallback,
    $UpdateCompanionCallback,
    $DataclassWithReferences,
    $ActiveDataclass,
    $CreatePrefetchHooksCallback
  >
  filter(
    Expression<bool> Function($FilterComposer f) f, {
    BooleanOperator combineWith = .and,
  }) {
    final composer = $state.createFilteringComposer();
    final filter = f(composer);
    final combinedFilter = switch (($state.filter, filter)) {
      (null, var filter) => filter,
      (var filter1, var filter2) =>
        combineWith == BooleanOperator.and
            ? (filter1!) & (filter2)
            : (filter1!) | (filter2),
    };
    return ProcessedTableManager(
      $state.copyWith(
        filter: combinedFilter,
        joinBuilders: $state.joinBuilders.union(composer.$joinBuilders.toSet()),
      ),
    );
  }

  /// Writes all non-null fields from the entity into the columns of all rows
  /// that match the [filter] clause. Warning: That also means that, when you're
  /// not setting a where clause explicitly, this method will update all rows in
  /// the [$state.table].
  ///
  /// The fields that are null on the entity object will not be changed by
  /// this operation, they will be ignored.
  ///
  /// Returns the amount of rows that have been affected by this operation.
  ///
  /// See also: [RootTableManager.replace], which does not require [filter] statements and
  /// supports setting fields back to null.
  Future<int> update(
    Insertable<$Dataclass> Function($UpdateCompanionCallback o) f,
  ) => $state.buildUpdateStatement().write(f($state._updateCompanionCallback));

  /// Return the count of rows matched by the built statement
  /// When counting rows, the query will only count distinct rows by default
  Future<int> count({bool distinct = true}) {
    return $state.copyWith(distinct: distinct).count();
  }

  /// Checks whether any rows exist
  Future<bool> exists() {
    return $state.exists();
  }

  /// Deletes all rows matched by built statement
  ///
  /// Returns the amount of rows that were deleted by this statement directly
  /// (not including additional rows that might be affected through triggers or
  /// foreign key constraints).
  Future<int> delete() => $state.buildDeleteStatement().go();

  /// Executes this statement, like [get], but only returns one
  /// value. If the query returns no or too many rows, the returned future will
  /// complete with an error.
  ///
  /// Be aware that this operation won't put a limit clause on this statement,
  /// if that's needed you would have to do use [limit]:
  /// You should only use this method if you know the query won't have more than
  /// one row, for instance because you used `limit(1)` or you know the filters
  /// you've applied will only match one row.
  ///
  /// See also: [getSingleOrNull], which returns `null` instead of
  /// throwing if the query completes with no rows.
  ///
  /// The [distinct] parameter (enabled by default) controls whether to generate
  /// a `SELECT DISTINCT` query, removing duplicates from the result.
  @override
  Future<$ActiveDataclass> getSingle({
    AbortToken? abort,
    bool distinct = true,
  }) async => (await get(distinct: distinct, abort: abort)).single;

  /// Creates an auto-updating stream of this statement, similar to
  /// [watch]. However, it is assumed that the query will only emit
  /// one result, so instead of returning a `Stream<List<D>>`, this returns a
  /// `Stream<D>`. If, at any point, the query emits no or more than one rows,
  /// an error will be added to the stream instead.
  ///
  /// The [distinct] parameter (enabled by default) controls whether to generate
  /// a `SELECT DISTINCT` query, removing duplicates from the result.
  @override
  Stream<$ActiveDataclass> watchSingle({bool distinct = true}) =>
      watch(distinct: distinct).transform(singleElements());

  /// Executes the statement and returns all rows as a list.
  ///
  /// Use [limit] and [offset] to limit the number of rows returned
  /// An offset will only be applied if a limit is also set
  ///
  /// The [distinct] parameter (disabled by default) controls whether to generate
  /// a `SELECT DISTINCT` query, removing duplicates from the result.
  @override
  Future<List<$ActiveDataclass>> get({
    AbortToken? abort,
    bool distinct = false,
    int? limit,
    int? offset,
  }) async {
    return $state.db.transaction(
      options: const TransactionOptions(readOnly: true),
      abort: abort,
      () async {
        /// Fetch the items from the database with the prefetch hooks applied
        var items = await $state.prefetchHooks
            .withJoins($state)
            .copyWith(distinct: distinct, limit: limit, offset: offset)
            .buildSelectStatement()
            .get(abort: abort);

        /// Apply the prefetch hooks to the items
        final withPrefetchedData = await $state.prefetchHooks.addPrefetchedData(
          [for (final row in items) ManagerResultRow.fromDriftRow(row)],
        );
        return $state.toActiveDataclass(withPrefetchedData);
      },
    );
  }

  /// Creates an auto-updating stream of the result that emits new items
  /// whenever any table used in this statement changes.
  ///
  /// Use [limit] and [offset] to limit the number of rows returned
  /// An offset will only be applied if a limit is also set
  ///
  /// The [distinct] parameter (disabled by default) controls whether to generate
  /// a `SELECT DISTINCT` query, removing duplicates from the result.
  @override
  QueryStream<List<$ActiveDataclass>> watch({
    bool distinct = false,
    int? limit,
    int? offset,
  }) {
    /// Build a select statement so we can extract the tables that should be watched
    var baseSelect = $state.prefetchHooks
        .withJoins($state)
        .copyWith(distinct: distinct, limit: limit, offset: offset)
        .buildSelectStatement();

    final asStatement = $state.db.dialect.compile(baseSelect);
    final streams = $state.db.currentStreamQueryStore();

    final fetcher = QueryStreamFetcher(
      prepare: () => {},
      readsFrom: .allOf([
        for (final watched in asStatement.watchedTables) .onTableName(watched),
        for (final additional in $state.prefetchHooks.explicitlyWatchedTables)
          .onTable(additional),
      ]),
      fetchData: (abort) async {
        return get(
          abort: abort,
          distinct: distinct,
          limit: limit,
          offset: offset,
        );
      },
    );

    return QueryStream(
      fetcher: fetcher,
      stream: streams.registerStream(fetcher),
    );
  }

  /// Executes this statement, like [get], but only returns one
  /// value. If the result too many values, this method will throw. If no
  /// row is returned, `null` will be returned instead.
  ///
  /// See also: [getSingle], which can be used if the query will
  /// always evaluate to exactly one row.
  ///
  /// The [distinct] parameter (enabled by default) controls whether to generate
  /// a `SELECT DISTINCT` query, removing duplicates from the result.
  @override
  Future<$ActiveDataclass?> getSingleOrNull({
    AbortToken? abort,
    bool distinct = true,
  }) async {
    final list = await get(distinct: distinct, abort: abort);
    if (list.isEmpty) {
      return null;
    } else {
      return list.single;
    }
  }

  /// Creates an auto-updating stream of this statement, similar to
  /// [watch]. However, it is assumed that the query will only
  /// emit one result, so instead of returning a `Stream<List<D>>`, this
  /// returns a `Stream<D?>`. If the query emits more than one row at
  /// some point, an error will be emitted to the stream instead.
  /// If the query emits zero rows at some point, `null` will be added
  /// to the stream instead.
  ///
  /// The [distinct] parameter (enabled by default) controls whether to generate
  /// a `SELECT DISTINCT` query, removing duplicates from the result.
  @override
  Stream<$ActiveDataclass?> watchSingleOrNull({bool distinct = true}) =>
      watch(distinct: distinct).transform(singleElementsOrNull());
}

/// A table manager that exposes methods to a table manager that already has
/// filters/orderings/limit applied.
///
/// Some methods, like [RootTableManager.create] are intentionally not present
/// on [ProcessedTableManager] because combining e.g. [BaseTableManager.filter]
/// with [RootTableManager.create] makes little sense - there is no `WHERE`
/// clause on inserts.
/// By introducing a separate interface for managers with filters applied to
/// them, the API doesn't allow combining incompatible clauses and operations.
///
// As of now this is identical to [BaseTableManager] but it's kept separate for
// future extensibility.
///
/// {@macro manager_internal_use_only}
@immutable
class ProcessedTableManager<
  $Database extends GeneratedDatabase,
  $Table extends GeneratedTable<$Dataclass, $Table>,
  $Dataclass extends Object,
  $FilterComposer extends Composer<$Database, $Table>,
  $OrderingComposer extends Composer<$Database, $Table>,
  $ComputedFieldComposer extends Composer<$Database, $Table>,
  $CreateCompanionCallback extends Function,
  $UpdateCompanionCallback extends Function,
  $DataclassWithReferences,
  $ActiveDataclass,
  $CreatePrefetchHooksCallback extends Function
>
    extends
        BaseTableManager<
          $Database,
          $Table,
          $Dataclass,
          $FilterComposer,
          $OrderingComposer,
          $ComputedFieldComposer,
          $CreateCompanionCallback,
          $UpdateCompanionCallback,
          $DataclassWithReferences,
          $ActiveDataclass,
          $CreatePrefetchHooksCallback
        > {
  /// Create a new [ProcessedTableManager] instance
  ///
  /// {@macro manager_internal_use_only}
  ProcessedTableManager(super.$state);

  /// Prefetched data, if references with prefetching enabled were added to this manager
  ///
  /// E.G.
  /// ```dart
  /// final (group,refs) = await groups.withReferences((prefetch) => prefetch(users: true)).getSingle();
  /// final users = refs.users.prefetchedData;
  /// /// For references which were not prefetched, this field will be null
  /// final users = refs.admin.prefetchedData; // Returns null
  /// ```
  List<$ActiveDataclass>? get prefetchedData => $state.prefetchedData;
}

/// A table manager with top level function for creating, reading, updating, and
/// deleting items.
@immutable
abstract class RootTableManager<
  $Database extends GeneratedDatabase,
  $Table extends GeneratedTable<$Dataclass, $Table>,
  $Dataclass extends Object,
  $FilterComposer extends Composer<$Database, $Table>,
  $OrderingComposer extends Composer<$Database, $Table>,
  $ComputedFieldComposer extends Composer<$Database, $Table>,
  $CreateCompanionCallback extends Function,
  $UpdateCompanionCallback extends Function,
  $DataclassWithReferences,
  $ActiveDataclass,
  $CreatePrefetchHooksCallback extends Function
>
    extends
        BaseTableManager<
          $Database,
          $Table,
          $Dataclass,
          $FilterComposer,
          $OrderingComposer,
          $ComputedFieldComposer,
          $CreateCompanionCallback,
          $UpdateCompanionCallback,
          $DataclassWithReferences,
          $ActiveDataclass,
          $CreatePrefetchHooksCallback
        > {
  /// Create a new [RootTableManager] instance
  ///
  /// {@template manager_internal_use_only}
  /// This class is implemented by the code generator and should
  /// not be instantiated or extended manually.
  /// {@endtemplate}
  RootTableManager(super.$state);

  InsertStatement<$Dataclass, $Table> _createInsertStatement(
    InsertMode? mode,
    UpsertClause<$Dataclass, $Table>? onConflict,
  ) {
    var stmt = InsertStatement($state.db, $state.table);
    if (mode != null) stmt.mode(mode);
    if (onConflict != null) stmt.onConflict(onConflict);
    return stmt;
  }

  /// Creates a new row in the table using the given function
  ///
  /// By default, an exception will be thrown if another row with the same
  /// primary key already exists. This behavior can be overridden with [mode],
  /// for instance by using [InsertMode.replace] or [InsertMode.insertOrIgnore].
  ///
  /// To apply a partial or custom update in case of a conflict, you can also
  /// use an [upsert clause](https://sqlite.org/lang_UPSERT.html) by using
  /// [onConflict]. See [InsertStatement.insert] for more information.
  ///
  /// By default, the [onConflict] clause will only consider the table's primary
  /// key. If you have additional columns with uniqueness constraints, you have
  /// to manually add them to the clause's [DoUpdate.target].
  ///
  /// Returns the `rowid` of the inserted row. For tables with an auto-increment
  /// column, the `rowid` is the generated value of that column. The returned
  /// value can be inaccurate when [onConflict] is set and the insert behaved
  /// like an update.
  ///
  /// If the table doesn't have a `rowid`, you can't rely on the return value.
  /// Still, the future will always complete with an error if the insert fails.
  Future<int> create(
    Insertable<$Dataclass> Function($CreateCompanionCallback o) f, {
    InsertMode? mode,
    UpsertClause<$Dataclass, $Table>? onConflict,
  }) {
    return _createInsertStatement(
      mode,
      onConflict,
    ).insert(f($state._createCompanionCallback));
  }

  /// Inserts a row into the table and returns it.
  ///
  /// Depending on the [InsertMode] or the [DoUpdate] `onConflict` clause, the
  /// insert statement may not actually insert a row into the database. Since
  /// this function was declared to return a non-nullable row, it throws an
  /// exception in that case. Use [createReturningOrNull] when performing an
  /// insert with an insert mode like [InsertMode.insertOrIgnore] or when using
  /// a [DoUpdate] with a `where` clause clause.
  Future<$Dataclass> createReturning(
    Insertable<$Dataclass> Function($CreateCompanionCallback o) f, {
    InsertMode? mode,
    UpsertClause<$Dataclass, $Table>? onConflict,
  }) {
    return _createInsertStatement(
      mode,
      onConflict,
    ).insertReturning(f($state._createCompanionCallback));
  }

  /// Inserts a row into the table and returns it.
  ///
  /// When no row was inserted and no exception was thrown, for instance because
  /// [InsertMode.insertOrIgnore] was used or because the upsert clause had a
  /// `where` clause that didn't match, `null` is returned instead.
  Future<$Dataclass?> createReturningOrNull(
    Insertable<$Dataclass> Function($CreateCompanionCallback o) f, {
    InsertMode? mode,
    UpsertClause<$Dataclass, $Table>? onConflict,
  }) {
    return _createInsertStatement(
      mode,
      onConflict,
    ).insertReturningOrNull(f($state._createCompanionCallback));
  }

  /// Create multiple rows in the table using the given function
  ///
  /// All fields in a row that don't have a default value or auto-increment
  /// must be set and non-null.
  ///
  /// By default, an exception will be thrown if another row with the same
  /// primary key already exists. This behavior can be overridden with [mode],
  /// for instance by using [InsertMode.replace] or [InsertMode.insertOrIgnore].
  /// Using [bulkCreate] will not disable primary keys or any column constraint
  /// checks.
  /// [onConflict] can be used to create an upsert clause for engines that
  /// support it. For details and examples, see [InsertStatement.insert].
  ///
  /// When the `returning` parameter is enabled (it defaults to `false`, this
  /// returns rows that have been created). Otherwise, this method returns an
  /// empty list.
  Future<List<$Dataclass>> bulkCreate(
    Iterable<Insertable<$Dataclass>> Function($CreateCompanionCallback o) f, {
    InsertMode? mode,
    UpsertClause<$Dataclass, $Table>? onConflict,
    bool returning = false,
  }) async {
    final statements = <(BatchedStatement, ReturningClause)>[];
    final db = $state.db;

    final results = await db.batch((b) {
      for (final insertable in f($state._createCompanionCallback)) {
        final statement = _createInsertStatement(
          mode,
          onConflict,
        ).values(insertable);
        if (returning) {
          statement.returningAll();
          statements.add((b.addStatement(statement), statement.returning!));
        } else {
          b.addStatement(statement);
        }
      }
    });

    return _interpreteBatchResult(results, statements);
  }

  /// Replaces the old version of [entity] that is stored in the database with
  /// the fields of the [entity] provided here. This implicitly applies a
  /// [filter] clause to rows with the same primary key as [entity], so that only
  /// the row representing outdated data will be replaced.
  ///
  /// If [entity] has absent values (set to null on the [DataClass] or
  /// explicitly to absent on the [UpdateCompanion]), and a default value for
  /// the field exists, that default value will be used. Otherwise, the field
  /// will be reset to null. This behavior is different to [update], which simply
  /// ignores such fields without changing them in the database.
  ///
  /// Returns true if a row was affected by this operation.
  Future<bool> replace(Insertable<$Dataclass> entity) {
    return $state.db.update($state.table).replace(entity);
  }

  /// Replace multiple rows in the table
  ///
  /// If any of the [entities] has an absent value (set to null on the [DataClass] or
  /// explicitly to absent on the [UpdateCompanion]), and a default value for
  /// the field exists, that default value will be used. Otherwise, the field
  /// will be reset to null. This behavior is different to [update], which simply
  /// ignores such fields without changing them in the database.
  Future<List<$Dataclass>> bulkReplace(
    Iterable<Insertable<$Dataclass>> entities, {
    bool returning = false,
  }) async {
    final statements = <(BatchedStatement, ReturningClause)>[];
    final db = $state.db;
    final table = $state.table;

    final result = await db.batch((b) {
      for (final entity in entities) {
        final stmt = UpdateStatement(db, table)..prepareReplace(entity);
        if (returning) {
          stmt.returningAll();
          statements.add((b.addStatement(stmt), stmt.returning!));
        } else {
          b.addStatement(stmt);
        }
      }

      b.replaceAll($state.table, entities);
    });

    return _interpreteBatchResult(result, statements);
  }

  List<$Dataclass> _interpreteBatchResult(
    BatchResult result,
    List<(BatchedStatement, ReturningClause)> statements,
  ) {
    final mappedRows = <$Dataclass>[];
    for (final (stmt, returningClause) in statements) {
      final queryResult = stmt.resolveResult(result);
      mappedRows.addAll(
        returningClause.interpretResults($state.db, queryResult, $state.table),
      );
    }

    return mappedRows;
  }

  /// Create an computed field for adding additional columns to the query
  ///
  /// The `computed field` and `computed fieldWithConverter` methods allow you to create computed fields that add additional columns to a query. These columns are computed directly by the database. This approach has significant performance benefits compared to querying all the data and performing the calculations yourself in your Dart code.
  ///
  /// ### Example
  ///
  /// Consider the following example where we use the `computed field` method to filter users who are in an admin group and to aggregate the number of users in each group:
  /// {@template computed_field_example}
  /// ```dart
  /// /// Filter users who are in an admin group
  /// final inAdminGroup = db.managers.users.computed field((a) => a.group.isAdmin);
  /// final users = db.managers.users.withComputedFields([inAdminGroup]).filter(inAdminGroup.filter(true)).get();
  ///
  /// /// Aggregate the number of users in each group
  /// final userCount = db.managers.group.computed field((a) => a.users((a) => a.id.count()));
  /// final groups = db.managers.group.withComputedFields([userCount]).get();
  /// for (final (group, refs) in groups) {
  ///   final count = userCount.read(refs);
  /// }
  /// ```
  /// In this example:
  /// - The `inAdminGroup` computed field filters users directly in the database, ensuring that only users in the admin group are retrieved.
  /// - The `userCount` computed field aggregates the number of users in each group within the database, providing the count directly without needing to load all user data into your application.
  /// {@endtemplate}
  ///
  /// By leveraging these database calculations, you can achieve faster query performance and more efficient resource usage in your application.
  ///
  /// See also: [computed fieldWithConverter] for computed fields on columns with type converters
  ComputedField<T> computedField<T extends Object>(
    Expression<T> Function($ComputedFieldComposer a) a,
  ) {
    final composer = $state.createComputedFieldComposer();
    final expression = a(composer);
    return ComputedField(expression, composer.$joinBuilders.toSet());
  }

  /// Create an [computed field] with type converter support
  ///
  /// See the documentation for [computed field] for more information
  ComputedFieldWithConverter<DartType, Sql, $Table>
  computedfieldWithConverter<DartType, Sql extends Object>(
    TableColumnWithTypeConverter<DartType, Sql> Function(
      $ComputedFieldComposer a,
    )
    a,
  ) {
    final composer = $state.createComputedFieldComposer();
    final expression = a(composer);
    return ComputedFieldWithConverter(
      expression,
      composer.$joinBuilders.toSet(),
    );
  }
}
