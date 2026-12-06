part of 'sync_service.dart';

// ═══════════════════════════════════════════════════════════════════════════
// Synchronisation Firebase (Cloud Firestore, API REST)
// ═══════════════════════════════════════════════════════════════════════════
//
// * Chaque boutique a son espace : stores/{storeId}/{collection}/{id}.
// * Mêmes identifiants que la base locale et que MySQL : un élément n'existe
//   qu'une fois (pas de doublon), une mise à jour remplace le document.
// * « La modification la plus récente gagne » (champ updatedAt).
// * Suppression = document marqué _deleted (transmise aux autres appareils).
// * stores/{storeId}/_meta/state.rev augmente à chaque écriture : les appareils
//   ne relisent les données que si ce compteur a changé (1 lecture par contrôle).
// * API REST (pas de SDK natif) : fonctionne à l'identique sur Android, iPhone
//   et web, et ne demande aucune configuration native.

class FirebaseConfig {
  static const projectId = 'gest-boutique-4991c';
  static const apiKey = 'AIzaSyA175QAWOAyqb_Kk5NwC5YW3H8HhZ7AAN4';
  static const _docs =
      'https://firestore.googleapis.com/v1/projects/$projectId/databases/(default)/documents';
}

/// Erreur Firebase. status 0 = pas de réseau ; -1 = pas de jeton (serveur
/// injoignable et aucun jeton enregistré) ; sinon code HTTP.
class FirebaseSyncException implements Exception {
  final int status;
  final String message;
  FirebaseSyncException(this.status, this.message);

  /// Problème de réseau local (ni Firebase ni MySQL ne répondront).
  bool get isOffline => status == 0;

  @override
  String toString() => 'Firebase ($status): $message';
}

class _FbAuth {
  final DatabaseService _db;
  final http.Client _http;
  String _storeId = '';
  String? _idToken;
  String? _refresh;
  DateTime _expiresAt = DateTime.fromMillisecondsSinceEpoch(0);

  _FbAuth(this._db, this._http);

  String get _refreshKey => 'fb_refresh_$_storeId';

  void setStore(String storeId) {
    if (storeId == _storeId) return;
    _storeId = storeId;
    _idToken = null;
    _refresh = null;
    _expiresAt = DateTime.fromMillisecondsSinceEpoch(0);
  }

  void invalidate() => _idToken = null;

  Future<String> idToken() async {
    if (_idToken != null &&
        DateTime.now().isBefore(_expiresAt.subtract(const Duration(minutes: 2)))) {
      return _idToken!;
    }
    // 1) Jeton de rafraîchissement enregistré : fonctionne même si le serveur
    //    VPS est en panne.
    _refresh ??= await _db.getSetting(_refreshKey);
    if (_refresh != null && _refresh!.isNotEmpty) {
      try {
        final res = await _post(
          Uri.parse('https://securetoken.googleapis.com/v1/token?key=${FirebaseConfig.apiKey}'),
          {'grant_type': 'refresh_token', 'refresh_token': _refresh},
        );
        await _store(res['id_token'], res['refresh_token'], res['expires_in']);
        return _idToken!;
      } on FirebaseSyncException catch (e) {
        if (e.isOffline) rethrow;
        _refresh = null;
        await _db.setSetting(_refreshKey, '');
      }
    }
    // 2) Nouveau jeton délivré par le serveur (vérifie le compte de la boutique).
    String? custom;
    try {
      custom = await BackendService.firebaseCustomToken();
    } catch (e) {
      throw FirebaseSyncException(-1, 'jeton indisponible : $e');
    }
    if (custom == null) throw FirebaseSyncException(-1, 'Firebase non configuré');
    final res = await _post(
      Uri.parse(
          'https://identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=${FirebaseConfig.apiKey}'),
      {'token': custom, 'returnSecureToken': true},
    );
    await _store(res['idToken'], res['refreshToken'], res['expiresIn']);
    return _idToken!;
  }

  Future<void> _store(dynamic id, dynamic refresh, dynamic expiresIn) async {
    _idToken = '$id';
    _refresh = '$refresh';
    final secs = int.tryParse('$expiresIn') ?? 3600;
    _expiresAt = DateTime.now().add(Duration(seconds: secs));
    await _db.setSetting(_refreshKey, _refresh!);
  }

  Future<Map<String, dynamic>> _post(Uri uri, Map<String, dynamic> body) async {
    http.Response r;
    try {
      r = await _http
          .post(uri, headers: {'Content-Type': 'application/json'}, body: jsonEncode(body))
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      throw FirebaseSyncException(0, '$e');
    }
    if (r.statusCode != 200) {
      throw FirebaseSyncException(r.statusCode, r.body);
    }
    return jsonDecode(r.body) as Map<String, dynamic>;
  }
}

class _FbCol {
  final String name;
  final bool deletable; // supprimable dans l'app
  final bool hasUpdatedAt; // comparaison « le plus récent gagne »
  const _FbCol(this.name, {this.deletable = false, this.hasUpdatedAt = true});
}

class _FirebaseEngine {
  final SyncService s;
  final http.Client _http = http.Client();
  late final _FbAuth auth = _FbAuth(s._db, _http);

  _FirebaseEngine(this.s);

  static const cols = <_FbCol>[
    _FbCol('categories', deletable: true),
    _FbCol('clients', deletable: true),
    _FbCol('products', deletable: true),
    _FbCol('stock_movements'),
    _FbCol('orders'),
    _FbCol('payment_records', hasUpdatedAt: false),
    _FbCol('reports'),
    _FbCol('settings'),
  ];

  String get _sid => s._storeId;
  String get _storePath => 'stores/$_sid';
  String get _metaName =>
      'projects/${FirebaseConfig.projectId}/databases/(default)/documents/$_storePath/_meta/state';

  // ─── Réglages locaux de suivi ─────────────────────────
  String _k(String what, [String col = '']) => 'fb_${what}_${col}_$_sid';

  Future<Map<String, String>> _getMap(String key) async {
    try {
      final raw = await s._db.getSetting(key);
      if (raw == null || raw.isEmpty) return {};
      return Map<String, String>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  Future<void> _setMap(String key, Map<String, String> m) =>
      s._db.setSetting(key, jsonEncode(m));

  static String _hash(Map<String, dynamic> m) {
    final keys = m.keys.toList()..sort();
    final canon = jsonEncode([for (final k in keys) [k, m[k]]]);
    return md5.convert(utf8.encode(canon)).toString().substring(0, 16);
  }

  // ─── Requêtes ─────────────────────────────────────────
  Future<dynamic> _req(String method, String url, {Object? body, bool retried = false}) async {
    final token = await auth.idToken();
    final headers = {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
    http.Response r;
    try {
      final uri = Uri.parse(url);
      final f = method == 'GET'
          ? _http.get(uri, headers: headers)
          : _http.post(uri, headers: headers, body: jsonEncode(body));
      r = await f.timeout(const Duration(seconds: 30));
    } catch (e) {
      throw FirebaseSyncException(0, '$e');
    }
    if (r.statusCode == 401 && !retried) {
      auth.invalidate();
      return _req(method, url, body: body, retried: true);
    }
    if (r.statusCode == 404 && method == 'GET') return null;
    if (r.statusCode != 200) throw FirebaseSyncException(r.statusCode, r.body);
    return jsonDecode(r.body);
  }

  // ─── Encodage des valeurs Firestore ───────────────────
  static Map<String, dynamic> _enc(dynamic v) {
    if (v == null) return {'nullValue': null};
    if (v is bool) return {'booleanValue': v};
    if (v is int) return {'integerValue': '$v'};
    if (v is double) {
      if (v.isFinite && v == v.roundToDouble() && v.abs() < 9e15) {
        return {'doubleValue': v};
      }
      return v.isFinite ? {'doubleValue': v} : {'nullValue': null};
    }
    if (v is num) return {'doubleValue': v.toDouble()};
    if (v is String) return {'stringValue': v};
    if (v is DateTime) return {'integerValue': '${v.millisecondsSinceEpoch}'};
    if (v is List) {
      return {
        'arrayValue': v.isEmpty ? {} : {'values': [for (final e in v) _enc(e)]}
      };
    }
    if (v is Map) {
      return {
        'mapValue': {
          'fields': {for (final e in v.entries) '${e.key}': _enc(e.value)}
        }
      };
    }
    return {'stringValue': '$v'};
  }

  static dynamic _dec(Map<String, dynamic> v) {
    if (v.containsKey('nullValue')) return null;
    if (v.containsKey('booleanValue')) return v['booleanValue'] == true;
    if (v.containsKey('integerValue')) return int.tryParse('${v['integerValue']}') ?? 0;
    if (v.containsKey('doubleValue')) return (v['doubleValue'] as num).toDouble();
    if (v.containsKey('stringValue')) return v['stringValue'];
    if (v.containsKey('timestampValue')) return v['timestampValue'];
    if (v.containsKey('arrayValue')) {
      final vals = (v['arrayValue']['values'] as List?) ?? const [];
      return [for (final e in vals) _dec(Map<String, dynamic>.from(e as Map))];
    }
    if (v.containsKey('mapValue')) return _fields(v['mapValue']['fields']);
    return null;
  }

  static Map<String, dynamic> _fields(dynamic f) => {
        if (f is Map)
          for (final e in f.entries)
            '${e.key}': _dec(Map<String, dynamic>.from(e.value as Map)),
      };

  // ─── Données locales, au format commun (identique à MySQL) ─────────
  Future<Map<String, Map<String, dynamic>>> _local(String col) async {
    switch (col) {
      case 'categories':
        return {
          for (final c in await s._db.loadCategories())
            if (c.id != 0) '${c.id}': s._categoryToMap(c)
        };
      case 'clients':
        return {
          for (final c in await s._db.loadClients())
            if (c.id != 0) '${c.id}': s._clientToMap(c)
        };
      case 'products':
        return {
          for (final p in await s._db.loadProducts())
            if (p.id != 0) '${p.id}': s._productToMap(p)
        };
      case 'stock_movements':
        return {
          for (final m in await s._db.loadStockMovements())
            if (m.id != null && m.id != 0) '${m.id}': s._movementToMap(m)
        };
      case 'orders':
        return {
          for (final o in await s._db.loadOrdersWithItems())
            if (o.id != 0)
              '${o.id}': {
                ...s._orderToMap(o),
                'items': [
                  for (final i in o.items) {...s._orderItemToMap(i), 'id': i.id}
                ],
              }
        };
      case 'payment_records':
        return {
          for (final p in await s._db.loadPaymentRecords())
            if (p.id != 0)
              '${p.id}': {
                'orderId': p.orderId,
                'amount': p.amount,
                'type': p.type ?? 'sale',
                if (p.createdAt != null) 'createdAt': p.createdAt!.millisecondsSinceEpoch,
              }
        };
      case 'reports':
        final out = <String, Map<String, dynamic>>{};
        for (final r in await s._db.listReports('')) {
          final key = (r['reportKey'] ?? r['report_key'] ?? r['key'] ?? '').toString();
          if (!s._isValidReportKey(key)) continue;
          final p = s._encodeReportPayload(key, r);
          out[key] = {
            'reportKey': key,
            'data': p['data'],
            'updatedAt': SyncService._toInt(r['updatedAt']),
          };
        }
        return out;
      case 'settings':
        final m = <String, dynamic>{};
        var ts = 0;
        for (final key in const ['companyName', 'isDarkMode', 'logoBase64']) {
          final v = await s._db.getSetting(key);
          if (v == null) continue;
          // Un document Firestore est limité à 1 Mio : logo trop gros ignoré.
          if (key == 'logoBase64' && v.length > 700000) continue;
          m[key] = key == 'isDarkMode' ? v == 'true' : v;
          ts = max(ts, int.tryParse(await s._db.getSetting('${key}_updatedAt') ?? '') ?? 0);
        }
        if (m.isEmpty) return {};
        m['updatedAt'] = ts;
        return {'main': m};
    }
    return {};
  }

  Future<void> _import(String col, String id, Map<String, dynamic> r) async {
    final data = Map<String, dynamic>.from(r)
      ..remove('_ts')
      ..remove('_deleted');
    final intId = int.tryParse(id) ?? 0;
    switch (col) {
      case 'categories':
        return s._db.importCategory(intId, data);
      case 'clients':
        return s._db.importClient(intId, data);
      case 'products':
        return s._db.importProduct(intId, data);
      case 'stock_movements':
        return s._db.importStockMovement(intId, data);
      case 'orders':
        final items = (data.remove('items') as List?) ?? const [];
        await s._db.importOrder(intId, data);
        for (final it in items) {
          if (it is! Map) continue;
          final item = Map<String, dynamic>.from(it);
          final itemId = SyncService._toInt(item['id']);
          if (itemId > 0) await s._db.importOrderItem(itemId, intId, item);
        }
        return;
      case 'payment_records':
        return s._db.importPaymentRecord(intId, data);
      case 'reports':
        return s._db.importReport(id, s._decodeReport(data));
      case 'settings':
        return s._db.importSettings(data);
    }
  }

  Future<void> _deleteLocal(String col, String id) async {
    final intId = int.tryParse(id) ?? 0;
    if (intId <= 0) return;
    switch (col) {
      case 'categories':
        return s._db.deleteCategory(intId);
      case 'clients':
        return s._db.deleteClient(intId);
      case 'products':
        return s._db.deleteProduct(intId);
    }
  }

  /// Clé « naturelle » : sert à ne pas importer une 2e copie d'un élément
  /// déjà présent localement sous un autre identifiant (anciens doublons).
  static String? _naturalKey(String col, Map<String, dynamic> m) {
    switch (col) {
      case 'orders':
        final n = '${m['orderNumber'] ?? ''}';
        return n.isEmpty ? null : n;
      case 'categories':
      case 'clients':
      case 'products':
        final c = SyncService._toInt(m['createdAt']);
        final name = '${m['name'] ?? ''}'.trim().toLowerCase();
        return (c == 0 || name.isEmpty) ? null : '$name|${c ~/ 1000}';
    }
    return null;
  }

  // ─── Compteur de révision ─────────────────────────────
  String? _remoteCert;

  Future<int> remoteRev() async {
    final doc = await _req('GET', '${FirebaseConfig._docs}/$_storePath/_meta/state');
    if (doc == null) {
      _remoteCert = null;
      return 0;
    }
    final f = _fields(doc['fields']);
    _remoteCert = f['cert'] is String ? f['cert'] as String : null;
    return SyncService._toInt(f['rev']);
  }

  // ─── Certificat d'abonnement (signé par le serveur) ───
  // Rangé dans _meta/state (déjà lu à chaque contrôle : aucune lecture en
  // plus). Le plus récent gagne ; écriture seulement si les droits changent
  // (ou une fois par jour), pour rester dans le quota gratuit.
  Future<void> syncCert() async {
    try {
      final key = SubscriptionCertificate.settingKey(_sid);
      final local = await SubscriptionCertificate.verify(await s._db.getSetting(key), _sid);
      final remote = await SubscriptionCertificate.verify(_remoteCert, _sid);
      if (remote != null && (local == null || remote.issuedAt.isAfter(local.issuedAt))) {
        await s._db.setSetting(key, remote.raw);
        return;
      }
      if (local == null) return;
      final stale = remote == null ||
          !local.sameRights(remote) ||
          local.issuedAt.difference(remote.issuedAt) > const Duration(hours: 24);
      if (!stale || (remote != null && !local.issuedAt.isAfter(remote.issuedAt))) return;
      await _req('POST', '${FirebaseConfig._docs}:commit', body: {
        'writes': [
          {
            'update': {
              'name': _metaName,
              'fields': {'cert': _enc(local.raw)},
            },
            'updateMask': {
              'fieldPaths': ['cert']
            },
          }
        ]
      });
      _remoteCert = local.raw;
    } catch (e) {
      print('FIREBASE CERT: $e');
    }
  }

  // ─── Synchronisation complète ─────────────────────────
  /// Retourne true si des données locales ont changé (import/suppression).
  Future<bool> sync({bool force = false}) async {
    if (_sid.isEmpty) return false;
    auth.setStore(_sid);
    var changed = false;

    final rev = await remoteRev();
    await syncCert();
    final lastRev = int.tryParse(await s._db.getSetting(_k('rev')) ?? '') ?? -1;
    if (force || rev != lastRev) {
      for (final c in cols) {
        if (await _pull(c)) changed = true;
      }
      await s._db.setSetting(_k('rev'), '$rev');
    }

    await _flushDeletes();
    await _push(rev);
    return changed;
  }

  Future<bool> _pull(_FbCol col) async {
    final cursorKey = _k('cursor', col.name);
    var cursor = await _getMap(cursorKey);
    final local = await _local(col.name);
    final pushedKey = _k('pushed', col.name);
    final pushed = await _getMap(pushedKey);
    final pending = await _pendingIds(col.name);
    final localByNatural = <String, String>{
      for (final e in local.entries)
        if (_naturalKey(col.name, e.value) != null) _naturalKey(col.name, e.value)!: e.key
    };
    final imported = <String>{};
    var changed = false;

    while (true) {
      final query = <String, dynamic>{
        'from': [
          {'collectionId': col.name}
        ],
        'orderBy': [
          {'field': {'fieldPath': '_ts'}, 'direction': 'ASCENDING'},
          {'field': {'fieldPath': '__name__'}, 'direction': 'ASCENDING'},
        ],
        'limit': 300,
        if (cursor['ts'] != null && cursor['name'] != null)
          'startAt': {
            'values': [
              {'timestampValue': cursor['ts']},
              {'referenceValue': cursor['name']},
            ],
            'before': false,
          },
      };
      final res = await _req('POST', '${FirebaseConfig._docs}/$_storePath:runQuery',
          body: {'structuredQuery': query});
      final docs = [
        for (final e in (res as List))
          if (e is Map && e['document'] != null) e['document'] as Map
      ];
      for (final d in docs) {
        final name = '${d['name']}';
        final id = name.substring(name.lastIndexOf('/') + 1);
        final r = _fields(d['fields']);
        cursor = {'ts': '${r['_ts']}', 'name': name};
        final l = local[id];

        if (r['_deleted'] == true) {
          if (col.deletable &&
              l != null &&
              !SyncService._isNewer(l['updatedAt'], r['updatedAt'])) {
            await _deleteLocal(col.name, id);
            local.remove(id);
            pushed.remove(id);
            changed = true;
          }
          continue;
        }
        if (pending.contains(id)) continue; // supprimé ici, en attente d'envoi

        if (l == null) {
          final nk = _naturalKey(col.name, r);
          if (nk != null && localByNatural[nk] != null && localByNatural[nk] != id) {
            continue; // déjà présent sous un autre identifiant : pas de doublon
          }
          await _import(col.name, id, r);
          imported.add(id);
        } else if (col.hasUpdatedAt && SyncService._isNewer(r['updatedAt'], l['updatedAt'])) {
          await _import(col.name, id, r);
          imported.add(id);
        } else if (col.hasUpdatedAt && SyncService._isNewer(l['updatedAt'], r['updatedAt'])) {
          // Version locale plus récente que Firebase : on la renverra.
          pushed.remove(id);
        } else {
          // Identique des deux côtés (ex. 2e appareil d'une boutique déjà
          // envoyée) : rien à renvoyer, pas d'écriture inutile.
          final remote = Map<String, dynamic>.from(r)
            ..remove('_ts')
            ..remove('_deleted');
          final h = _hash(l);
          if (_hash(remote) == h) pushed[id] = h;
        }
      }
      await _setMap(cursorKey, cursor);
      if (docs.length < 300) break;
    }

    if (imported.isNotEmpty) {
      changed = true;
      // Ce qui vient d'être importé est déjà à jour sur Firebase : on mémorise
      // son empreinte pour ne pas le renvoyer (pas d'écho ni d'écriture inutile).
      final now = await _local(col.name);
      for (final id in imported) {
        final m = now[id];
        if (m != null) pushed[id] = _hash(m);
      }
    }
    await _setMap(pushedKey, pushed);
    return changed;
  }

  Map<String, dynamic> _write(String col, String id, Map<String, dynamic> data) => {
        'update': {
          'name':
              'projects/${FirebaseConfig.projectId}/databases/(default)/documents/$_storePath/$col/$id',
          'fields': {for (final e in data.entries) e.key: _enc(e.value)},
        },
        'updateTransforms': [
          {'fieldPath': '_ts', 'setToServerValue': 'REQUEST_TIME'}
        ],
      };

  Map<String, dynamic> get _bumpRev => {
        'transform': {
          'document': _metaName,
          'fieldTransforms': [
            {'fieldPath': 'rev', 'increment': {'integerValue': '1'}}
          ],
        }
      };

  /// Envoie un lot d'écritures + incrément du compteur ; met à jour la
  /// révision connue si personne d'autre n'a écrit entre-temps.
  Future<void> _commit(List<Map<String, dynamic>> writes) async {
    final lastRev = int.tryParse(await s._db.getSetting(_k('rev')) ?? '') ?? -1;
    final res = await _req('POST', '${FirebaseConfig._docs}:commit',
        body: {'writes': [...writes, _bumpRev]});
    try {
      final results = (res['writeResults'] as List);
      final tr = (results.last['transformResults'] as List).first;
      final newRev = SyncService._toInt(_dec(Map<String, dynamic>.from(tr as Map)));
      if (newRev == lastRev + 1) await s._db.setSetting(_k('rev'), '$newRev');
    } catch (_) {}
  }

  Future<void> _push(int rev) async {
    for (final c in cols) {
      final local = await _local(c.name);
      final pushedKey = _k('pushed', c.name);
      final pushed = await _getMap(pushedKey);
      final batch = <Map<String, dynamic>>[];
      final batchHashes = <String, String>{};

      Future<void> flush() async {
        if (batch.isEmpty) return;
        await _commit(batch);
        pushed.addAll(batchHashes);
        await _setMap(pushedKey, pushed);
        batch.clear();
        batchHashes.clear();
      }

      for (final e in local.entries) {
        final h = _hash(e.value);
        if (pushed[e.key] == h) continue;
        batch.add(_write(c.name, e.key, {...e.value, '_deleted': false}));
        batchHashes[e.key] = h;
        if (batch.length >= 400) await flush();
      }
      await flush();
    }
  }

  // ─── Suppressions ─────────────────────────────────────
  String get _pendingKey => 'fb_pending_deletes_$_sid';

  Future<List<Map<String, dynamic>>> _pending() async {
    try {
      final raw = await s._db.getSetting(_pendingKey);
      if (raw == null || raw.isEmpty) return [];
      return (jsonDecode(raw) as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<Set<String>> _pendingIds(String col) async =>
      {for (final p in await _pending()) if (p['c'] == col) '${p['id']}'};

  /// Appelé lors d'une suppression locale : la suppression sera envoyée à
  /// Firebase à la prochaine synchronisation (même si on est hors ligne).
  Future<void> enqueueDelete(String col, int id) async {
    if (_sid.isEmpty || id <= 0) return;
    final list = await _pending();
    list.removeWhere((p) => p['c'] == col && '${p['id']}' == '$id');
    list.add({'c': col, 'id': id, 'at': DateTime.now().millisecondsSinceEpoch});
    await s._db.setSetting(_pendingKey, jsonEncode(list));
  }

  Future<void> _flushDeletes() async {
    final list = await _pending();
    if (list.isEmpty) return;
    final writes = [
      for (final p in list)
        _write('${p['c']}', '${p['id']}', {
          '_deleted': true,
          'updatedAt': SyncService._toInt(p['at']),
        })
    ];
    for (var i = 0; i < writes.length; i += 400) {
      await _commit(writes.sublist(i, min(i + 400, writes.length)));
    }
    for (final p in list) {
      final key = _k('pushed', '${p['c']}');
      final pushed = await _getMap(key);
      pushed.remove('${p['id']}');
      await _setMap(key, pushed);
    }
    await s._db.setSetting(_pendingKey, '[]');
  }
}
