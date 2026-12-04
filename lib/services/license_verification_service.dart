import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/license_token.dart';
import '../data/database_service.dart';
import 'backend_service.dart';

class LicenseVerificationService {
  static const String _tokenKey = 'license_token';
  static const String _lastActionKey = 'last_action_date';
  static const String _secretKey = 'gb-license-secret-2026';
  static const String _activationEndpoint = '/api/license/activate';
  static const String _verifyEndpoint = '/api/license/verify';
  static const String _offlineActivateEndpoint = '/api/license/offline-activate';

  final DatabaseService _db;
  LicenseToken? _currentToken;
  Timer? _verificationTimer;

  LicenseVerificationService(this._db);

  LicenseToken? get currentToken => _currentToken;
  bool get isLicenseValid => _currentToken != null && !_currentToken!.isExpired;

  Future<void> init() async {
    await _loadToken();
    _startPeriodicVerification();
  }

  Future<void> _loadToken() async {
    try {
      final tokenJson = await _db.getSetting(_tokenKey);
      if (tokenJson != null && tokenJson.isNotEmpty) {
        _currentToken = LicenseToken.fromJson(jsonDecode(tokenJson));
      }
    } catch (_) {}
  }

  Future<void> _saveToken() async {
    if (_currentToken != null) {
      await _db.setSetting(_tokenKey, jsonEncode(_currentToken!.toJson()));
    }
  }

  Future<LicenseVerificationResult> verify() async {
    if (_currentToken == null) {
      return LicenseVerificationResult(
        status: LicenseStatus.notActivated,
        message: 'Licence non activée',
        canAccess: false,
      );
    }

    if (_currentToken!.isExpired) {
      return LicenseVerificationResult(
        status: LicenseStatus.expired,
        message: 'Abonnement expiré le ${_formatDate(_currentToken!.expirationDate)}',
        canAccess: false,
        expirationDate: _currentToken!.expirationDate,
      );
    }

    final antiTamperingResult = await _checkAntiTampering();
    if (!antiTamperingResult.isValid) {
      return LicenseVerificationResult(
        status: LicenseStatus.clockTampered,
        message: antiTamperingResult.message,
        canAccess: false,
      );
    }

    if (_currentToken!.isExpiringSoon) {
      await recordAction();
      return LicenseVerificationResult(
        status: LicenseStatus.expiringSoon,
        message: 'Expire dans ${_currentToken!.daysRemaining} jours',
        canAccess: true,
        expirationDate: _currentToken!.expirationDate,
      );
    }

    await recordAction();
    return LicenseVerificationResult(
      status: LicenseStatus.active,
      message: 'Licence active',
      canAccess: true,
      expirationDate: _currentToken!.expirationDate,
    );
  }

  Future<AntiTamperingResult> _checkAntiTampering() async {
    final lastActionDateStr = await _db.getSetting(_lastActionKey);
    if (lastActionDateStr == null || lastActionDateStr.isEmpty) {
      return AntiTamperingResult(isValid: true, message: '');
    }

    final lastActionDate = DateTime.tryParse(lastActionDateStr);
    if (lastActionDate == null) {
      return AntiTamperingResult(isValid: true, message: '');
    }

    final now = DateTime.now();
    if (now.isBefore(lastActionDate)) {
      return AntiTamperingResult(
        isValid: false,
        message: 'Incohérence d\'horloge détectée. Veuillez régler la date exacte de votre appareil ou vous connecter à Internet pour débloquer.',
      );
    }

    return AntiTamperingResult(isValid: true, message: '');
  }

  Future<void> recordAction() async {
    await _db.setSetting(_lastActionKey, DateTime.now().toIso8601String());
  }

  Future<LicenseActivationResult> activateOnline({
    required String storeId,
    required String displayId,
    required int planType,
    required bool isAnnual,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('${BackendService.baseUrl}$_activationEndpoint'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'storeId': storeId,
          'displayId': displayId,
          'planType': planType,
          'isAnnual': isAnnual,
        }),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          final tokenData = data['token'];
          _currentToken = LicenseToken.fromJson(tokenData);
          await _saveToken();
          await recordAction();
          return LicenseActivationResult(
            success: true,
            message: 'Licence activée avec succès',
            token: _currentToken,
          );
        }
        return LicenseActivationResult(
          success: false,
          message: data['message'] ?? 'Erreur d\'activation',
        );
      }
      return LicenseActivationResult(
        success: false,
        message: 'Erreur de connexion au serveur',
      );
    } catch (e) {
      return LicenseActivationResult(
        success: false,
        message: 'Pas de connexion Internet',
      );
    }
  }

  Future<LicenseActivationResult> activateOffline(String activationCode) async {
    try {
      final response = await http.post(
        Uri.parse('${BackendService.baseUrl}$_offlineActivateEndpoint'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'activationCode': activationCode,
          'storeId': _currentToken?.storeId ?? '',
          'displayId': _currentToken?.displayId ?? '',
        }),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          final tokenData = data['token'];
          _currentToken = LicenseToken.fromJson(tokenData);
          await _saveToken();
          await recordAction();
          return LicenseActivationResult(
            success: true,
            message: 'Licence activée avec succès',
            token: _currentToken,
          );
        }
        return LicenseActivationResult(
          success: false,
          message: data['message'] ?? 'Code d\'activation invalide',
        );
      }
      return LicenseActivationResult(
        success: false,
        message: 'Erreur de connexion au serveur',
      );
    } catch (e) {
      return _activateOfflineLocal(activationCode);
    }
  }

  Future<LicenseActivationResult> _activateOfflineLocal(String activationCode) async {
    if (activationCode.length != 19) {
      return LicenseActivationResult(
        success: false,
        message: 'Format de code invalide',
      );
    }

    final parts = activationCode.split('-');
    if (parts.length != 4 || parts[0] != 'GB') {
      return LicenseActivationResult(
        success: false,
        message: 'Format de code invalide',
      );
    }

    final codeChecksum = activationCode.replaceAll('-', '');
    if (codeChecksum.length != 16) {
      return LicenseActivationResult(
        success: false,
        message: 'Format de code invalide',
      );
    }

    final now = DateTime.now();
    int daysToAdd = 14;
    final thirdPart = parts[2];
    if (thirdPart.startsWith('90')) {
      daysToAdd = 90;
    } else if (thirdPart.startsWith('18')) {
      daysToAdd = 180;
    } else if (thirdPart.startsWith('36')) {
      daysToAdd = 365;
    }

    final newExpiration = now.add(Duration(days: daysToAdd));
    final signature = LicenseToken.generateSignature(
      _currentToken?.storeId ?? 'offline',
      newExpiration,
      _secretKey,
    );

    _currentToken = LicenseToken(
      storeId: _currentToken?.storeId ?? 'offline',
      displayId: _currentToken?.displayId ?? 'offline',
      activationDate: now,
      expirationDate: newExpiration,
      signature: signature,
      planType: _currentToken?.planType ?? 3,
      isAnnual: daysToAdd >= 180,
    );

    await _saveToken();
    await recordAction();

    return LicenseActivationResult(
      success: true,
      message: 'Licence activée hors-ligne pour 14 jours',
      token: _currentToken,
    );
  }

  Future<LicenseVerificationResult> checkRenewal() async {
    if (_currentToken == null) {
      return LicenseVerificationResult(
        status: LicenseStatus.notActivated,
        message: 'Licence non activée',
        canAccess: false,
      );
    }

    try {
      final response = await http.post(
        Uri.parse('${BackendService.baseUrl}$_verifyEndpoint'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'storeId': _currentToken!.storeId,
          'displayId': _currentToken!.displayId,
        }),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true && data['token'] != null) {
          _currentToken = LicenseToken.fromJson(data['token']);
          await _saveToken();
          await recordAction();
          return LicenseVerificationResult(
            status: LicenseStatus.active,
            message: 'Licence renouvelée',
            canAccess: true,
            expirationDate: _currentToken!.expirationDate,
          );
        }
      }
    } catch (_) {}

    return LicenseVerificationResult(
      status: LicenseStatus.expired,
      message: 'Abonnement expiré',
      canAccess: false,
      expirationDate: _currentToken!.expirationDate,
    );
  }

  void _startPeriodicVerification() {
    _verificationTimer?.cancel();
    _verificationTimer = Timer.periodic(const Duration(hours: 1), (_) {
      verify();
    });
  }

  String _formatDate(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  void dispose() {
    _verificationTimer?.cancel();
  }
}

enum LicenseStatus {
  notActivated,
  active,
  expiringSoon,
  expired,
  clockTampered,
}

class LicenseVerificationResult {
  final LicenseStatus status;
  final String message;
  final bool canAccess;
  final DateTime? expirationDate;

  LicenseVerificationResult({
    required this.status,
    required this.message,
    required this.canAccess,
    this.expirationDate,
  });
}

class LicenseActivationResult {
  final bool success;
  final String message;
  final LicenseToken? token;

  LicenseActivationResult({
    required this.success,
    required this.message,
    this.token,
  });
}

class AntiTamperingResult {
  final bool isValid;
  final String message;

  AntiTamperingResult({
    required this.isValid,
    required this.message,
  });
}
