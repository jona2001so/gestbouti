import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import '../data/database_service.dart';
import '../models/category.dart';
import '../models/client.dart';
import '../models/product.dart';
import '../models/stock_movement.dart';
import '../models/order.dart' as models;
import '../models/payment_record.dart';
import 'backend_service.dart';
import 'subscription_certificate.dart';

part 'firebase_sync.dart';

class SyncService {
  final DatabaseService _db;
  Timer? _autoPullTimer;
  bool _pullScheduled = false;
  bool _initialized = false;

  void _scheduleAutoPull() {
    if (_pullScheduled) return;
    _pullScheduled = true;
    _autoPullTimer?.cancel();
    _autoPullTimer = Timer(const Duration(seconds: 3), () async {
      _pullScheduled = false;
      if (_storeId.isEmpty) return;
      // Sync bidirectionnelle (et non un simple pull) : un pull écrasait les
      // modifications locales dont l'envoi venait d'échouer.
      await fullBidirectionalSync();
    });
  }

  String _storeId = '';
  String _storeName = '';
  String _adminLogin = '';
  String _adminPassword = '';
  String _email = '';
  String _displayId = '';

  String? _lastError;
  String? get lastError => _lastError;

  Future<void> Function()? onPullComplete;

  SyncService(this._db);

  Future<void> init() async {
    _initialized = true;
  }

  void setStoreId(String storeId) {
    if (storeId == _storeId) return;
    _storeId = storeId;
    _fb.auth.setStore(storeId);
    _fbFirstSyncDone = false;
    _fbPollTimer?.cancel();
    _fbPollTimer = null;
    if (storeId.isNotEmpty) {
      _fbPollTimer = Timer.periodic(_fbPollInterval, (_) => _pollFirebase());
    }
  }

  // ─── Firebase (officiel) + MySQL (secours) ────────────
  // * Mode normal : synchronisation avec Firebase ; MySQL (ce serveur) reçoit
  //   aussi les données en arrière-plan (envois immédiats + sync complète
  //   toutes les [_mysqlBackupInterval]) pour rester une copie à jour.
  // * Si Firebase échoue (quota, blocage, compte suspendu…) : bascule
  //   automatique sur MySQL pendant [_fbRetryDelay], puis nouvel essai.
  // * Interrupteur de secours : le serveur peut imposer « mysql » à toutes les
  //   applications (GET /api/sync-mode).

  late final _FirebaseEngine _fb = _FirebaseEngine(this);
  Timer? _fbPollTimer;
  static const _fbPollInterval = Duration(seconds: 30);
  static const _fbRetryDelay = Duration(minutes: 10);
  static const _mysqlBackupInterval = Duration(minutes: 5);
  static const _modeCheckInterval = Duration(minutes: 5);
  DateTime _fbDownUntil = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastMysqlSync = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _modeCheckedAt = DateTime.fromMillisecondsSinceEpoch(0);
  String _serverMode = 'firebase';
  bool _fbFirstSyncDone = false;
  String? _fbLastError;
  String _lastEngine = 'firebase';

  /// Moteur utilisé par la dernière synchronisation : « firebase » ou « mysql ».
  String get activeEngine => _lastEngine;
  String? get firebaseLastError => _fbLastError;

  Future<bool> _useFirebase() async {
    if (DateTime.now().isBefore(_fbDownUntil)) return false;
    if (DateTime.now().difference(_modeCheckedAt) > _modeCheckInterval) {
      _modeCheckedAt = DateTime.now();
      try {
        final m = await BackendService.syncMode();
        if (m != null) {
          _serverMode = m;
          await _db.setSetting('sync_mode', m);
        }
      } catch (_) {
        // Serveur injoignable : on garde le dernier mode connu.
        _serverMode = await _db.getSetting('sync_mode') ?? _serverMode;
      }
    }
    return _serverMode != 'mysql';
  }

  /// Contrôle léger (1 lecture) : relance une sync seulement si un autre
  /// appareil a écrit sur Firebase.
  Future<void> _pollFirebase() async {
    if (_storeId.isEmpty || _running != null) return;
    try {
      if (!await _useFirebase()) return;
      final rev = await _fb.remoteRev();
      await _fb.syncCert();
      final known = int.tryParse(await _db.getSetting(_fb._k('rev')) ?? '') ?? -1;
      if (rev != known) await fullBidirectionalSync();
    } catch (_) {}
  }

  void setStoreInfo({
    String? storeName,
    String? adminLogin,
    String? adminPassword,
    String? email,
    String? displayId,
  }) {
    if (storeName != null) _storeName = storeName;
    if (adminLogin != null) _adminLogin = adminLogin;
    if (adminPassword != null) _adminPassword = adminPassword;
    if (email != null) _email = email;
    if (displayId != null) _displayId = displayId;
  }

  bool get isAvailable => _initialized;

  /// Conversion robuste en int : gère null, num et chaînes.
  static int _toInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  // ─── Auto-registration ────────────────────────────────

  Future<bool> ensureStoreExistsOnline() async {
    if (!isAvailable || _storeId.isEmpty) return false;
    try {
      final existing = await BackendService.getOne('stores', _storeId);
      if (existing != null) return true;

      final storeData = <String, dynamic>{
        'id': _storeId,
        'name': _storeName.isNotEmpty ? _storeName : 'Boutique',
        'adminLogin': _adminLogin,
        'adminPassword': _adminPassword,
        'email': _email,
        'displayId': _displayId,
        'totalOrders': 0,
        'totalRevenue': 0,
        'lastActivityAt': DateTime.now().toIso8601String(),
        'createdAt': DateTime.now().toIso8601String(),
      };
      final created = await BackendService.create('stores', storeData);
      return created != null;
    } catch (_) {
      return false;
    }
  }

  // ─── Store Stats ───────────────────────────────────────

  Future<void> updateStoreOrderStats(double orderTotal) async {
    if (!isAvailable || _storeId.isEmpty) return;
    try {
      final store = await BackendService.getOne('stores', _storeId);
      if (store != null) {
        final currentOrders = _toInt(store['totalOrders']);
        final currentRevenue = (store['totalRevenue'] ?? 0).toDouble();
        await BackendService.update('stores', _storeId, {
          'totalOrders': currentOrders + 1,
          'totalRevenue': currentRevenue + orderTotal,
          'lastActivityAt': DateTime.now().toIso8601String(),
        });
      }
    } catch (_) {}
  }

  Future<void> cancelStoreOrderStats(double orderTotal) async {
    if (!isAvailable || _storeId.isEmpty) return;
    try {
      final store = await BackendService.getOne('stores', _storeId);
      if (store != null) {
        final currentOrders = _toInt(store['totalOrders']);
        final currentRevenue = (store['totalRevenue'] ?? 0).toDouble();
        await BackendService.update('stores', _storeId, {
          'totalOrders': (currentOrders - 1).clamp(0, 999999),
          'totalRevenue': (currentRevenue - orderTotal).clamp(0.0, 999999999.0),
          'lastActivityAt': DateTime.now().toIso8601String(),
        });
      }
    } catch (_) {}
  }

  // ─── Bidirectional Sync ───────────────────────────────

  /// Conservés pour compatibilité : ces points d'entrée faisaient un simple
  /// « pull » qui écrasait les modifications locales non encore envoyées
  /// (ex. faites hors ligne). Ils font désormais une sync bidirectionnelle.
  Future<void> pullFromFirestore() => fullBidirectionalSync();
  Future<void> pullFromBackend() => fullBidirectionalSync();

  Future<void>? _running;

  /// Les appels simultanés (connexion, minuteur, auto-pull, bouton) partagent
  /// la même exécution au lieu de se chevaucher.
  Future<void> fullBidirectionalSync() {
    if (!isAvailable || _storeId.isEmpty) return Future.value();
    return _running ??= _doFullSync().whenComplete(() => _running = null);
  }

  Future<void> _doFullSync() async {
    _lastError = null;
    var useFb = false;
    try {
      useFb = await _useFirebase();
    } catch (_) {}
    if (useFb) {
      try {
        final changed = await _fb.sync(force: !_fbFirstSyncDone);
        _fbFirstSyncDone = true;
        _fbLastError = null;
        _lastEngine = 'firebase';
        if (changed && onPullComplete != null) await onPullComplete!();
        // Copie de secours MySQL en arrière-plan (erreurs non bloquantes :
        // une panne du serveur ne doit pas signaler d'erreur de sync).
        if (DateTime.now().difference(_lastMysqlSync) > _mysqlBackupInterval) {
          await _mysqlSync(reportErrors: false);
        }
        return;
      } on FirebaseSyncException catch (e) {
        _fbLastError = e.toString();
        print('FIREBASE SYNC: $e');
        if (!e.isOffline) {
          // Firebase indisponible (quota, blocage…) : MySQL prend le relais.
          _fbDownUntil = DateTime.now().add(_fbRetryDelay);
        }
      } catch (e, st) {
        _fbLastError = '$e';
        print('FIREBASE SYNC ERROR: $e\n$st');
        _fbDownUntil = DateTime.now().add(_fbRetryDelay);
      }
    }
    _lastEngine = 'mysql';
    await _mysqlSync(reportErrors: true);
  }

  Future<void> _mysqlSync({required bool reportErrors}) async {
    final previousError = _lastError;
    try {
      await ensureStoreExistsOnline();
      final steps = <String, Future<void> Function()>{
        'deletes': _flushPendingDeletes,
        'categories': _bidirectionalCategories,
        'clients': _bidirectionalClients,
        'products': _bidirectionalProducts,
        'stock': _bidirectionalStockMovements,
        'orders': _bidirectionalOrders,
        'payment_records': _bidirectionalPaymentRecords,
        'settings': _bidirectionalSettings,
        'reports': _bidirectionalReports,
      };
      for (final entry in steps.entries) {
        try {
          await entry.value();
        } catch (e, st) {
          _lastError = '${entry.key}: $e\n${st.toString().split('\n').take(4).join('\n')}';
          print('SYNC ERROR ${entry.key}: $e');
          print('$st');
        }
      }
      BackendService.update('stores', _storeId, {
        'lastActivityAt': DateTime.now().toIso8601String(),
      }).catchError((_) => null);
      _lastMysqlSync = DateTime.now();
      if (onPullComplete != null) await onPullComplete!();
    } catch (e, st) {
      _lastError = e.toString();
      print('sync fatal: $e\n$st');
    }
    if (!reportErrors) _lastError = previousError;
  }

  // ─── Comparaison des dates ────────────────────────────
  // Le serveur stocke les dates à la seconde (DATETIME) : on compare à la
  // seconde, sinon les millisecondes locales font renvoyer les mêmes
  // enregistrements à chaque synchronisation.

  static int _sec(dynamic ms) => _toInt(ms) ~/ 1000;
  static bool _isNewer(dynamic a, dynamic b) =>
      _toInt(a) > 0 && _sec(a) > _sec(b);

  // ─── Suppressions ─────────────────────────────────────
  // * File des suppressions locales : une suppression faite hors ligne (ou
  //   dont l'envoi a échoué) est renvoyée à la prochaine sync, et l'élément
  //   n'est pas ré-importé depuis le serveur entre-temps.
  // * Ids « connus » (présents des deux côtés à la dernière sync) : un élément
  //   connu qui a disparu du serveur a été supprimé sur un autre appareil ; on
  //   le supprime localement au lieu de le renvoyer au serveur.

  String _pendingKey() => 'sync_pending_deletes_$_storeId';
  String _knownKey(String collection) => 'sync_known_${collection}_$_storeId';

  Future<List<Map<String, dynamic>>> _pendingDeletes() async {
    try {
      final raw = await _db.getSetting(_pendingKey());
      if (raw == null || raw.isEmpty) return [];
      return (jsonDecode(raw) as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _savePendingDeletes(List<Map<String, dynamic>> list) =>
      _db.setSetting(_pendingKey(), jsonEncode(list));

  Future<Set<int>> _pendingIds(String collection) async => {
    for (final p in await _pendingDeletes())
      if (p['c'] == collection) _toInt(p['id']),
  };

  Future<Set<int>> _knownIds(String collection) async {
    try {
      final raw = await _db.getSetting(_knownKey(collection));
      if (raw == null || raw.isEmpty) return {};
      return (jsonDecode(raw) as List).map(_toInt).where((i) => i > 0).toSet();
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveKnownIds(String collection, Set<int> ids) =>
      _db.setSetting(_knownKey(collection), jsonEncode(ids.toList()..sort()));

  static bool _isNotFound(Object e) => e.toString().contains('(404)');

  Future<void> _deleteRemote(String collection, int id) async {
    if (!isAvailable || _storeId.isEmpty || id <= 0) return;
    await _fb.enqueueDelete(collection, id);
    final list = await _pendingDeletes();
    list.removeWhere((p) => p['c'] == collection && _toInt(p['id']) == id);
    list.add({'c': collection, 'id': id});
    await _savePendingDeletes(list);
    try {
      await BackendService.delete(collection, id.toString());
      await _confirmDeleted(collection, id);
    } catch (e) {
      if (_isNotFound(e)) await _confirmDeleted(collection, id);
      // Sinon : reste dans la file, renvoyé à la prochaine sync.
    }
  }

  Future<void> _confirmDeleted(String collection, int id) async {
    final list = await _pendingDeletes();
    list.removeWhere((p) => p['c'] == collection && _toInt(p['id']) == id);
    await _savePendingDeletes(list);
    final known = await _knownIds(collection);
    known.remove(id);
    await _saveKnownIds(collection, known);
  }

  Future<void> _flushPendingDeletes() async {
    for (final p in await _pendingDeletes()) {
      final c = '${p['c']}';
      final id = _toInt(p['id']);
      try {
        await BackendService.delete(c, id.toString());
        await _confirmDeleted(c, id);
      } catch (e) {
        if (_isNotFound(e)) {
          await _confirmDeleted(c, id);
        } else {
          rethrow; // hors ligne : on réessaiera à la prochaine sync
        }
      }
    }
  }

  /// Sync bidirectionnelle avec gestion des suppressions (catégories, clients,
  /// produits : les seules collections supprimables dans l'app).
  Future<void> _bidirectionalWithDeletes({
    required String collection,
    required Map<int, Map<String, dynamic>> local,
    required Future<void> Function(int id, Map<String, dynamic> remote)
    importRemote,
    required Future<void> Function(int id) deleteLocal,
  }) async {
    List<Map<String, dynamic>> remoteList;
    try {
      remoteList = await BackendService.getList(collection);
    } catch (_) {
      return;
    }
    final remote = <int, Map<String, dynamic>>{};
    for (final r in remoteList) {
      final id = int.tryParse('${r['id']}');
      if (id != null && id > 0) remote[id] = r;
    }

    final pending = await _pendingIds(collection);
    final known = await _knownIds(collection);
    // Garde-fou : si le serveur renvoie une liste vide, ou s'il « manque » la
    // majorité des éléments connus, c'est probablement une anomalie (mauvaise
    // boutique, base restaurée...) et non des suppressions : on ne supprime rien.
    final missingKnown = known.where((id) => !remote.containsKey(id)).length;
    final detectDeletes =
        remote.isNotEmpty && !(missingKnown > 5 && missingKnown * 2 > known.length);

    final nowKnown = <int>{};
    for (final entry in local.entries) {
      final id = entry.key;
      final l = entry.value;
      final r = remote[id];
      if (r == null) {
        if (detectDeletes && known.contains(id)) {
          await deleteLocal(id); // supprimé sur un autre appareil
          continue;
        }
        await BackendService.create(collection, {
          ...l,
          'id': id,
          'store_id': _storeId,
        });
        nowKnown.add(id);
      } else {
        nowKnown.add(id);
        if (_isNewer(l['updatedAt'], r['updatedAt'])) {
          await BackendService.update(collection, id.toString(), l);
        } else if (_isNewer(r['updatedAt'], l['updatedAt'])) {
          await importRemote(id, r);
        }
      }
    }
    for (final entry in remote.entries) {
      if (local.containsKey(entry.key) || pending.contains(entry.key)) continue;
      await importRemote(entry.key, entry.value);
      nowKnown.add(entry.key);
    }
    await _saveKnownIds(collection, nowKnown);
  }

  // ─── Bidirectional: Categories ────────────────────────

  Future<void> _bidirectionalCategories() async => _bidirectionalWithDeletes(
    collection: 'categories',
    local: {
      for (final c in await _db.loadCategories())
        if (c.id != 0) c.id: _categoryToMap(c),
    },
    importRemote: _db.importCategory,
    deleteLocal: _db.deleteCategory,
  );

  Future<void> _bidirectionalClients() async => _bidirectionalWithDeletes(
    collection: 'clients',
    local: {
      for (final c in await _db.loadClients())
        if (c.id != 0) c.id: _clientToMap(c),
    },
    importRemote: _db.importClient,
    deleteLocal: _db.deleteClient,
  );

  Future<void> _bidirectionalProducts() async => _bidirectionalWithDeletes(
    collection: 'products',
    local: {
      for (final p in await _db.loadProducts())
        if (p.id != 0) p.id: _productToMap(p),
    },
    importRemote: _db.importProduct,
    deleteLocal: _db.deleteProduct,
  );

  // ─── Bidirectional: Stock Movements ───────────────────

  Future<void> _bidirectionalStockMovements() async {
    final localList = await _db.loadStockMovements();
    final localMap = <int, StockMovement>{};
    for (final m in localList) {
      if (m.id != null) localMap[m.id!] = m;
    }

    List<Map<String, dynamic>> remoteList;
    try {
      remoteList = await BackendService.getList('stock_movements');
    } catch (_) {
      return;
    }

    final remoteMap = <int, Map<String, dynamic>>{};
    for (final r in remoteList) {
      final id = int.tryParse('${r['id']}');
      if (id != null) remoteMap[id] = r;
    }

    for (final entry in localMap.entries) {
      final id = entry.key;
      final local = entry.value;
      if (!remoteMap.containsKey(id)) {
        final data = _movementToMap(local);
        data['id'] = id;
        data['store_id'] = _storeId;
        await BackendService.create('stock_movements', data);
      } else {
        final remote = remoteMap[id]!;
        final localUpdated = local.updatedAt?.millisecondsSinceEpoch ?? 0;
        final remoteUpdated = _toInt(remote['updatedAt']);
        if (_isNewer(localUpdated, remoteUpdated)) {
          await BackendService.update('stock_movements', id.toString(), _movementToMap(local));
        } else if (_isNewer(remoteUpdated, localUpdated)) {
          await _db.importStockMovement(id, remote);
        }
      }
    }

    for (final entry in remoteMap.entries) {
      if (!localMap.containsKey(entry.key)) {
        await _db.importStockMovement(entry.key, entry.value);
      }
    }
  }

  // ─── Bidirectional: Orders ────────────────────────────

  Future<void> _bidirectionalOrders() async {
    try {
      final localList = await _db.loadOrdersWithItems();
      final localMap = <int, models.Order>{};
      for (final o in localList) {
        if (o.id != 0) localMap[o.id] = o;
      }

      List<Map<String, dynamic>> remoteList;
      try {
        remoteList = await BackendService.getList('orders');
      } catch (_) {
        return;
      }

      List<Map<String, dynamic>> allRemoteItems = const [];
      try {
        allRemoteItems = await BackendService.getList('order_items');
      } catch (_) {}

      final remoteItemsByOrder = <int, List<Map<String, dynamic>>>{};
      for (final oi in allRemoteItems) {
        final oid = _toInt(oi['orderId'] ?? oi['order_id']);
        if (oid > 0) {
          (remoteItemsByOrder[oid] ??= []).add(oi);
        }
      }

      final remoteMap = <int, Map<String, dynamic>>{};
      for (final r in remoteList) {
        final id = int.tryParse('${r['id']}');
        if (id != null) remoteMap[id] = r;
      }

      Future<void> importItemsForOrder(int orderId) async {
        final items = remoteItemsByOrder[orderId];
        if (items == null) return;
        for (final orderItem in items) {
          final itemId = int.tryParse('${orderItem['id']}');
          if (itemId == null) continue;
          await _db.importOrderItem(itemId, orderId, orderItem);
        }
      }

      for (final entry in localMap.entries) {
        final id = entry.key;
        final local = entry.value;
        if (!remoteMap.containsKey(id)) {
          final orderData = _orderToMap(local);
          orderData['id'] = id;
          orderData['store_id'] = _storeId;
          final createdOrder = await BackendService.create('orders', orderData);
          if (createdOrder != null) {
            final orderId = createdOrder['id'] ?? id;
            for (final item in local.items) {
              final itemData = _orderItemToMap(item);
              if (item.id != 0) itemData['id'] = item.id;
              itemData['order_id'] = orderId;
              itemData['store_id'] = _storeId;
              await BackendService.create('order_items', itemData);
            }
          }
        } else {
          final remote = remoteMap[id]!;
          final localUpdated = local.updatedAt?.millisecondsSinceEpoch ?? 0;
          final remoteUpdated = _toInt(remote['updatedAt']);
          if (_isNewer(localUpdated, remoteUpdated)) {
            await BackendService.update('orders', id.toString(), _orderToMap(local));
          } else if (_isNewer(remoteUpdated, localUpdated)) {
            await _db.importOrder(id, remote);
            await importItemsForOrder(id);
          }
          // Si le serveur n'a pas encore les articles de cette commande alors
          // que le local les possède, on les pousse.
          if ((remoteItemsByOrder[id] == null || remoteItemsByOrder[id]!.isEmpty) &&
              local.items.isNotEmpty) {
            for (final item in local.items) {
              final itemData = _orderItemToMap(item);
              if (item.id != 0) itemData['id'] = item.id;
              itemData['order_id'] = id;
              itemData['store_id'] = _storeId;
              await BackendService.create('order_items', itemData);
            }
          }
        }
      }

      for (final entry in remoteMap.entries) {
        if (!localMap.containsKey(entry.key)) {
          await _db.importOrder(entry.key, entry.value);
          await importItemsForOrder(entry.key);
        }
      }
    } on Object catch (e, st) {
      print('BIDIR ORDERS ERROR: $e');
      print('$st');
      rethrow;
    }
  }

  // ─── Bidirectional: Payment Records ───────────────────

  Future<void> _bidirectionalPaymentRecords() async {
    final localList = await _db.loadPaymentRecords();
    final localMap = <int, PaymentRecord>{};
    for (final p in localList) {
      if (p.id != 0) localMap[p.id] = p;
    }

    List<Map<String, dynamic>> remoteList;
    try {
      remoteList = await BackendService.getList('payment_records');
    } catch (_) {
      return;
    }

    final remoteMap = <int, Map<String, dynamic>>{};
    for (final r in remoteList) {
      final id = int.tryParse('${r['id']}');
      if (id != null) remoteMap[id] = r;
    }

    for (final entry in localMap.entries) {
      final id = entry.key;
      final local = entry.value;
      if (!remoteMap.containsKey(id)) {
        try {
          await BackendService.create('payment_records', {
            'id': id,
            'store_id': _storeId,
            'orderId': local.orderId,
            'amount': local.amount,
            'type': local.type ?? 'sale',
            if (local.createdAt != null)
              'createdAt': local.createdAt!.millisecondsSinceEpoch,
          });
        } catch (_) {}
      }
    }

    for (final entry in remoteMap.entries) {
      if (!localMap.containsKey(entry.key)) {
        try {
          await _db.importPaymentRecord(entry.key, entry.value);
        } catch (_) {}
      }
    }
  }

  // ─── Bidirectional: Settings ──────────────────────────

  Future<void> _bidirectionalSettings() async {
    final companyName = await _db.getSetting('companyName');
    final isDarkMode = await _db.getSetting('isDarkMode');
    final logoBase64 = await _db.getSetting('logoBase64');
    final localSettings = <String, dynamic>{};
    if (companyName != null) localSettings['companyName'] = companyName;
    if (isDarkMode != null) localSettings['isDarkMode'] = isDarkMode == 'true';
    if (logoBase64 != null) localSettings['logoBase64'] = logoBase64;

    Map<String, dynamic>? remoteSettings;
    try {
      remoteSettings = await BackendService.getSettings();
    } catch (_) {}

    if (remoteSettings != null && remoteSettings.isNotEmpty) {
      final remoteUpdated = _toInt(remoteSettings['updatedAt']);
      final localKeys = localSettings.keys.toList();
      bool remoteIsNewer = remoteUpdated > 0;
      for (final key in localKeys) {
        if (remoteSettings[key] != null && remoteSettings[key].toString() != localSettings[key].toString()) {
          final localTs = int.tryParse(await _db.getSetting('${key}_updatedAt') ?? '0') ?? 0;
          if (localTs > remoteUpdated) {
            remoteIsNewer = false;
            break;
          }
        }
      }

      if (remoteIsNewer) {
        await _db.importSettings(remoteSettings);
      } else if (localSettings.isNotEmpty) {
        localSettings['storeId'] = _storeId;
        await BackendService.upsertSettings(localSettings);
      }
    } else if (localSettings.isNotEmpty) {
      localSettings['storeId'] = _storeId;
      await BackendService.upsertSettings(localSettings);
    }
  }

  // ─── Bidirectional: Reports ───────────────────────────

  bool _isValidReportKey(String key) {
    return key.startsWith('daily_') ||
        key.startsWith('weekly_') ||
        key.startsWith('monthly_') ||
        key.startsWith('yearly_');
  }

  Map<String, dynamic> _encodeReportPayload(
    String key,
    Map<String, dynamic> content,
  ) {
    final clean = <String, dynamic>{
      for (final e in content.entries)
        if (e.value != null &&
            e.key != 'key' &&
            e.key != 'id' &&
            e.key != 'store_id' &&
            e.key != 'storeId' &&
            e.key != 'reportKey' &&
            e.key != 'report_key' &&
            e.key != 'data')
          e.key: e.value,
    };
    return <String, dynamic>{
      'id': key,
      'store_id': _storeId,
      'reportKey': key,
      'data': jsonEncode(clean),
    };
  }

  Map<String, dynamic> _decodeReport(Map<String, dynamic> remote) {
    final out = <String, dynamic>{};
    final raw = remote['data'];
    if (raw is String && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) out.addAll(decoded);
      } catch (_) {}
    } else if (raw is Map) {
      out.addAll(Map<String, dynamic>.from(raw));
    }
    for (final e in remote.entries) {
      if (e.key != 'data' && e.value != null) {
        out.putIfAbsent(e.key, () => e.value);
      }
    }
    final k =
        (remote['reportKey'] ?? remote['report_key'] ?? remote['key'] ?? '')
            .toString();
    if (k.isNotEmpty) out['key'] = k;
    return out;
  }

  Future<void> _bidirectionalReports() async {
    final localRecords = await _db.listReports('');
    final localMap = <String, Map<String, dynamic>>{};
    for (final r in localRecords) {
      final key =
          (r['reportKey'] ?? r['report_key'] ?? r['key'] ?? '').toString();
      if (_isValidReportKey(key)) localMap[key] = r;
    }

    List<Map<String, dynamic>> remoteList;
    try {
      remoteList = await BackendService.getList('reports');
    } catch (_) {
      return;
    }

    final remoteMap = <String, Map<String, dynamic>>{};
    for (final r in remoteList) {
      final key =
          (r['reportKey'] ?? r['report_key'] ?? r['key'] ?? '').toString();
      if (_isValidReportKey(key)) remoteMap[key] = r;
    }

    for (final entry in localMap.entries) {
      final key = entry.key;
      final local = entry.value;
      if (!remoteMap.containsKey(key)) {
        await BackendService.create(
          'reports',
          _encodeReportPayload(key, local),
        );
      } else {
        final remote = remoteMap[key]!;
        final localUpdated = _toInt(local['updatedAt']);
        final remoteUpdated = _toInt(remote['updatedAt']);
        if (_isNewer(localUpdated, remoteUpdated)) {
          await BackendService.update(
            'reports',
            (remote['id'] ?? key).toString(),
            _encodeReportPayload(key, local),
          );
        } else if (_isNewer(remoteUpdated, localUpdated)) {
          await _db.importReport(key, _decodeReport(remote));
        }
      }
    }

    for (final entry in remoteMap.entries) {
      if (!localMap.containsKey(entry.key)) {
        await _db.importReport(entry.key, _decodeReport(entry.value));
      }
    }
  }

  // ─── Individual sync methods ──────────────────────────

  Future<void> syncCategory(Category category) async {
    if (!isAvailable) return;
    try {
      final data = _categoryToMap(category);
      if (category.id != 0) data['id'] = category.id;
      data['store_id'] = _storeId;
      await BackendService.create('categories', data);
    } catch (_) {}
    _scheduleAutoPull();
  }

  Future<void> deleteCategory(int id) async {
    await _deleteRemote('categories', id);
    _scheduleAutoPull();
  }

  Future<void> syncClient(Client client) async {
    if (!isAvailable) return;
    try {
      final data = _clientToMap(client);
      if (client.id != 0) data['id'] = client.id;
      data['store_id'] = _storeId;
      await BackendService.create('clients', data);
    } catch (_) {}
    _scheduleAutoPull();
  }

  Future<void> deleteClient(int id) async {
    await _deleteRemote('clients', id);
    _scheduleAutoPull();
  }

  Future<void> syncProduct(Product product) async {
    if (!isAvailable) return;
    try {
      final data = _productToMap(product);
      if (product.id != 0) data['id'] = product.id;
      data['store_id'] = _storeId;
      await BackendService.create('products', data);
    } catch (_) {}
    _scheduleAutoPull();
  }

  Future<void> deleteProduct(int id) async {
    await _deleteRemote('products', id);
    _scheduleAutoPull();
  }

  Future<void> syncStockMovement(StockMovement movement) async {
    if (!isAvailable) return;
    try {
      final data = _movementToMap(movement);
      if (movement.id != 0) data['id'] = movement.id;
      data['store_id'] = _storeId;
      await BackendService.create('stock_movements', data);
    } catch (_) {}
    _scheduleAutoPull();
  }

  Future<void> syncOrder(models.Order order) async {
    if (!isAvailable) return;
    try {
      final orderData = _orderToMap(order);
      if (order.id != 0) orderData['id'] = order.id;
      orderData['store_id'] = _storeId;
      final createdOrder = await BackendService.create('orders', orderData);
      if (createdOrder != null) {
        final orderId = createdOrder['id'] ?? order.id;
        for (final item in order.items) {
          final itemData = _orderItemToMap(item);
          if (item.id != 0) itemData['id'] = item.id;
          itemData['order_id'] = orderId;
          itemData['store_id'] = _storeId;
          await BackendService.create('order_items', itemData);
        }
      }
    } catch (_) {}
    _scheduleAutoPull();
  }

  Future<void> updateOrderStatus(int orderId, int statusIndex) async {
    if (!isAvailable) return;
    try {
      await BackendService.update('orders', orderId.toString(), {
        'status': statusIndex,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (_) {}
  }

  Future<void> syncSettings(Map<String, dynamic> settings) async {
    if (!isAvailable) return;
    try {
      settings['storeId'] = _storeId;
      await BackendService.upsertSettings(settings);
    } catch (_) {}
    _scheduleAutoPull();
  }

  Future<void> syncPaymentRecord(PaymentRecord record) async {
    if (!isAvailable) return;
    try {
      await BackendService.create('payment_records', {
        if (record.id != 0) 'id': record.id,
        'store_id': _storeId,
        'orderId': record.orderId,
        'amount': record.amount,
        'type': record.type ?? 'sale',
        if (record.createdAt != null)
          'createdAt': record.createdAt!.millisecondsSinceEpoch,
      });
    } catch (_) {}
    _scheduleAutoPull();
  }

  void syncReport(String key, Map<String, dynamic> data) {
    if (!isAvailable || !_isValidReportKey(key)) return;
    BackendService.create('reports', _encodeReportPayload(key, data))
        .catchError((_) => null);
    _scheduleAutoPull();
  }

  // ─── Mappers ──────────────────────────────────────────

  Map<String, dynamic> _categoryToMap(Category c) => {
    'name': c.name,
    if (c.description != null) 'description': c.description,
    'color': c.color,
    'icon': c.icon,
    if (c.createdAt != null) 'createdAt': c.createdAt!.millisecondsSinceEpoch,
    if (c.updatedAt != null) 'updatedAt': c.updatedAt!.millisecondsSinceEpoch,
  };

  Map<String, dynamic> _clientToMap(Client c) => {
    'name': c.name,
    if (c.phone != null) 'phone': c.phone,
    if (c.email != null) 'email': c.email,
    if (c.address != null) 'address': c.address,
    'balance': c.balance,
    if (c.createdAt != null) 'createdAt': c.createdAt!.millisecondsSinceEpoch,
    if (c.updatedAt != null) 'updatedAt': c.updatedAt!.millisecondsSinceEpoch,
  };

  Map<String, dynamic> _productToMap(Product p) => {
    'name': p.name,
    if (p.description != null) 'description': p.description,
    if (p.barcode != null) 'barcode': p.barcode,
    'price': p.price,
    if (p.costPrice != null) 'costPrice': p.costPrice,
    if (p.categoryId != null) 'categoryId': p.categoryId,
    'stockQuantity': p.stockQuantity,
    'detailStock': p.detailStock,
    if (p.minStock != null) 'minStock': p.minStock,
    if (p.imagePath != null) 'imagePath': p.imagePath,
    'isActive': p.isActive,
    if (p.createdAt != null) 'createdAt': p.createdAt!.millisecondsSinceEpoch,
    if (p.updatedAt != null) 'updatedAt': p.updatedAt!.millisecondsSinceEpoch,
    if (p.discountTiers.isNotEmpty) 'discountTiers': p.discountTiersJson,
    if (p.packageTiers.isNotEmpty) 'packageTiers': p.packageTiersJson,
    if (p.manualDiscountMax != null) 'manualDiscountMax': p.manualDiscountMax,
    if (p.fixedDiscount != null) 'fixedDiscount': p.fixedDiscount,
    if (p.packagesCount != null) 'packagesCount': p.packagesCount,
  };

  Map<String, dynamic> _movementToMap(StockMovement m) => {
    'productId': m.productId,
    'type': m.type.index,
    'quantity': m.quantity,
    'previousStock': m.previousStock,
    'newStock': m.newStock,
    if (m.reason != null) 'reason': m.reason,
    if (m.reference != null) 'reference': m.reference,
    if (m.createdAt != null) 'createdAt': m.createdAt!.millisecondsSinceEpoch,
    if (m.updatedAt != null) 'updatedAt': m.updatedAt!.millisecondsSinceEpoch,
    if (m.userId != null) 'userId': m.userId,
  };

  Map<String, dynamic> _orderToMap(models.Order o) => {
    'orderNumber': o.orderNumber,
    'status': o.status.index,
    'subtotal': o.subtotal,
    'tax': o.tax,
    'discount': o.discount,
    'total': o.total,
    'totalProfit': o.totalProfit,
    if (o.paymentMethod != null) 'paymentMethod': o.paymentMethod,
    if (o.customerName != null) 'customerName': o.customerName,
    if (o.customerId != null) 'customerId': o.customerId,
    if (o.sellerName != null) 'sellerName': o.sellerName,
    'paymentStatus': o.paymentStatus.index,
    'amountPaid': o.amountPaid,
    if (o.createdAt != null) 'createdAt': o.createdAt!.millisecondsSinceEpoch,
    if (o.updatedAt != null) 'updatedAt': o.updatedAt!.millisecondsSinceEpoch,
  };

  Map<String, dynamic> _orderItemToMap(models.OrderItem i) => {
    'orderId': i.orderId,
    'productId': i.productId,
    'productName': i.productName,
    'quantity': i.quantity,
    'unitPrice': i.unitPrice,
    'totalPrice': i.totalPrice,
    if (i.costPrice != null) 'costPrice': i.costPrice,
    'sellByPackage': i.sellByPackage,
  };
}
