import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

class PocketBaseService {
  static String baseUrl = 'http://localhost:8090';
  String _token = '';
  String _userId = '';

  String get token => _token;
  String get userId => _userId;
  bool get isAuthenticated => _token.isNotEmpty;

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    if (_token.isNotEmpty) 'Authorization': '$_token',
  };

  Future<void> init() async {
    // No-op — PocketBase is stateless HTTP
  }

  String _hash(String password) {
    return sha256.convert(utf8.encode(password)).toString();
  }

  // ─── Auth ──────────────────────────────────────────────

  Future<Map<String, dynamic>?> authWithPassword(String collection, String identity, String password) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/api/collections/$collection/auth-with-password'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'identity': identity, 'password': password}),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        _token = data['token'] ?? '';
        _userId = data['record']?['id'] ?? '';
        return data;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> logout() async {
    _token = '';
    _userId = '';
  }

  // ─── CRUD ──────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getList(
    String collection, {
    String filter = '',
    String sort = '-created',
    int page = 1,
    int perPage = 500,
    String expand = '',
  }) async {
    try {
      final queryParams = <String, String>{
        'page': page.toString(),
        'perPage': perPage.toString(),
        'sort': sort,
      };
      if (filter.isNotEmpty) queryParams['filter'] = filter;
      if (expand.isNotEmpty) queryParams['expand'] = expand;

      final uri = Uri.parse('$baseUrl/api/collections/$collection/records')
          .replace(queryParameters: queryParams);

      final response = await http.get(uri, headers: _headers)
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return List<Map<String, dynamic>>.from(data['items'] ?? []);
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<Map<String, dynamic>?> getOne(String collection, String id, {String expand = ''}) async {
    try {
      final uri = Uri.parse('$baseUrl/api/collections/$collection/records/$id')
          .replace(queryParameters: expand.isNotEmpty ? {'expand': expand} : null);

      final response = await http.get(uri, headers: _headers)
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> create(String collection, Map<String, dynamic> data) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/api/collections/$collection/records'),
        headers: _headers,
        body: jsonEncode(data),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> update(String collection, String id, Map<String, dynamic> data) async {
    try {
      final response = await http.patch(
        Uri.parse('$baseUrl/api/collections/$collection/records/$id'),
        headers: _headers,
        body: jsonEncode(data),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> delete(String collection, String id) async {
    try {
      final response = await http.delete(
        Uri.parse('$baseUrl/api/collections/$collection/records/$id'),
        headers: _headers,
      ).timeout(const Duration(seconds: 15));

      return response.statusCode == 204;
    } catch (_) {
      return false;
    }
  }

  // ─── Bulk Operations ───────────────────────────────────

  Future<int> batchCreate(String collection, List<Map<String, dynamic>> items) async {
    int count = 0;
    for (final item in items) {
      final result = await create(collection, item);
      if (result != null) count++;
    }
    return count;
  }

  Future<void> batchDelete(String collection, List<String> ids) async {
    for (final id in ids) {
      await delete(collection, id);
    }
  }

  // ─── Store-specific helpers ────────────────────────────

  String storeFilter(String storeId) => 'store_id = "$storeId"';

  Future<List<Map<String, dynamic>>> getStoreRecords(String collection, String storeId, {String sort = '-created'}) async {
    return getList(collection, filter: storeFilter(storeId), sort: sort);
  }

  Future<Map<String, dynamic>?> findRecord(String collection, String field, dynamic value) async {
    final filter = value is String ? '$field = "$value"' : '$field = $value';
    final results = await getList(collection, filter: filter, perPage: 1);
    return results.isNotEmpty ? results.first : null;
  }

  Future<List<Map<String, dynamic>>> findRecords(String collection, String field, dynamic value) async {
    final filter = value is String ? '$field = "$value"' : '$field = $value';
    return getList(collection, filter: filter);
  }

  Future<bool> exists(String collection, String field, dynamic value) async {
    final record = await findRecord(collection, field, value);
    return record != null;
  }
}
