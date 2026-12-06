import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import '../data/database_service.dart';
import '../models/store_config.dart';
import '../services/sync_service.dart';
import '../services/backend_service.dart';

enum AuthStatus { unauthenticated, authenticated, loading }

class AuthProvider extends ChangeNotifier {
  final DatabaseService _db;
  final SyncService _syncService;

  AuthStatus _status = AuthStatus.unauthenticated;
  StoreConfig _config = StoreConfig();
  List<StoreConfig> _availableStores = [];
  List<StoreConfig> _savedLogins = [];
  String? _currentUserId;
  String? _currentUserRole;
  String _currentLogin = '';
  List<Secretary> _secretaries = [];
  String _currentPassword = '';
  String _sessionToken = '';
  bool _hasLocalData = false;
  bool _justLoggedOut = false;
  final Map<String, String> _selectedRoles = {};
  String? _deviceId;
  bool _forceLogoutInProgress = false;

  Future<void> Function()? onSyncComplete;
  /// Called when the active store changes (e.g., after selectStore/logout)
  VoidCallback? onStoreChanged;

  AuthProvider(this._db, this._syncService);

  Future<void> init() async {
    await _loadSession();
    await _loadSavedLogins();
    _hasLocalData = await _db.hasLocalData();
    _justLoggedOut = false;
  }

  AuthStatus get status => _status;
  StoreConfig get config => _config;
  List<StoreConfig> get availableStores => _availableStores;
  List<StoreConfig> get savedLogins => _savedLogins;
  String? get currentUserId => _currentUserId;
  String? get currentUserRole => _currentUserRole;
  String get currentLogin => _currentLogin;
  List<Secretary> get secretaries => _secretaries;
  bool get isLoggedIn => _status == AuthStatus.authenticated;
  bool get hasMultipleStores => _availableStores.length > 1;

  /// Des données existent dans la base locale alors qu'aucun compte n'est lié.
  bool get hasLocalData => _hasLocalData;

  /// True si l'utilisateur vient de se déconnecter (masque le mode invité).
  bool get justLoggedOut => _justLoggedOut;

  String _hash(String password) {
    return sha256.convert(utf8.encode(password)).toString();
  }

  /// Identifiant unique et persistant de cet appareil. Il permet au serveur
  /// de compter les appareils connectés (admin : 2 max, secrétaire : 1 max).
  Future<String> _ensureDeviceId() async {
    if (_deviceId != null && _deviceId!.isNotEmpty) return _deviceId!;
    final stored = await _db.getSetting('device_id');
    if (stored != null && stored.isNotEmpty) {
      _deviceId = stored;
      return stored;
    }
    final rng = Random.secure();
    const chars = '0123456789abcdef';
    final id = List.generate(32, (_) => chars[rng.nextInt(16)]).join();
    _deviceId = id;
    await _db.setSetting('device_id', id);
    return id;
  }

  String _generateDisplayId() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rng = Random.secure();
    return 'GB-${List.generate(4, (_) => chars[rng.nextInt(chars.length)]).join()}';
  }

  Future<String> _generateUniqueDisplayId() async {
    for (var i = 0; i < 10; i++) {
      final id = _generateDisplayId();
      try {
        final unique = await BackendService.isUnique('displayId', id);
        if (unique) return id;
      } catch (_) {
        // Serveur injoignable : on ne peut pas vérifier l'unicité.
        // On renvoie l'ID généré ; l'unicité sera validée à la création.
        return id;
      }
    }
    return _generateDisplayId();
  }

  String hashPassword(String password) => _hash(password);
  Future<String> generateUniqueDisplayId() => _generateUniqueDisplayId();

  Future<void> _loadSession() async {
    final storeId = await _db.getSetting('session_storeId');
    final displayId = await _db.getSetting('session_displayId');
    final login = await _db.getSetting('session_login');
    final role = await _db.getSetting('session_role');
    final storeName = await _db.getSetting('session_storeName');
    final email = await _db.getSetting('session_email');
    final backupEnabled = await _db.getSetting('session_backupEnabled');
    final configured = await _db.getSetting('session_configured');
    final savedPassword = await _db.getSetting('session_password');
    final savedToken = await _db.getSetting('session_token');

    if (storeId != null && login != null && storeId.isNotEmpty && login.isNotEmpty) {
      await _db.initForStore(storeId);
      _config.storeId = storeId;
      _config.displayId = displayId ?? '';
      _config.storeName = storeName ?? '';
      _config.adminLogin = login;
      _config.adminPassword = savedPassword ?? '';
      _config.email = email ?? '';
      _config.backupEnabled = backupEnabled == 'true';
      _config.configured = configured == 'true';
      _currentUserId = storeId;
      _currentUserRole = role ?? 'admin';
      _currentLogin = login;
      _currentPassword = savedPassword ?? '';
      _sessionToken = savedToken ?? '';
      if (_sessionToken.isNotEmpty) {
        BackendService.setToken(_sessionToken);
      }

      BackendService.setStoreId(storeId);
      _syncService.setStoreId(storeId);
      _syncService.setStoreInfo(
        storeName: storeName ?? '',
        adminLogin: login,
        adminPassword: savedPassword ?? '',
        email: email ?? '',
        displayId: displayId ?? '',
      );

      _justLoggedOut = false;
      _status = AuthStatus.authenticated;
      notifyListeners();
      await loadSecretaries();
      try { _syncService.pullFromBackend(); } catch (_) {}
    } else {
      notifyListeners();
    }
  }

  Future<void> _saveSession() async {
    await _db.setSetting('session_storeId', _config.storeId);
    await _db.setSetting('session_displayId', _config.displayId);
    await _db.setSetting('session_login', _currentLogin);
    await _db.setSetting('session_role', _currentUserRole ?? 'admin');
    await _db.setSetting('session_storeName', _config.storeName);
    await _db.setSetting('session_email', _config.email);
    await _db.setSetting('session_backupEnabled', _config.backupEnabled.toString());
    await _db.setSetting('session_configured', _config.configured.toString());
    await _db.setSetting('session_password', _currentPassword);
    await _db.setSetting('session_token', _sessionToken);
  }

  Future<void> _clearSession() async {
    await _db.setSetting('session_storeId', '');
    await _db.setSetting('session_displayId', '');
    await _db.setSetting('session_login', '');
    await _db.setSetting('session_role', '');
    await _db.setSetting('session_storeName', '');
    await _db.setSetting('session_email', '');
    await _db.setSetting('session_backupEnabled', '');
    await _db.setSetting('session_configured', '');
    await _db.setSetting('session_password', '');
    await _db.setSetting('session_token', '');
    _sessionToken = '';
  }

  Future<void> _loadSavedLogins() async {
    final raw = await _db.getSetting('saved_logins');
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw) as List;
        _savedLogins = list.map((e) => StoreConfig()
          ..storeId = e['storeId'] ?? ''
          ..displayId = e['displayId'] ?? ''
          ..storeName = e['storeName'] ?? ''
          ..adminLogin = e['adminLogin'] ?? ''
          ..adminPassword = e['adminPassword'] ?? ''
          ..email = e['email'] ?? ''
          ..backupEnabled = e['backupEnabled'] == true
          ..configured = e['configured'] == true
        ).toList();
      } catch (_) {}
    }
  }

  Future<void> _saveSavedLogins() async {
    final list = _savedLogins.map((s) => {
      'storeId': s.storeId,
      'displayId': s.displayId,
      'storeName': s.storeName,
      'adminLogin': s.adminLogin,
      'adminPassword': s.adminPassword,
      'email': s.email,
      'backupEnabled': s.backupEnabled,
      'configured': s.configured,
    }).toList();
    await _db.setSetting('saved_logins', jsonEncode(list));
  }

  Future<void> saveLogin(StoreConfig store) async {
    _savedLogins.removeWhere((s) => s.storeId == store.storeId);
    _savedLogins.insert(0, store);
    await _saveSavedLogins();
  }

  Future<void> removeSavedLogin(String storeId) async {
    _savedLogins.removeWhere((s) => s.storeId == storeId);
    await _saveSavedLogins();
  }

Future<String?> login(String login, String password) async {
    _status = AuthStatus.loading;
    notifyListeners();

    final connected = await Connectivity().checkConnectivity().timeout(
      const Duration(seconds: 5),
    );
    final isOffline = connected.contains(ConnectivityResult.none);

    if (isOffline) {
      return _loginOffline(login, password);
    }

    try {
      final hash = _hash(password.trim());

      print('[E2E] t+0 login call');
      // Try login with auto-create if local data exists
      final hasLocalConfig = _config.configured && _config.storeId.isNotEmpty && _config.adminLogin == login;
      final deviceId = await _ensureDeviceId();
      final result = await BackendService.login(
        login.trim(),
        hash,
        storeId: _config.storeId,
        storeName: _config.storeName,
        email: _config.email,
        displayId: _config.displayId,
        deviceId: deviceId,
        autoCreate: hasLocalConfig,
      );
      print('[E2E] t+after-backend result=$result != null=${result != null}');
      if (result != null && result['notFound'] == true) {
        // Compte non trouvé sur serveur - on impose la création d'un compte
        _status = AuthStatus.unauthenticated;
        notifyListeners();
        return 'COUNT_NOT_EXISTS'; // Code spécial pour "compte inexistant"
      }
      if (result == null) {
        // Compte non trouvé sur serveur - on impose la création d'un compte
        _status = AuthStatus.unauthenticated;
        notifyListeners();
        return 'COUNT_NOT_EXISTS'; // Code spécial pour "compte inexistant"
      }

      final storeData = result['store'] as Map<String, dynamic>?;
      final role = result['role'] as String? ?? 'admin';

      if (storeData == null) {
        _status = AuthStatus.unauthenticated;
        notifyListeners();
        return 'Login ou mot de passe incorrect';
      }

      // Le jeton de session sert à authentifier cet appareil sur le serveur
      // (et à appliquer la limite d'appareils). On le conserve en mémoire
      // et on le réutilisera pour toutes les requêtes de données.
      final token = result['token'] as String?;
      if (token != null && token.isNotEmpty) {
        _sessionToken = token;
        BackendService.setToken(token);
      }

      final store = StoreConfig()
        ..storeId = storeData['id'] ?? ''
        ..displayId = storeData['displayId'] ?? ''
        ..storeName = storeData['name'] ?? ''
        ..adminLogin = login
        ..adminPassword = password
        ..email = storeData['email'] ?? ''
        ..backupEnabled = storeData['backupEnabled'] == true
        ..configured = true;

      return _proceedWithLogin(store, password, role);
    } on BackendException catch (e) {
      print('[E2E] FAIL BackendException ${e.statusCode}');
      // Serveur en panne (erreur 5xx) : connexion avec les identifiants
      // déjà utilisés sur cet appareil.
      if (e.statusCode >= 500) {
        return _loginWhenServerDown(login, password, 'Serveur indisponible, réessayez plus tard');
      }
      _status = AuthStatus.unauthenticated;
      notifyListeners();
      // Message d'erreur propre et conforme selon le cas.
      if (e.statusCode == 401) return 'Login ou mot de passe incorrect';
      return e.message;
    } on TimeoutException {
      print('[E2E] FAIL TimeoutException');
      return _loginWhenServerDown(login, password, 'La connexion au serveur a expire');
    } catch (e) {
      // Serveur injoignable (réseau, page d'erreur au lieu de JSON…).
      print('[E2E] FAIL catch ${e}');
      return _loginWhenServerDown(login, password, 'Serveur injoignable, réessayez plus tard');
    }
  }

  /// Le serveur ne répond pas alors qu'Internet fonctionne : si ces
  /// identifiants ont déjà été utilisés sur cet appareil, on ouvre la session
  /// en local. Les données continuent de se synchroniser via Firebase et
  /// l'abonnement est lu dans son certificat signé.
  Future<String?> _loginWhenServerDown(String login, String password, String message) async {
    final known = _savedLogins.any((s) => s.adminLogin == login && s.adminPassword == password);
    if (!known) {
      _status = AuthStatus.unauthenticated;
      notifyListeners();
      return message;
    }
    return _loginOffline(login, password);
  }

  Future<String?> _proceedWithLogin(StoreConfig store, String password, String role) async {
    _selectedRoles.clear();
    _availableStores = [];
    _selectedRoles[store.storeId] = role;
    _availableStores.add(store);
    _currentPassword = password;
    for (final s in _availableStores) {
      await saveLogin(s);
    }

    if (_availableStores.length == 1) {
      await _selectStore(_availableStores.first, knownRole: role);
      print('[E2E] t+ after _selectStore');
    } else {
      _currentPassword = password;
      _justLoggedOut = false;
      _status = AuthStatus.authenticated;
      notifyListeners();
    }
    return null;
  }

  Future<StoreConfig?> _createStoreOnServer(StoreConfig localStore, String password) async {
    try {
      final storeData = <String, dynamic>{
        'id': localStore.storeId,
        'name': localStore.storeName.isNotEmpty ? localStore.storeName : 'Boutique',
        'adminLogin': localStore.adminLogin,
        'adminPassword': password,
        'email': localStore.email,
        'displayId': localStore.displayId.isNotEmpty ? localStore.displayId : '',
        'backupEnabled': localStore.backupEnabled,
        'totalOrders': 0,
        'totalRevenue': 0,
      };
      final created = await BackendService.create('stores', storeData);
      if (created != null) {
        return StoreConfig()
          ..storeId = created['id'] ?? localStore.storeId
          ..displayId = created['displayId'] ?? localStore.displayId
          ..storeName = created['name'] ?? localStore.storeName
          ..adminLogin = localStore.adminLogin
          ..adminPassword = password
          ..email = created['email'] ?? localStore.email
          ..backupEnabled = created['backupEnabled'] == true
          ..configured = true;
      }
    } catch (e) {
      print('[LOGIN-AUTO-CREATE] Failed: $e');
    }
    return null;
  }

  /// Tente de créer automatiquement le compte sur le serveur et de synchroniser
  /// les données locales quand la connexion est rétablie.
  Future<void> tryAutoRegisterAndSync() async {
    if (!_config.configured || _config.storeId.isEmpty || _config.adminLogin.isEmpty) {
      return; // Pas de compte local configuré
    }
    if (isLoggedIn) {
      return; // Déjà connecté
    }

    print('[AUTO-REGISTER] Tentative de création de compte automatique...');
    final created = await _createStoreOnServer(_config, _config.adminPassword);
    if (created != null) {
      print('[AUTO-REGISTER] Compte créé, synchronisation...');
      await _proceedWithLogin(created, _config.adminPassword, 'admin');
      // La sync se lance automatiquement dans _selectStore
    } else {
      print('[AUTO-REGISTER] Échec création automatique');
    }
  }

  Future<String?> _loginOffline(String login, String password) async {
    final matches = _savedLogins.where((s) => s.adminLogin == login && s.adminPassword == password).toList();
    if (matches.isEmpty) {
      _status = AuthStatus.unauthenticated;
      notifyListeners();
      return 'Identifiants introuvables hors ligne.';
    }
    _selectedRoles.clear();
    _availableStores = List.from(matches);
    for (final s in matches) {
      _selectedRoles[s.storeId] = 'admin';
    }
    _currentPassword = password;
    if (matches.length == 1) {
      await _selectStore(matches.first, knownRole: 'admin');
    } else {
      _justLoggedOut = false;
      _status = AuthStatus.authenticated;
      notifyListeners();
    }
    return null;
  }

  Future<void> _selectStore(StoreConfig store, {String? knownRole}) async {
    try {
      _config = store;
      print('[E2E] _selectStore start, knownRole=$knownRole');
      _currentLogin = store.adminLogin;
      if (knownRole != null) {
        _currentUserRole = knownRole;
      } else {
        final online = await Connectivity().checkConnectivity().timeout(const Duration(seconds: 5));
        if (online.contains(ConnectivityResult.none)) {
          _currentUserRole = 'admin';
        } else {
          final hash = _hash(_currentPassword);
          final storeDoc = await BackendService.getOne('stores', store.storeId);
          if (storeDoc != null && storeDoc['adminLogin'] == store.adminLogin && storeDoc['adminPassword'] == hash) {
            _currentUserRole = 'admin';
          } else {
            _currentUserRole = 'secretaire';
          }
        }
      }
      await _db.initForStore(store.storeId);
      print('[E2E] _selectStore after initForStore');
      _currentUserId = store.storeId;
      _syncService.setStoreId(store.storeId);
      _syncService.setStoreInfo(
        storeName: store.storeName,
        adminLogin: store.adminLogin,
        adminPassword: store.adminPassword,
        email: store.email,
        displayId: store.displayId,
      );
      BackendService.setStoreId(store.storeId);
      print('[E2E] _selectStore before loadSecretaries');
      await loadSecretaries();
      print('[E2E] _selectStore after loadSecretaries');
      await _saveSession();
      print('[E2E] _selectStore after saveSession');
      await saveLogin(store);
      print('[E2E] _selectStore after saveLogin');
      await _syncService.fullBidirectionalSync();
      if (onSyncComplete != null) await onSyncComplete!();
      onStoreChanged?.call();
      print('[E2E] _selectStore after onSyncComplete');
      _justLoggedOut = false;
      _status = AuthStatus.authenticated;
    } catch (e) {
      print('[E2E] _selectStore catch $e');
      await _db.initForStore(store.storeId);
      print('[E2E] _selectStore catch after initForStore');
      _currentUserId = store.storeId;
      _syncService.setStoreId(store.storeId);
      _syncService.setStoreInfo(
        storeName: store.storeName,
        adminLogin: store.adminLogin,
        adminPassword: store.adminPassword,
        email: store.email,
        displayId: store.displayId,
      );
      BackendService.setStoreId(store.storeId);
      try { await _saveSession(); } catch (_) {}
      await _syncService.fullBidirectionalSync();
      if (onSyncComplete != null) await onSyncComplete!();
      onStoreChanged?.call();
      _justLoggedOut = false;
      _status = AuthStatus.authenticated;
    }
    notifyListeners();
  }

  Future<void> selectStore(StoreConfig store) async {
    await _selectStore(store, knownRole: _selectedRoles[store.storeId]);
  }

  Future<void> logout() async {
    // Déconnecte cet appareil côté serveur AVANT de purger le jeton local :
    // cela libère une place dans la limite d'appareils du compte.
    unawaited(BackendService.logout());
    _status = AuthStatus.unauthenticated;
    _config = StoreConfig();
    _availableStores = [];
    _currentUserId = null;
    _currentUserRole = null;
    _currentLogin = '';
    _currentPassword = '';
    _secretaries = [];
    _selectedRoles.clear();
    _justLoggedOut = true;
    // Couper toute référence à l'ancien compte : sinon les vérifications
    // (exists) et les synchros d'arrière-plan continueraient vers lui,
    // ce qui bloque la création d'un nouveau compte en ligne.
    BackendService.clearToken();
    _syncService.setStoreId('');
    await _clearSession();
    await _db.init();
    _hasLocalData = await _db.hasLocalData();
    onStoreChanged?.call();
    notifyListeners();
  }

  /// Déconnexion forcée après révocation de session par le serveur (limite
  /// d'appareils atteinte sur un autre appareil). Garde contre les appels
  /// concurrents (ex. plusieurs requêtes 401 pendant une synchro).
  Future<void> forceLogout() async {
    if (_forceLogoutInProgress) return;
    _forceLogoutInProgress = true;
    try {
      await logout();
    } finally {
      _forceLogoutInProgress = false;
    }
  }

  Future<String?> configureStore(String storeName, String adminLogin, String adminPassword, {String email = '', String phone = ''}) async {
    if (storeName.trim().isEmpty) return 'Le nom de la boutique est requis';
    if (adminLogin.trim().isEmpty) return 'Le login administrateur est requis';
    if (adminPassword.trim().isEmpty) return 'Le mot de passe est requis';
    final connected = await Connectivity().checkConnectivity().timeout(const Duration(seconds: 5));
    if (connected.contains(ConnectivityResult.none)) return 'NO_INTERNET';

    try {
      if (!await BackendService.isUnique('name', storeName.trim())) return 'Ce nom de boutique existe deja';
      if (!await BackendService.isUnique('adminLogin', adminLogin.trim())) return 'Ce login administrateur est deja utilise';
      if (!await BackendService.isUnique('secretaryLogin', adminLogin.trim())) return 'Ce login est deja utilise par un secretaire';

      final hash = _hash(adminPassword.trim());
      print('[CONFIG-FLUTTER] adminLogin="${adminLogin.trim()}", adminPassword="$adminPassword", hash="$hash"');
      final displayId = await _generateUniqueDisplayId();
      final result = await BackendService.create('stores', {
        'name': storeName.trim(),
        'adminLogin': adminLogin.trim(),
        'adminPassword': hash,
        'email': email,
        'phone': phone,
        'backupEnabled': true,
        'displayId': displayId,
      });
      if (result == null) return 'Erreur lors de la creation';
      return 'ID:$displayId';
    } on TimeoutException {
      return 'La connexion au serveur a expire';
    } catch (e) {
      return 'Erreur: ${e.toString()}';
    }
  }

  Future<void> loadSecretaries() async {
    if (_config.storeId.isEmpty) return;
    try {
      final items = await BackendService.getList('secretaries');
      _secretaries = items.map((data) {
        final rawRole = data['role'] ?? 'secretaire';
        final role = rawRole == 'secretaire' || rawRole == 'secrétaire'
            ? 'secretaire'
            : 'surveillant';
        return Secretary()
          ..id = data['id'] ?? ''
          ..name = data['name'] ?? ''
          ..login = data['login'] ?? ''
          ..password = data['password'] ?? ''
          ..email = data['email'] ?? ''
          ..role = role
          ..canViewDashboard = _asBool(data['canViewDashboard'])
          ..canManageProducts = _asBool(data['canManageProducts'])
          ..canManageClients = _asBool(data['canManageClients'])
          ..canManageOrders = _asBool(data['canManageOrders'])
          ..canManagePos = _asBool(data['canManagePos'])
          ..canManageStock = _asBool(data['canManageStock'])
          ..canViewReports = _asBool(data['canViewReports'])
          ..canViewHistory = _asBool(data['canViewHistory'])
          ..canManageSettings = _asBool(data['canManageSettings'])
          ..canManageSecretaries = _asBool(data['canManageSecretaries']);
      }).toList();
      notifyListeners();
    } catch (_) {}
  }

  static bool _asBool(dynamic value) {
    if (value == null) return false;
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) return value == '1' || value == 'true';
    return false;
  }

  Future<String?> addSecretary(Secretary secretary) async {
    if (_config.storeId.isEmpty) return 'Aucune boutique configuree';
    try {
      final trimmedLogin = secretary.login.trim();
      if (trimmedLogin.isEmpty) return 'Le login est requis';
      if (await BackendService.exists('stores', 'adminLogin', trimmedLogin)) return 'Ce login est deja utilise par un administrateur';
      if (await BackendService.exists('secretaries', 'login', trimmedLogin)) return 'Ce login est deja utilise';

      final hash = _hash(secretary.password);
      await BackendService.create('secretaries', {
        'store_id': _config.storeId,
        'name': secretary.name.trim(),
        'login': secretary.login.trim(),
        'password': hash,
        'email': secretary.email.trim(),
        'role': secretary.role,
        'canViewDashboard': secretary.canViewDashboard,
        'canManageProducts': secretary.canManageProducts,
        'canManageClients': secretary.canManageClients,
        'canManageOrders': secretary.canManageOrders,
        'canManagePos': secretary.canManagePos,
        'canManageStock': secretary.canManageStock,
        'canViewReports': secretary.canViewReports,
        'canViewHistory': secretary.canViewHistory,
        'canManageSettings': secretary.canManageSettings,
        'canManageSecretaries': secretary.canManageSecretaries,
      });
      await loadSecretaries();
      return null;
    } on BackendException catch (e) {
      return 'Erreur serveur (${e.statusCode}) : ${e.message}';
    } on TimeoutException {
      return 'La connexion au serveur a expiré';
    } catch (e) {
      return 'Erreur lors de l\'ajout du secrétaire : $e';
    }
  }

  Future<String?> updateSecretary(Secretary secretary) async {
    if (_config.storeId.isEmpty) return 'Aucune boutique configuree';
    try {
      final trimmedLogin = secretary.login.trim();
      if (trimmedLogin.isEmpty) return 'Le login est requis';
      if (await BackendService.exists('stores', 'adminLogin', trimmedLogin)) return 'Ce login est deja utilise par un administrateur';
      final existingSec = await BackendService.findRecord('secretaries', 'login', trimmedLogin);
      if (existingSec != null && existingSec['id'] != secretary.id) return 'Ce login est deja utilise';

      final data = <String, dynamic>{
        'name': secretary.name.trim(),
        'login': secretary.login.trim(),
        'role': secretary.role,
        'email': secretary.email.trim(),
        'canViewDashboard': secretary.canViewDashboard,
        'canManageProducts': secretary.canManageProducts,
        'canManageClients': secretary.canManageClients,
        'canManageOrders': secretary.canManageOrders,
        'canManagePos': secretary.canManagePos,
        'canManageStock': secretary.canManageStock,
        'canViewReports': secretary.canViewReports,
        'canViewHistory': secretary.canViewHistory,
        'canManageSettings': secretary.canManageSettings,
        'canManageSecretaries': secretary.canManageSecretaries,
      };
      if (secretary.password.isNotEmpty) data['password'] = _hash(secretary.password);
      await BackendService.update('secretaries', secretary.id, data);
      await loadSecretaries();
      return null;
    } on BackendException catch (e) {
      return 'Erreur serveur (${e.statusCode}) : ${e.message}';
    } on TimeoutException {
      return 'La connexion au serveur a expiré';
    } catch (e) {
      return 'Erreur lors de la modification du secrétaire : $e';
    }
  }

  Future<void> deleteSecretary(String id) async {
    if (_config.storeId.isEmpty) return;
    try {
      await BackendService.delete('secretaries', id);
      await loadSecretaries();
    } catch (_) {}
  }

  void toggleBackup() {
    _config.backupEnabled = !_config.backupEnabled;
    notifyListeners();
    if (_config.storeId.isNotEmpty) {
      BackendService.update('stores', _config.storeId, {'backupEnabled': _config.backupEnabled}).catchError((_) {});
    }
    _saveSession().catchError((_) {});
  }

  Future<Map<String, dynamic>?> forgotPassword(String email) async {
    final connected = await Connectivity().checkConnectivity().timeout(const Duration(seconds: 5));
    if (connected.contains(ConnectivityResult.none)) {
      return {'status': 'no_internet'};
    }

    try {
      final result = await BackendService.recoverAccount(email.trim());
      if (result == null || result['success'] != true || result['data'] == null) {
        return {'status': 'error', 'message': 'Erreur lors de la vérification de l\'email'};
      }
      final data = result['data'] as Map<String, dynamic>;
      if (data['found'] != true) {
        return {'status': 'not_found'};
      }
      return {
        'status': 'ok',
        'login': data['login'] ?? '',
        'storeName': data['storeName'] ?? '',
        'role': data['role'] ?? 'admin',
        'temporaryPassword': data['temporaryPassword'] ?? '',
      };
    } on TimeoutException {
      return {'status': 'error', 'message': 'La connexion au serveur a expiré'};
    } catch (_) {
      return {'status': 'error', 'message': 'Erreur lors de la récupération'};
    }
  }

  Future<String?> changePassword(String currentPassword, String newPassword) async {
    if (_currentLogin.isEmpty) return 'Aucun utilisateur connecté';

    final connected = await Connectivity().checkConnectivity().timeout(
      const Duration(seconds: 5),
    );
    if (connected.contains(ConnectivityResult.none)) {
      return 'NO_INTERNET';
    }

    try {
      await BackendService.changePassword(
        _currentLogin,
        currentPassword,
        newPassword,
      );

      _currentPassword = newPassword;
      _config.adminPassword = newPassword;
      for (var i = 0; i < _savedLogins.length; i++) {
        if (_savedLogins[i].storeId == _config.storeId) {
          _savedLogins[i].adminPassword = newPassword;
        }
      }
      await _saveSession();
      await _saveSavedLogins();
      _syncService.setStoreInfo(adminPassword: newPassword);
      notifyListeners();
      return null;
    } on BackendException catch (e) {
      return e.message;
    } on TimeoutException {
      return 'La connexion au serveur a expire';
    } catch (e) {
      return 'Erreur: ${e.toString()}';
    }
  }

  Future<String?> changeLogin(String currentPassword, String newLogin) async {
    final trimmedLogin = newLogin.trim();
    if (_currentLogin.isEmpty) return 'Aucun utilisateur connecté';
    if (trimmedLogin == _currentLogin) return 'Le nouveau login est identique à l\'actuel';

    final connected = await Connectivity().checkConnectivity().timeout(
      const Duration(seconds: 5),
    );
    if (connected.contains(ConnectivityResult.none)) {
      return 'NO_INTERNET';
    }

    try {
      await BackendService.changeLogin(
        _currentLogin,
        currentPassword,
        trimmedLogin,
      );

      if (_currentUserRole == 'admin') {
        _config.adminLogin = trimmedLogin;
        for (var i = 0; i < _savedLogins.length; i++) {
          if (_savedLogins[i].storeId == _config.storeId) {
            _savedLogins[i].adminLogin = trimmedLogin;
          }
        }
        _syncService.setStoreInfo(adminLogin: trimmedLogin);
      } else {
        for (var i = 0; i < _secretaries.length; i++) {
          if (_secretaries[i].login == _currentLogin) {
            _secretaries[i].login = trimmedLogin;
          }
        }
      }
      _currentLogin = trimmedLogin;
      await _saveSession();
      await _saveSavedLogins();
      notifyListeners();
      return null;
    } on BackendException catch (e) {
      // Compte uniquement local : aucun équivalent en ligne à renommer.
      if (e.statusCode == 404) return 'COUNT_NOT_EXISTS';
      return e.message;
    } on TimeoutException {
      return 'La connexion au serveur a expire';
    } catch (e) {
      return 'Erreur: ${e.toString()}';
    }
  }

  bool hasPermission(String permission) {
    if (_currentUserRole == 'admin') return true;
    final sec = _secretaries.where((s) => s.login == _currentLogin).firstOrNull;
    if (sec == null) return false;
    switch (permission) {
      case 'dashboard': return sec.canViewDashboard;
      case 'products': return sec.canManageProducts;
      case 'clients': return sec.canManageClients;
      case 'orders': return sec.canManageOrders;
      case 'pos': return sec.canManagePos;
      case 'stock': return sec.canManageStock;
      case 'reports': return sec.canViewReports;
      case 'history': return sec.canViewHistory;
      case 'settings': return sec.canManageSettings;
      case 'secretaries': return sec.canManageSecretaries;
      default: return false;
    }
  }
}
