import 'package:sembast/sembast.dart';
import 'package:sembast/sembast_memory.dart';

DatabaseFactory get databaseFactory => databaseFactoryMemory;

Future<String> databasePath({String? storeId}) async {
  return storeId != null ? 'gestbureau_$storeId.db' : 'gestbureau.db';
}

Future<bool> backupDatabaseFile(String path, String backupPath) async => false;

Future<List<String>> listDatabaseFiles() async => [];
