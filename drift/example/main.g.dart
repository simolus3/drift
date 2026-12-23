// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'main.dart';

// ignore_for_file: type=lint
class $TodoCategoriesTable extends TodoCategories
    with ResultSet<TodoCategory, $TodoCategoriesTable>
    implements GeneratedTable<TodoCategory, $TodoCategoriesTable> {
  @override
  final String? alias;
  $TodoCategoriesTable([this.alias]);
  @override
  late final TableColumn<int> id = TableColumn<int>(
    name: 'id',
    sqlType: SqlType.int,
    requiredDuringInsert: false,
    constraints: () => [
      const ColumnPrimaryKeyConstraint(isAutoIncrementing: true),
      const ColumnNotNullConstraint(),
    ],
  )..owningResultSet = this;
  @override
  late final TableColumn<String> name = TableColumn<String>(
    name: 'name',
    sqlType: SqlType.text,
    requiredDuringInsert: true,
    constraints: () => [const ColumnNotNullConstraint()],
  )..owningResultSet = this;
  @override
  List<TableColumn> get columns => [id, name];
  @override
  String get entityName => $name;
  static const String $name = 'todo_categories';
  @override
  $TodoCategoriesTable asSelfType() => this;

  @override
  Set<TableColumn> get resolvedPrimaryKey => {id};
  @override
  TodoCategory? Function(RawRow) createMapperFromPositions(
    DriftDialect dialect,
    List<ColumnPosition> positions,
  ) {
    final pos$id = positions[0].index;
    final type$0 = dialect.intType;
    final pos$name = positions[1].index;
    final type$1 = dialect.textType;
    return (RawRow row) {
      // Not part of row if non-nullable column "id" is missing
      if (row[pos$id] == null) {
        return null;
      }
      return TodoCategory(
        id: type$0.dartValue(row[pos$id]!),
        name: type$1.dartValue(row[pos$name]!),
      );
    };
  }

  @override
  $TodoCategoriesTable withAlias(String alias) {
    return $TodoCategoriesTable(alias);
  }

  @override
  List<TableConstraint> get tableConstraints => [];
}

class TodoCategory extends LegacyDataClass implements Insertable<TodoCategory> {
  final int id;
  final String name;
  const TodoCategory({required this.id, required this.name});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id, SqlType.int);
    map['name'] = Variable<String>(name, SqlType.text);
    return map;
  }

  TodoCategoriesCompanion toCompanion(bool nullToAbsent) {
    return TodoCategoriesCompanion(id: Value(id), name: Value(name));
  }

  factory TodoCategory.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TodoCategory(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
    };
  }

  TodoCategory copyWith({int? id, String? name}) =>
      TodoCategory(id: id ?? this.id, name: name ?? this.name);
  TodoCategory copyWithCompanion(TodoCategoriesCompanion data) {
    return TodoCategory(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TodoCategory(')
          ..write('id: $id, ')
          ..write('name: $name')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TodoCategory && other.id == this.id && other.name == this.name);
}

class TodoCategoriesCompanion extends UpdateCompanion<TodoCategory> {
  final Value<int> id;
  final Value<String> name;
  const TodoCategoriesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
  });
  TodoCategoriesCompanion.insert({
    this.id = const Value.absent(),
    required String name,
  }) : name = Value(name);
  static Insertable<TodoCategory> custom({
    Expression<int>? id,
    Expression<String>? name,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
    });
  }

  TodoCategoriesCompanion copyWith({Value<int>? id, Value<String>? name}) {
    return TodoCategoriesCompanion(id: id ?? this.id, name: name ?? this.name);
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value, SqlType.int);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value, SqlType.text);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TodoCategoriesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name')
          ..write(')'))
        .toString();
  }
}

class $TodoItemsTable extends TodoItems
    with ResultSet<TodoItem, $TodoItemsTable>
    implements GeneratedTable<TodoItem, $TodoItemsTable> {
  @override
  final String? alias;
  $TodoItemsTable([this.alias]);
  @override
  late final TableColumn<int> id = TableColumn<int>(
    name: 'id',
    sqlType: SqlType.int,
    requiredDuringInsert: false,
    constraints: () => [
      const ColumnPrimaryKeyConstraint(isAutoIncrementing: true),
      const ColumnNotNullConstraint(),
    ],
  )..owningResultSet = this;
  @override
  late final TableColumn<String> title = TableColumn<String>(
    name: 'title',
    sqlType: SqlType.text,
    requiredDuringInsert: true,
    constraints: () => [const ColumnNotNullConstraint()],
  )..owningResultSet = this;
  @override
  late final TableColumn<String> content = TableColumn<String>(
    name: 'content',
    sqlType: SqlType.text,
    requiredDuringInsert: false,
  )..owningResultSet = this;
  @override
  late final TableColumn<int> categoryId = TableColumn<int>(
    name: 'category_id',
    sqlType: SqlType.int,
    requiredDuringInsert: true,
    constraints: () => [
      const ColumnNotNullConstraint(),
      const ColumnForeignKeyConstraint(
        otherTableName: 'todo_categories',
        otherColumnName: 'id',
      ),
    ],
  )..owningResultSet = this;
  @override
  late final TableColumn<String> generatedText = TableColumn<String>(
    name: 'generated_text',
    sqlType: SqlType.text,
    requiredDuringInsert: false,
    constraints: () => [
      ColumnGeneratedAs(
        title + const Literal(' (') + content + const Literal(')'),
        stored: false,
      ),
    ],
  )..owningResultSet = this;
  @override
  List<TableColumn> get columns => [
    id,
    title,
    content,
    categoryId,
    generatedText,
  ];
  @override
  String get entityName => $name;
  static const String $name = 'todo_items';
  @override
  $TodoItemsTable asSelfType() => this;

  @override
  Set<TableColumn> get resolvedPrimaryKey => {id};
  @override
  TodoItem? Function(RawRow) createMapperFromPositions(
    DriftDialect dialect,
    List<ColumnPosition> positions,
  ) {
    final pos$id = positions[0].index;
    final type$0 = dialect.intType;
    final pos$title = positions[1].index;
    final type$1 = dialect.textType;
    final pos$content = positions[2].index;
    final pos$categoryId = positions[3].index;
    final pos$generatedText = positions[4].index;
    return (RawRow row) {
      // Not part of row if non-nullable column "id" is missing
      if (row[pos$id] == null) {
        return null;
      }
      return TodoItem(
        id: type$0.dartValue(row[pos$id]!),
        title: type$1.dartValue(row[pos$title]!),
        content: type$1.nullableDartValue(row[pos$content]),
        categoryId: type$0.dartValue(row[pos$categoryId]!),
        generatedText: type$1.nullableDartValue(row[pos$generatedText]),
      );
    };
  }

  @override
  $TodoItemsTable withAlias(String alias) {
    return $TodoItemsTable(alias);
  }

  @override
  List<TableConstraint> get tableConstraints => [];
}

class TodoItem extends LegacyDataClass implements Insertable<TodoItem> {
  final int id;
  final String title;
  final String? content;
  final int categoryId;
  final String? generatedText;
  const TodoItem({
    required this.id,
    required this.title,
    this.content,
    required this.categoryId,
    this.generatedText,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id, SqlType.int);
    map['title'] = Variable<String>(title, SqlType.text);
    if (!nullToAbsent || content != null) {
      map['content'] = Variable<String>(content, SqlType.text);
    }
    map['category_id'] = Variable<int>(categoryId, SqlType.int);
    return map;
  }

  TodoItemsCompanion toCompanion(bool nullToAbsent) {
    return TodoItemsCompanion(
      id: Value(id),
      title: Value(title),
      content: content == null && nullToAbsent
          ? const Value.absent()
          : Value(content),
      categoryId: Value(categoryId),
    );
  }

  factory TodoItem.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TodoItem(
      id: serializer.fromJson<int>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      content: serializer.fromJson<String?>(json['content']),
      categoryId: serializer.fromJson<int>(json['categoryId']),
      generatedText: serializer.fromJson<String?>(json['generatedText']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'title': serializer.toJson<String>(title),
      'content': serializer.toJson<String?>(content),
      'categoryId': serializer.toJson<int>(categoryId),
      'generatedText': serializer.toJson<String?>(generatedText),
    };
  }

  TodoItem copyWith({
    int? id,
    String? title,
    Value<String?> content = const Value.absent(),
    int? categoryId,
    Value<String?> generatedText = const Value.absent(),
  }) => TodoItem(
    id: id ?? this.id,
    title: title ?? this.title,
    content: content.present ? content.value : this.content,
    categoryId: categoryId ?? this.categoryId,
    generatedText: generatedText.present
        ? generatedText.value
        : this.generatedText,
  );
  @override
  String toString() {
    return (StringBuffer('TodoItem(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('content: $content, ')
          ..write('categoryId: $categoryId, ')
          ..write('generatedText: $generatedText')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, title, content, categoryId, generatedText);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TodoItem &&
          other.id == this.id &&
          other.title == this.title &&
          other.content == this.content &&
          other.categoryId == this.categoryId &&
          other.generatedText == this.generatedText);
}

class TodoItemsCompanion extends UpdateCompanion<TodoItem> {
  final Value<int> id;
  final Value<String> title;
  final Value<String?> content;
  final Value<int> categoryId;
  const TodoItemsCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.content = const Value.absent(),
    this.categoryId = const Value.absent(),
  });
  TodoItemsCompanion.insert({
    this.id = const Value.absent(),
    required String title,
    this.content = const Value.absent(),
    required int categoryId,
  }) : title = Value(title),
       categoryId = Value(categoryId);
  static Insertable<TodoItem> custom({
    Expression<int>? id,
    Expression<String>? title,
    Expression<String>? content,
    Expression<int>? categoryId,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (content != null) 'content': content,
      if (categoryId != null) 'category_id': categoryId,
    });
  }

  TodoItemsCompanion copyWith({
    Value<int>? id,
    Value<String>? title,
    Value<String?>? content,
    Value<int>? categoryId,
  }) {
    return TodoItemsCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      categoryId: categoryId ?? this.categoryId,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value, SqlType.int);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value, SqlType.text);
    }
    if (content.present) {
      map['content'] = Variable<String>(content.value, SqlType.text);
    }
    if (categoryId.present) {
      map['category_id'] = Variable<int>(categoryId.value, SqlType.int);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TodoItemsCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('content: $content, ')
          ..write('categoryId: $categoryId')
          ..write(')'))
        .toString();
  }
}

class TodoCategoryItemCountData extends LegacyDataClass {
  final String name;
  final int? itemCount;
  const TodoCategoryItemCountData({required this.name, this.itemCount});
  factory TodoCategoryItemCountData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TodoCategoryItemCountData(
      name: serializer.fromJson<String>(json['name']),
      itemCount: serializer.fromJson<int?>(json['itemCount']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'name': serializer.toJson<String>(name),
      'itemCount': serializer.toJson<int?>(itemCount),
    };
  }

  TodoCategoryItemCountData copyWith({
    String? name,
    Value<int?> itemCount = const Value.absent(),
  }) => TodoCategoryItemCountData(
    name: name ?? this.name,
    itemCount: itemCount.present ? itemCount.value : this.itemCount,
  );
  @override
  String toString() {
    return (StringBuffer('TodoCategoryItemCountData(')
          ..write('name: $name, ')
          ..write('itemCount: $itemCount')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(name, itemCount);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TodoCategoryItemCountData &&
          other.name == this.name &&
          other.itemCount == this.itemCount);
}

class $TodoCategoryItemCountView extends TodoCategoryItemCount
    with ResultSet<TodoCategoryItemCountData, $TodoCategoryItemCountView>
    implements
        GeneratedView<TodoCategoryItemCountData, $TodoCategoryItemCountView> {
  @override
  final String? alias;
  $TodoCategoryItemCountView([this.alias]);
  $TodoItemsTable get todoItems => $TodoItemsTable().withAlias('t0');
  $TodoCategoriesTable get todoCategories =>
      $TodoCategoriesTable().withAlias('t1');
  @override
  List<SchemaColumn> get columns => [name, itemCount];
  @override
  String get entityName => 'todo_category_item_count';
  @override
  Null get sqlDefinition => null;
  @override
  $TodoCategoryItemCountView asSelfType() => this;

  @override
  TodoCategoryItemCountData? Function(RawRow) createMapperFromPositions(
    DriftDialect dialect,
    List<ColumnPosition> positions,
  ) {
    final pos$name = positions[0].index;
    final type$0 = dialect.textType;
    final pos$itemCount = positions[1].index;
    final type$1 = dialect.intType;
    return (RawRow row) {
      // Not part of row if non-nullable column "name" is missing
      if (row[pos$name] == null) {
        return null;
      }
      return TodoCategoryItemCountData(
        name: type$0.dartValue(row[pos$name]!),
        itemCount: type$1.nullableDartValue(row[pos$itemCount]),
      );
    };
  }

  late final ViewColumn<String> name = ViewColumn<String>(
    name: 'name',
    sqlType: SqlType.text,
    expression: todoCategories.name,
  )..owningResultSet = this;
  late final ViewColumn<int> itemCount = ViewColumn<int>(
    name: 'item_count',
    sqlType: SqlType.int,
    expression: BaseAggregate(todoItems.id).count(),
  )..owningResultSet = this;
  @override
  $TodoCategoryItemCountView withAlias(String alias) {
    return $TodoCategoryItemCountView(alias);
  }

  @override
  SelectStatement? get query =>
      (GeneratedView.defineStatementForView(
        todoCategories,
      )..addColumns(columns)).innerJoin(
        todoItems,
        on: todoItems.categoryId.equalsExp(todoCategories.id),
      );
  @override
  Set<String> get readsFrom => const {'todo_items', 'todo_categories'};
}

class TodoItemWithCategoryNameViewData extends LegacyDataClass {
  final int id;
  final String? title;
  const TodoItemWithCategoryNameViewData({required this.id, this.title});
  factory TodoItemWithCategoryNameViewData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TodoItemWithCategoryNameViewData(
      id: serializer.fromJson<int>(json['id']),
      title: serializer.fromJson<String?>(json['title']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'title': serializer.toJson<String?>(title),
    };
  }

  TodoItemWithCategoryNameViewData copyWith({
    int? id,
    Value<String?> title = const Value.absent(),
  }) => TodoItemWithCategoryNameViewData(
    id: id ?? this.id,
    title: title.present ? title.value : this.title,
  );
  @override
  String toString() {
    return (StringBuffer('TodoItemWithCategoryNameViewData(')
          ..write('id: $id, ')
          ..write('title: $title')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, title);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TodoItemWithCategoryNameViewData &&
          other.id == this.id &&
          other.title == this.title);
}

class $TodoItemWithCategoryNameViewView extends TodoItemWithCategoryNameView
    with
        ResultSet<
          TodoItemWithCategoryNameViewData,
          $TodoItemWithCategoryNameViewView
        >
    implements
        GeneratedView<
          TodoItemWithCategoryNameViewData,
          $TodoItemWithCategoryNameViewView
        > {
  @override
  final String? alias;
  $TodoItemWithCategoryNameViewView([this.alias]);
  $TodoItemsTable get todoItems => $TodoItemsTable().withAlias('t0');
  $TodoCategoriesTable get todoCategories =>
      $TodoCategoriesTable().withAlias('t1');
  @override
  List<SchemaColumn> get columns => [id, title];
  @override
  String get entityName => 'customViewName';
  @override
  Null get sqlDefinition => null;
  @override
  $TodoItemWithCategoryNameViewView asSelfType() => this;

  @override
  TodoItemWithCategoryNameViewData? Function(RawRow) createMapperFromPositions(
    DriftDialect dialect,
    List<ColumnPosition> positions,
  ) {
    final pos$id = positions[0].index;
    final type$0 = dialect.intType;
    final pos$title = positions[1].index;
    final type$1 = dialect.textType;
    return (RawRow row) {
      // Not part of row if non-nullable column "id" is missing
      if (row[pos$id] == null) {
        return null;
      }
      return TodoItemWithCategoryNameViewData(
        id: type$0.dartValue(row[pos$id]!),
        title: type$1.nullableDartValue(row[pos$title]),
      );
    };
  }

  late final ViewColumn<int> id = ViewColumn<int>(
    name: 'id',
    sqlType: SqlType.int,
    expression: todoItems.id,
  )..owningResultSet = this;
  late final ViewColumn<String> title = ViewColumn<String>(
    name: 'title',
    sqlType: SqlType.text,
    expression:
        todoItems.title +
        const Literal('(') +
        todoCategories.name +
        const Literal(')'),
  )..owningResultSet = this;
  @override
  $TodoItemWithCategoryNameViewView withAlias(String alias) {
    return $TodoItemWithCategoryNameViewView(alias);
  }

  @override
  SelectStatement? get query =>
      (GeneratedView.defineStatementForView(
        todoItems,
      )..addColumns(columns)).innerJoin(
        todoCategories,
        on: todoCategories.id.equalsExp(todoItems.categoryId),
      );
  @override
  Set<String> get readsFrom => const {'todo_items', 'todo_categories'};
}

abstract base class _$Database extends GeneratedDatabase {
  _$Database(super.implementation);
  $TodoCategoriesTable get todoCategories => $TodoCategoriesTable();
  $TodoItemsTable get todoItems => $TodoItemsTable();
  $TodoCategoryItemCountView get todoCategoryItemCount =>
      $TodoCategoryItemCountView();
  $TodoItemWithCategoryNameViewView get customViewName =>
      $TodoItemWithCategoryNameViewView();
  Index get itemTitle => _$itemTitle;
  TableOrViewStatements<TodoCategory, $TodoCategoriesTable>
  get todoCategoriesQueries => this.todoCategories.statements(this);
  TableOrViewStatements<TodoItem, $TodoItemsTable> get todoItemsQueries =>
      this.todoItems.statements(this);
  TableOrViewStatements<TodoCategoryItemCountData, $TodoCategoryItemCountView>
  get todoCategoryItemCountQueries =>
      this.todoCategoryItemCount.statements(this);
  TableOrViewStatements<
    TodoItemWithCategoryNameViewData,
    $TodoItemWithCategoryNameViewView
  >
  get customViewNameQueries => this.customViewName.statements(this);
  @override
  Map<KnownSqlDialect, Object> get dialectOptions => {
    KnownSqlDialect.sqlite: const SqliteOptions(
      strictTablesByDefault: true,
      storeDateTimesAsText: true,
      useBinaryJsonRepresentation: true,
    ),
    KnownSqlDialect.postgres: const PostgresDialectOptions(useJsonb: true),
  };
  @override
  DatabaseSchema get schema => _$schema;
  static final _$itemTitle = Index(
    'item_title',
    CustomComponent(
      'CREATE INDEX item_title ON todo_items (title)',
      dialectSpecificSql: {},
    ),
  );
  static final DatabaseSchema _$schema = DatabaseSchema([
    $TodoCategoriesTable(),
    $TodoItemsTable(),
    $TodoCategoryItemCountView(),
    $TodoItemWithCategoryNameViewView(),
    _$itemTitle,
  ]);
}
