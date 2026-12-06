import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class BackendService {
  static const String defaultBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:8080',
  );
  static const String fallbackBaseUrl = 'https://gest-boutique.com';

  static String get baseUrl {
    if (kIsWeb && _baseUrlOverride == null) {
      return Uri.base.origin;
    }
    if (_baseUrlOverride != null) return _baseUrlOverride!;
    if (defaultBaseUrl != 'http://localhost:8080') return defaultBaseUrl;
    return fallbackBaseUrl;
  }

  static String? _baseUrlOverride;
  static String? _token;
  static String? _storeId;

  static final http.Client _client = http.Client();

  static const Duration _timeout = Duration(seconds: 30);

  static void setBaseUrl(String url) {
    var normalized = url.trim();
    if (normalized.isEmpty) {
      _baseUrlOverride = null;
      return;
    }
    while (normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    if (!normalized.startsWith('http://') && !normalized.startsWith('https://')) {
      normalized = 'http://$normalized';
    }
    _baseUrlOverride = normalized;
  }

  static Map<String, String> get _headers {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (_token != null) {
      headers['Authorization'] = 'Bearer $_token';
    }
    return headers;
  }

  static void init() {
    _token = null;
    _storeId = null;
  }

  static void setToken(String token) {
    _token = token;
  }

  static void setStoreId(String storeId) {
    _storeId = storeId;
  }

  static void clearToken() {
    _token = null;
    _storeId = null;
  }

  /// Appelé quand le serveur révoque la session (limite d'appareils dépassée).
  static void Function()? onUnauthorized;

  static Future<Map<String, dynamic>?> login(
      String login, String password, {
        String? storeId,
        String? storeName,
        String? email,
        String? displayId,
        String? deviceId,
        bool autoCreate = false,
      }) async {
    final uri = Uri.parse('$baseUrl/api/login');
    final body = <String, dynamic>{
      'login': login,
      'password': password,
      'autoCreate': autoCreate,
    };
    if (storeId != null) body['storeId'] = storeId;
    if (storeName != null) body['storeName'] = storeName;
    if (email != null) body['email'] = email;
    if (displayId != null) body['displayId'] = displayId;
    if (deviceId != null && deviceId.isNotEmpty) body['deviceId'] = deviceId;

    final response = await _client
        .post(uri, headers: _headers, body: jsonEncode(body))
        .timeout(_timeout);
    try {
      final res = _decodeResponse(response);
      return res['data'] as Map<String, dynamic>?;
    } on BackendException catch (e) {
      if (e.statusCode == 404) {
        return {'notFound': true};
      }
      rethrow;
    }
  }

  /// Déconnecte l'appareil courant côté serveur (libère une place dans la
  /// limite d'appareils). Best-effort : ne doit jamais bloquer la déconnexion.
  static Future<void> logout() async {
    final token = _token;
    if (token == null) return;
    try {
      final uri = Uri.parse('$baseUrl/api/logout');
      await _client.post(uri, headers: _headers, body: jsonEncode({}))
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
  }

  /// Jeton personnalisé Firebase pour la boutique connectée (null si le
  /// serveur n'a pas Firebase configuré ou n'est pas joignable).
  static Future<String?> firebaseCustomToken() async {
    if (_token == null) return null;
    final uri = Uri.parse('$baseUrl/api/firebase/token');
    final response = await _client
        .post(uri, headers: _headers, body: jsonEncode({}))
        .timeout(_timeout);
    final body = _decodeResponse(response);
    final data = body['data'];
    if (data is Map && data['customToken'] is String) {
      return data['customToken'] as String;
    }
    return null;
  }

  /// Mode de synchronisation imposé par le serveur : « firebase » (normal)
  /// ou « mysql » (interrupteur de secours activé).
  static Future<String?> syncMode() async {
    if (_token == null) return null;
    final uri = Uri.parse('$baseUrl/api/sync-mode');
    final response = await _client
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 10));
    final body = _decodeResponse(response);
    final data = body['data'];
    if (data is Map && data['mode'] is String) return data['mode'] as String;
    return null;
  }

  static Future<Map<String, dynamic>?> recoverAccount(String email) async {
    final uri = Uri.parse('$baseUrl/api/account/recover');
    final response = await _client
        .post(uri, headers: _headers, body: jsonEncode({'email': email}))
        .timeout(_timeout);
    final body = _decodeResponse(response);
    return body;
  }

  static Future<List<Map<String, dynamic>>> getList(
    String collection, {
    String? filter,
    int? page,
    int? perPage,
  }) async {
    final queryParams = <String, String>{};
    if (filter != null) queryParams['filter'] = filter;
    if (page != null) queryParams['page'] = page.toString();
    if (perPage != null) queryParams['perPage'] = perPage.toString();

    String url;
    if (collection == 'stores') {
      url = '$baseUrl/api/stores';
    } else {
      if (_storeId == null) return [];
      url = '$baseUrl/api/stores/$_storeId/$collection';
    }

    final uri = Uri.parse(url).replace(queryParameters: queryParams.isNotEmpty ? queryParams : null);
    final response = await _client.get(uri, headers: _headers).timeout(_timeout);
    final body = _decodeResponse(response);
    final data = body['data'];

    if (data is Map<String, dynamic> && data.containsKey('items')) {
      final items = data['items'];
      if (items is! List) return [];
      return items.cast<Map<String, dynamic>>();
    }
    if (data is List) {
      return data.cast<Map<String, dynamic>>();
    }
    return [];
  }

  static Future<Map<String, dynamic>?> getOne(String collection, String id) async {
    final uri = Uri.parse('$baseUrl/api/$collection/$id');
    final response = await _client.get(uri, headers: _headers).timeout(_timeout);
    final body = _decodeResponse(response);
    return body['data'] as Map<String, dynamic>?;
  }

  static Future<Map<String, dynamic>?> create(String collection, Map<String, dynamic> data) async {
    final uri = Uri.parse('$baseUrl/api/$collection');
    final response = await _client
        .post(uri, headers: _headers, body: jsonEncode(data))
        .timeout(_timeout);
    final body = _decodeResponse(response);
    return body['data'] as Map<String, dynamic>?;
  }

  static Future<Map<String, dynamic>?> update(String collection, String id, Map<String, dynamic> data) async {
    var uri = Uri.parse('$baseUrl/api/$collection/$id');
    if (collection != 'stores' && _storeId != null) {
      uri = uri.replace(queryParameters: {'storeId': _storeId});
    }
    final response = await _client
        .patch(uri, headers: _headers, body: jsonEncode(data))
        .timeout(_timeout);
    final body = _decodeResponse(response);
    return body['data'] as Map<String, dynamic>?;
  }

  static Future<bool> delete(String collection, String id) async {
    var uri = Uri.parse('$baseUrl/api/$collection/$id');
    if (collection != 'stores' && _storeId != null) {
      uri = uri.replace(queryParameters: {'storeId': _storeId});
    }
    final response = await _client.delete(uri, headers: _headers).timeout(_timeout);
    _decodeResponse(response);
    return true;
  }

  static Future<List<Map<String, dynamic>>> getStoreRecords(String collection) async {
    return getList(collection);
  }

  static Future<Map<String, dynamic>?> findRecord(String collection, String field, dynamic value) async {
    final items = await getList(collection);
    for (final item in items) {
      final a = item[field];
      if (a == value) return item;
      // Comparaison insensible à la casse pour les chaînes, cohérente avec
      // l'unicité des logins côté serveur (collation utf8mb4_unicode_ci).
      if (a is String && value is String) {
        if (a.toLowerCase() == value.toLowerCase()) return item;
      }
    }
    return null;
  }

  static Future<bool> exists(String collection, String field, dynamic value) async {
    final record = await findRecord(collection, field, value);
    return record != null;
  }

  /// Vérifie l'unicité via le endpoint public /api/check-unique (utilisable
  /// AVANT connexion, contrairement à exists/getList qui exigent un jeton).
  static Future<bool> isUnique(String field, String value) async {
    final uri = Uri.parse(
      '$baseUrl/api/check-unique?field=${Uri.encodeQueryComponent(field)}'
      '&value=${Uri.encodeQueryComponent(value)}',
    );
    final response = await _client.get(uri, headers: _headers).timeout(_timeout);
    final body = _decodeResponse(response);
    final data = body['data'] as Map<String, dynamic>?;
    return data?['unique'] == true;
  }

  static Future<Map<String, dynamic>?> getSettings() async {
    if (_storeId == null) return null;
    final uri = Uri.parse('$baseUrl/api/stores/$_storeId/settings');
    final response = await _client.get(uri, headers: _headers).timeout(_timeout);
    final body = _decodeResponse(response);
    return body['data'] as Map<String, dynamic>?;
  }

  static Future<bool> upsertSettings(Map<String, dynamic> settings) async {
    if (_storeId == null && !settings.containsKey('storeId')) {
      return false;
    }
    final data = Map<String, dynamic>.from(settings);
    data['storeId'] ??= _storeId;
    final uri = Uri.parse('$baseUrl/api/settings');
    final response = await _client
        .post(uri, headers: _headers, body: jsonEncode(data))
        .timeout(_timeout);
    _decodeResponse(response);
    return true;
  }

  static Future<Map<String, dynamic>?> getSubscription({String? storeId}) async {
    final targetId = (storeId != null && storeId.isNotEmpty) ? storeId : _storeId;
    if (targetId == null || targetId.isEmpty) return null;
    final uri = Uri.parse('$baseUrl/api/stores/$targetId/subscription');
    final response = await _client.get(uri, headers: _headers).timeout(_timeout);
    final body = _decodeResponse(response);
    return body['data'] as Map<String, dynamic>?;
  }

  /// Active l'abonnement après un paiement FedaPay : le serveur vérifie
  /// lui-même la transaction (statut, montant, non déjà utilisée).
  static Future<Map<String, dynamic>?> activatePaidSubscription({
    required int transactionId,
    required int planType,
    required bool isAnnual,
    int extraSecretaries = 0,
  }) async {
    final uri = Uri.parse('$baseUrl/api/subscription/activate-payment');
    final response = await _client
        .post(uri,
            headers: _headers,
            body: jsonEncode({
              'transactionId': transactionId,
              'planType': planType,
              'isAnnual': isAnnual,
              'extraSecretaries': extraSecretaries,
            }))
        .timeout(const Duration(seconds: 40));
    final body = _decodeResponse(response);
    return body['data'] as Map<String, dynamic>?;
  }

  /// Utilise un code d'activation (validé et appliqué par le serveur).
  static Future<Map<String, dynamic>?> redeemActivationCode(String code) async {
    final uri = Uri.parse('$baseUrl/api/subscription/redeem-code');
    final response = await _client
        .post(uri, headers: _headers, body: jsonEncode({'code': code.trim().toUpperCase()}))
        .timeout(const Duration(seconds: 40));
    final body = _decodeResponse(response);
    return body['data'] as Map<String, dynamic>?;
  }

  /// Réservé à l'administration (le serveur refuse les applications).
  static Future<bool> upsertSubscription(Map<String, dynamic> subscription) async {
    if (_storeId == null && !subscription.containsKey('storeId')) {
      return false;
    }
    final data = Map<String, dynamic>.from(subscription);
    data['storeId'] ??= _storeId;
    final uri = Uri.parse('$baseUrl/api/subscription');
    final response = await _client
        .post(uri, headers: _headers, body: jsonEncode(data))
        .timeout(_timeout);
    _decodeResponse(response);
    return true;
  }

  // ─── Vérification email ──────────────────────────────

  static Future<Map<String, dynamic>?> sendVerification(Map<String, dynamic> storeData) async {
    final uri = Uri.parse('$baseUrl/api/auth/send-verification');
    final response = await _client
        .post(uri, headers: _headers, body: jsonEncode(storeData))
        .timeout(_timeout);
    final body = _decodeResponse(response);
    return body['data'] as Map<String, dynamic>?;
  }

  static Future<Map<String, dynamic>?> verifyEmail(String email, String code) async {
    final uri = Uri.parse('$baseUrl/api/auth/verify-email');
    final response = await _client
        .post(uri, headers: _headers, body: jsonEncode({'email': email, 'code': code}))
        .timeout(_timeout);
    final body = _decodeResponse(response);
    return body['data'] as Map<String, dynamic>?;
  }

  // ─── Réinitialisation mot de passe ──────────────────

  static Future<Map<String, dynamic>?> forgotPassword(String email, {String? login}) async {
    final uri = Uri.parse('$baseUrl/api/auth/forgot-password');
    final body = <String, dynamic>{'email': email};
    if (login != null && login.trim().isNotEmpty) {
      body['login'] = login.trim();
    }
    final response = await _client
        .post(uri, headers: _headers, body: jsonEncode(body))
        .timeout(_timeout);
    final result = _decodeResponse(response);
    return result;
  }

  static Future<Map<String, dynamic>?> resetPassword(String token, String newPassword) async {
    final uri = Uri.parse('$baseUrl/api/auth/reset-password');
    final response = await _client
        .post(uri, headers: _headers, body: jsonEncode({'token': token, 'newPassword': newPassword}))
        .timeout(_timeout);
    final body = _decodeResponse(response);
    return body['data'] as Map<String, dynamic>?;
  }

  static Future<Map<String, dynamic>?> changePassword(
    String login,
    String currentPassword,
    String newPassword,
  ) async {
    final uri = Uri.parse('$baseUrl/api/auth/change-password');
    final response = await _client
        .post(uri, headers: _headers, body: jsonEncode({
          'login': login,
          'currentPassword': currentPassword,
          'newPassword': newPassword,
        }))
        .timeout(_timeout);
    final body = _decodeResponse(response);
    return body['data'] as Map<String, dynamic>?;
  }

  static Future<Map<String, dynamic>?> changeLogin(
    String login,
    String currentPassword,
    String newLogin,
  ) async {
    final uri = Uri.parse('$baseUrl/api/auth/change-login');
    final response = await _client
        .post(uri, headers: _headers, body: jsonEncode({
          'login': login,
          'currentPassword': currentPassword,
          'newLogin': newLogin,
        }))
        .timeout(_timeout);
    final body = _decodeResponse(response);
    return body['data'] as Map<String, dynamic>?;
  }

  static Future<Map<String, dynamic>?> resendCode(String email) async {
    final uri = Uri.parse('$baseUrl/api/auth/resend-code');
    final response = await _client
        .post(uri, headers: _headers, body: jsonEncode({'email': email}))
        .timeout(_timeout);
    final body = _decodeResponse(response);
    return body['data'] as Map<String, dynamic>?;
  }

  static Map<String, dynamic> _decodeResponse(http.Response response) {
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }
    // Session révoquée (limite d'appareils) : prévenir l'application pour
    // forcer la déconnexion de cet appareil.
    if (response.statusCode == 401 && _token != null) {
      final cb = onUnauthorized;
      if (cb != null) {
        _token = null;
        _storeId = null;
        cb();
      }
    }
    throw BackendException(
      statusCode: response.statusCode,
      message: body['message'] ?? 'Unknown error',
      data: body,
    );
  }
}

class BackendException implements Exception {
  final int statusCode;
  final String message;
  final Map<String, dynamic>? data;

  BackendException({required this.statusCode, required this.message, this.data});

  @override
  String toString() => 'BackendException($statusCode): $message';
}
