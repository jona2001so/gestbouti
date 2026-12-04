import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

/// Demande des autorisations runtime au téléphone (Bluetooth, notifications,
/// stockage, appareil photo, localisation). Sur le web, ne fait rien.
class PermissionService {
  /// Demande toutes les autorisations utiles au démarrage.
  static Future<void> requestAll() async {
    if (kIsWeb) return;
    final perms = <Permission>[
      Permission.bluetooth,
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.camera,
      Permission.notification,
      Permission.storage,
    ];
    for (final p in perms) {
      try {
        final status = await p.status;
        if (status.isDenied) {
          await p.request();
        }
      } catch (_) {
        // Permission non applicable à cette version d'Android : on ignore.
      }
    }
  }

  /// Garantit l'accès Bluetooth avant une connexion/impression/scannage.
  static Future<bool> ensureBluetooth() async {
    if (kIsWeb) return false;
    try {
      // Android 12+ : permissions runtime dédiées.
      final scan = await Permission.bluetoothScan.request();
      final connect = await Permission.bluetoothConnect.request();
      if (scan.isGranted && connect.isGranted) return true;

      // Android < 12 : permission Bluetooth classique.
      final bt = await Permission.bluetooth.request();
      return bt.isGranted;
    } catch (_) {
      return false;
    }
  }
}
