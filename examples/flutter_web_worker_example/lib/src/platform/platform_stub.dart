import 'package:drift/drift.dart';

class PlatformInterface {
  static DriftConnection createDatabaseConnection(String databaseName) =>
      throw UnsupportedError(
          'Cannot create a client without dart:html or dart:io');
}
