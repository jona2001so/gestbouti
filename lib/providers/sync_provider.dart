import 'dart:async';
import 'package:flutter/material.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import '../services/sync_service.dart';
import '../services/license_service.dart';
import 'auth_provider.dart';
import 'subscription_provider.dart';

enum SyncStatus { syncing, completed, error, offline }

class SyncProvider extends ChangeNotifier {
  final SyncService _syncService;
  final AuthProvider? _authProvider;
  final LicenseService? _licenseService;
  SubscriptionProvider? _subProvider;
  SyncStatus _status = SyncStatus.offline;
  DateTime? _lastSyncAt;
  String? _lastError;
  int _failedAttempts = 0;
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  Timer? _periodicTimer;
  Timer? _retryTimer;
  Timer? _autoSaveTimer;

  static const Duration _syncInterval = Duration(minutes: 2);
  static const Duration _autoSaveDelay = Duration(seconds: 5);
  static const Duration _retryBase = Duration(seconds: 30);
  static const int _maxRetries = 6;

  SyncProvider(this._syncService, [this._authProvider, this._licenseService]) {
    _initConnectivity();
    _startPeriodicSync();
  }

  SyncStatus get status => _status;
  DateTime? get lastSyncAt => _lastSyncAt;
  String? get lastError => _lastError;
  int get failedAttempts => _failedAttempts;
  bool get retryScheduled => _retryTimer?.isActive ?? false;

  bool get _canSync {
    if (_subProvider == null) return true;
    return _subProvider!.canAccess('cloud_backup');
  }

  void setSubscriptionProvider(SubscriptionProvider sub) {
    _subProvider = sub;
  }

  String get statusLabel {
    switch (_status) {
      case SyncStatus.syncing:
        return 'Synchronisation en cours…';
      case SyncStatus.completed:
        return 'Sauvegardé';
      case SyncStatus.error:
        return 'Erreur de synchronisation';
      case SyncStatus.offline:
        return 'Hors ligne';
    }
  }

  void _initConnectivity() {
    _subscription = Connectivity().onConnectivityChanged.listen(
      (List<ConnectivityResult> result) {
        if (result.contains(ConnectivityResult.none)) {
          _status = SyncStatus.offline;
          _periodicTimer?.cancel();
          _retryTimer?.cancel();
          notifyListeners();
        } else {
          _startPeriodicSync();
          // Tenter l'auto-enregistrement si données locales sans session serveur
          _tryAutoRegisterOnReconnect();
          triggerSync();
        }
      },
    );
  }

  Future<void> _tryAutoRegisterOnReconnect() async {
    if (_authProvider == null) return;
    final auth = _authProvider!;
    // Si données locales mais pas de session serveur, tenter auto-enregistrement
    if (auth.hasLocalData && auth.config.configured && !auth.isLoggedIn) {
      print('[SYNC] Connexion rétablie → tentative auto-enregistrement...');
      await auth.tryAutoRegisterAndSync();
    }
  }

  void _startPeriodicSync() {
    _periodicTimer?.cancel();
    _periodicTimer = Timer.periodic(_syncInterval, (_) {
      if (_status != SyncStatus.syncing && !retryScheduled) {
        triggerSync();
      }
    });
  }

  void _scheduleRetry() {
    _retryTimer?.cancel();
    if (_failedAttempts > _maxRetries) {
      _retryTimer = Timer(_syncInterval, () => triggerSync());
      return;
    }
    final seconds = _retryBase.inSeconds * (1 << (_failedAttempts - 1));
    final capped =
        seconds > _syncInterval.inSeconds ? _syncInterval.inSeconds : seconds;
    _retryTimer = Timer(Duration(seconds: capped), () => triggerSync());
  }

  Future<void> triggerSync() async {
    if (!_canSync) {
      _retryTimer?.cancel();
      _status = SyncStatus.offline;
      _lastError = 'Votre abonnement ne permet pas la sauvegarde cloud';
      notifyListeners();
      return;
    }
    final isLoggedIn = _authProvider?.isLoggedIn ?? false;
    final authStoreId = _authProvider?.config.storeId ?? '';
    if (authStoreId.isNotEmpty) {
      _syncService.setStoreId(authStoreId);
    }

    if (!_syncService.isAvailable || !isLoggedIn || authStoreId.isEmpty) {
      _retryTimer?.cancel();
      _status = SyncStatus.offline;
      _lastError = 'Connexion requise pour synchroniser';
      notifyListeners();
      return;
    }

    _status = SyncStatus.syncing;
    notifyListeners();
    try {
      await _syncService.fullBidirectionalSync();
      if (_syncService.lastError != null) {
        _onSyncFailed(_syncService.lastError!);
        return;
      }
      // Synchroniser l'abonnement depuis le serveur (source de vérité), puis
      // envoyer au serveur uniquement s'il n'en possède pas encore.
      await _subProvider?.refreshFromBackend();
      await _subProvider?.pushToBackend();
      if (_licenseService != null) {
        await _licenseService.sendHeartbeat();
      }
      _lastSyncAt = DateTime.now();
      _failedAttempts = 0;
      _lastError = null;
      _retryTimer?.cancel();
      _status = SyncStatus.completed;
    } catch (e) {
      _onSyncFailed(e.toString());
      return;
    }
    notifyListeners();
  }

  void _onSyncFailed(String error) {
    _status = SyncStatus.error;
    _lastError = error;
    _failedAttempts++;
    notifyListeners();
    _scheduleRetry();
  }

  /// Déclenche une sauvegarde différée (débouncée) après une écriture locale,
  /// si l'utilisateur est connecté.
  void notifyDataChanged() {
    if (!_canSync) return;
    final isLoggedIn = _authProvider?.isLoggedIn ?? false;
    final authStoreId = _authProvider?.config.storeId ?? '';
    if (!isLoggedIn ||
        authStoreId.isEmpty ||
        !_syncService.isAvailable ||
        _status == SyncStatus.syncing) {
      return;
    }
    _autoSaveTimer?.cancel();
    _autoSaveTimer = Timer(_autoSaveDelay, triggerSync);
  }

  @override
  void dispose() {
    _periodicTimer?.cancel();
    _retryTimer?.cancel();
    _autoSaveTimer?.cancel();
    _subscription?.cancel();
    super.dispose();
  }
}