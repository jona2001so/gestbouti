import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/license.dart';
import '../data/database_service.dart';
import 'backend_service.dart';

class LicenseService {
  static const String _licenseKey = 'local_license';
  static const String _heartbeatEndpoint = '/api/heartbeat';
  static const String _registerEndpoint = '/api/register';
  static const int _defaultGraceDays = 7;

  final DatabaseService _db;
  License? _currentLicense;
  Timer? _heartbeatTimer;
  bool _isRegistered = false;

  LicenseService(this._db);

  License? get currentLicense => _currentLicense;
  bool get isRegistered => _isRegistered;
  bool get isLicenseValid {
    if (_currentLicense == null) return false;
    return !_currentLicense!.isExpired &&
           !_currentLicense!.isTampered &&
           _currentLicense!.isWithinGracePeriod;
  }

  String get licenseStatus {
    if (_currentLicense == null) return 'NOT_REGISTERED';
    return _currentLicense!.status;
  }

  Future<void> init() async {
    await _loadLicense();
    _startHeartbeat();
  }

  Future<void> _loadLicense() async {
    try {
      final licenseJson = await _db.getSetting(_licenseKey);
      if (licenseJson != null && licenseJson.isNotEmpty) {
        _currentLicense = License.fromJson(jsonDecode(licenseJson));
        _isRegistered = true;
      }
    } catch (_) {}
  }

  Future<void> _saveLicense() async {
    if (_currentLicense != null) {
      await _db.setSetting(_licenseKey, jsonEncode(_currentLicense!.toJson()));
    }
  }

  Future<bool> register({
    required String storeId,
    required String displayId,
    required String storeName,
    required String adminPhone,
    required int planType,
    required bool isAnnual,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('${BackendService.baseUrl}$_registerEndpoint'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'storeId': storeId,
          'displayId': displayId,
          'storeName': storeName,
          'adminPhone': adminPhone,
          'planType': planType,
          'isAnnual': isAnnual,
        }),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          final serverTime = DateTime.parse(data['serverTime'] ?? DateTime.now().toIso8601String());
          final expiresAt = DateTime.parse(data['expiresAt'] ?? DateTime.now().add(const Duration(days: 14)).toIso8601String());
          final licenseKey = data['licenseKey'] ?? '';

          _currentLicense = License(
            storeId: storeId,
            displayId: displayId,
            storeName: storeName,
            adminPhone: adminPhone,
            licenseKey: licenseKey,
            issuedAt: DateTime.now(),
            expiresAt: expiresAt,
            serverTimeAtIssue: serverTime,
            planType: planType,
            isAnnual: isAnnual,
            checksum: License.generateChecksum(storeId, licenseKey, expiresAt),
            isCloudUser: true,
            lastHeartbeat: DateTime.now(),
            offlineGraceDays: _defaultGraceDays,
          );

          await _saveLicense();
          _isRegistered = true;
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  Future<void> sendHeartbeat() async {
    if (_currentLicense == null) return;

    try {
      final response = await http.post(
        Uri.parse('${BackendService.baseUrl}$_heartbeatEndpoint'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'storeId': _currentLicense!.storeId,
          'displayId': _currentLicense!.displayId,
          'licenseKey': _currentLicense!.licenseKey,
          'deviceTime': DateTime.now().toIso8601String(),
          'appVersion': '1.0.0',
        }),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          final serverTime = DateTime.parse(data['serverTime'] ?? DateTime.now().toIso8601String());
          final expiresAt = data['expiresAt'] != null
              ? DateTime.parse(data['expiresAt'])
              : _currentLicense!.expiresAt;
          final isCloudUser = data['isCloudUser'] ?? _currentLicense!.isCloudUser;
          final graceDays = data['graceDays'] ?? _currentLicense!.offlineGraceDays;

          final drift = DateTime.now().difference(serverTime).inHours.abs();
          if (drift > 48) {
            _currentLicense = _currentLicense!.copyWith(
              lastHeartbeat: DateTime.now(),
            );
            await _saveLicense();
            return;
          }

          _currentLicense = License(
            storeId: _currentLicense!.storeId,
            displayId: _currentLicense!.displayId,
            storeName: _currentLicense!.storeName,
            adminPhone: _currentLicense!.adminPhone,
            licenseKey: _currentLicense!.licenseKey,
            issuedAt: _currentLicense!.issuedAt,
            expiresAt: expiresAt,
            serverTimeAtIssue: serverTime,
            planType: _currentLicense!.planType,
            isAnnual: _currentLicense!.isAnnual,
            checksum: License.generateChecksum(_currentLicense!.storeId, _currentLicense!.licenseKey, expiresAt),
            isCloudUser: isCloudUser,
            lastHeartbeat: DateTime.now(),
            offlineGraceDays: graceDays,
          );

          await _saveLicense();
        }
      }
    } catch (_) {}
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(hours: 6), (_) {
      sendHeartbeat();
    });
  }

  Future<LicenseValidation> validate() async {
    if (_currentLicense == null) {
      return LicenseValidation(
        isValid: false,
        status: 'NOT_REGISTERED',
        message: 'Licence non enregistrée',
        requiresInternet: true,
      );
    }

    if (_currentLicense!.isTampered) {
      return LicenseValidation(
        isValid: false,
        status: 'TAMPERED',
        message: 'Modification de date détectée. Connectez-vous à Internet.',
        requiresInternet: true,
        blocked: true,
      );
    }

    if (_currentLicense!.isExpired) {
      return LicenseValidation(
        isValid: false,
        status: 'EXPIRED',
        message: 'Abonnement expiré. Renouvelez ou connectez-vous à Internet.',
        requiresInternet: true,
      );
    }

    if (!_currentLicense!.isWithinGracePeriod) {
      return LicenseValidation(
        isValid: false,
        status: 'GRACE_EXPIRED',
        message: 'Connexion Internet requise pour vérifier la licence.',
        requiresInternet: true,
      );
    }

    if (_currentLicense!.isExpiringSoon) {
      return LicenseValidation(
        isValid: true,
        status: 'EXPIRING_SOON',
        message: 'Expire dans ${_currentLicense!.daysRemaining} jours',
        requiresInternet: false,
      );
    }

    return LicenseValidation(
      isValid: true,
      status: 'ACTIVE',
      message: 'Licence active',
      requiresInternet: false,
    );
  }

  void dispose() {
    _heartbeatTimer?.cancel();
  }
}

class LicenseValidation {
  final bool isValid;
  final String status;
  final String message;
  final bool requiresInternet;
  final bool blocked;

  LicenseValidation({
    required this.isValid,
    required this.status,
    required this.message,
    this.requiresInternet = false,
    this.blocked = false,
  });
}
