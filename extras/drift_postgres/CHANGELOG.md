## 2.0.0-alpha.1

- Upgrade to version 3 preview of drift. See the [upgrade guide](https://drift.simonbinder.eu/guides/upgrading/) for details.
- Remove deprecated `package:drift_postgres/postgres.dart` library. Use `package:drift_postgres/drift_postgres.dart` instead.

## 1.3.2

- Fix SQL injection for constants created with invalid `UuidValue`s.

## 1.3.1

- Add `toJson()` method to `PgDate` and `PgDateTime`.

## 1.3.0

- Add support for array types supported by the `postgres` package: booleans,
  integers, strings, floats and jsonb values.
- Add bindings to the postgres `now()` function.

## 1.2.3

- Fix binding `BigInt` variables.

## 1.2.2

- Fix parameter binding when NULL is provided.

## 1.2.1

- Fix `isOpen` so that it properly returns false after the underlying postgres
  connection has been closed.

## 1.2.0

- Drift's comparable expression operators are now available for expressions
  using postgres-specific `date` or `timestamp` types.

## 1.1.0

- Add `PgTypes.timestampWithTimezone`.

## 1.0.0

- __Breaking__: The interval type now expects `Interval` types from postgres
  instead of `Duration` objects.
- Migrate to the stable v3 version of the `postgres` package.

## 0.1.0

- Initial release of `drift_postgres`.
