import 'dart:io';
import 'package:sembast/sembast_io.dart';
import 'package:path_provider/path_provider.dart';

DatabaseFactory get databaseFactory => databaseFactoryIo;

Future<String> databasePath({String? storeId}) async {
  final dir = await getApplicationDocumentsDirectory();
  final name = storeId != null ? 'gestbureau_$storeId.db' : 'gestbureau.db';
  return '${dir.path}/$name';
}

/// Copie de sauvegarde d'un fichier de base avant toute opération
/// destructive. Retourne true si la sauvegarde a réussi.
Future<bool> backupDatabaseFile(String path, String backupPath) async {
  try {
    final file = File(path);
    if (await file.exists()) {
      await file.copy(backupPath);
      return true;
    }
  } catch (_) {}
  return false;
}

/// Chemins des fichiers de base locaux (fichier global + un fichier par
/// boutique). Sert à détecter les données orphelines à récupérer.
Future<List<String>> listDatabaseFiles() async {
  try {
    final dir = await getApplicationDocumentsDirectory();
    final out = <String>[];
    await for (final e in dir.list()) {
      if (e is! File) continue;
      final name = e.path.split('/').last;
      if (name.startsWith('gestbureau')) out.add(e.path);
    }
    return out;
  } catch (_) {
    return const [];
  }
}
