import 'dart:async';
import 'package:flutter/material.dart';
import '../data/database_service.dart';
import '../models/subscription_plan.dart';
import '../services/fedapay_service.dart';
import '../services/activation_code_service.dart';
import '../services/backend_service.dart';
import '../services/subscription_certificate.dart';
import '../screens/subscription/payment_success_screen.dart';

class SubscriptionProvider extends ChangeNotifier {
  final DatabaseService _db;
  String? _userId;

  Subscription _subscription = Subscription();
  bool _isLoading = false;
  bool _initialized = false;
  Timer? _expiryTimer;
  Timer? _pendingPollTimer;
  Timer? _backendRefreshTimer;

  int? _pendingTransactionId;
  PlanType? _pendingPlan;
  int _pendingExtraSecretaries = 0;
  bool _pendingIsAnnual = false;

  final Set<String> _activatedTransactionIds = <String>{};

  Future<void> Function({required int planType, required bool isAnnual, required DateTime expiryDate})? onSubscriptionActivated;

  String get _storageKey =>
      (_userId == null || _userId!.isEmpty) ? 'subscription_data' : 'subscription_data_$_userId';

  String get _trialUsedKey =>
      (_userId == null || _userId!.isEmpty) ? 'trial_used' : 'trial_used_$_userId';

  String get _pendingTxnKey =>
      (_userId == null || _userId!.isEmpty) ? 'pending_txn_id' : 'pending_txn_id_$_userId';

  String get _pendingPlanKey =>
      (_userId == null || _userId!.isEmpty) ? 'pending_plan' : 'pending_plan_$_userId';

  String get _pendingExtraKey =>
      (_userId == null || _userId!.isEmpty) ? 'pending_extra' : 'pending_extra_$_userId';

  String get _pendingAnnualKey =>
      (_userId == null || _userId!.isEmpty) ? 'pending_annual' : 'pending_annual_$_userId';

  SubscriptionProvider(this._db, [this._userId])
      : _subscription = Subscription();

  void setUserId(String? userId) {
    if (_userId == userId) {
      if (userId != null && userId.isNotEmpty) {
        BackendService.setStoreId(userId);
        refreshFromBackend();
      }
      return;
    }
    _userId = userId;
    _subscription = Subscription();
    _initialized = false;
    if (userId == null) {
      _backendRefreshTimer?.cancel();
      _backendRefreshTimer = null;
    } else {
      BackendService.setStoreId(userId);
      init();
    }
  }

  Future<void> init() async {
    if (_initialized) return;

    if (_userId != null) {
      try {
        await _loadFromPocketBase();
      } catch (_) {}
    }

    if (_subscription.startDate == null) {
      final raw = await _db.getSetting(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        try {
          _subscription = Subscription.fromJson(_parsePipeString(raw));
        } catch (_) {}
      }
    }

    if (_subscription.startDate == null) {
      final trialUsed = await _db.getSetting(_trialUsedKey);
      if (trialUsed == 'true') {
        _subscription.isActive = false;
        _subscription.planType = PlanType.soloStandard;
        _subscription.isTrial = false;
        _subscription.startDate = DateTime.now();
        _subscription.expiryDate = DateTime.now();
        _subscription.lastPaymentDate = DateTime.now();
      } else {
        _subscription.isActive = true;
        _subscription.isTrial = true;
        _subscription.startDate = DateTime.now();
        _subscription.expiryDate = DateTime.now().add(const Duration(days: 14));
        _subscription.lastPaymentDate = DateTime.now();
        _subscription.planType = PlanType.soloProMulti;
        await _db.setSetting(_trialUsedKey, 'true');
      }
      await _persist();
    } else {
      await _persist();
    }

    _initialized = true;
    notifyListeners();
    _startExpiryTimer();
    _startBackendRefresh();
    checkPendingTransaction().then((_) => _startPendingPolling());
  }

  /// Rafraîchit périodiquement l'abonnement depuis le serveur, afin que le
  /// blocage (web + mobile) se déclenche dès que l'échéance est modifiée
  /// ou atteinte côté administration.
  void _startBackendRefresh() {
    _backendRefreshTimer?.cancel();
    if (_userId == null) return;
    _backendRefreshTimer = Timer.periodic(const Duration(seconds: 90), (_) async {
      try {
        await _loadFromPocketBase();
        if (_subscription.startDate == null) return;
        notifyListeners();
      } catch (_) {
        if (await _loadFromCertificate()) notifyListeners();
      }
    });
  }

  void _startPendingPolling() {
    _pendingPollTimer?.cancel();
    _pendingPollTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      final rawId = await _db.getSetting(_pendingTxnKey);
      if (rawId == null || rawId.isEmpty) {
        _pendingPollTimer?.cancel();
        return;
      }
      await checkPendingTransaction();
    });
  }

  Future<void> _loadFromPocketBase() async {
    if (_userId == null || _userId!.isEmpty) return;
    try {
      final sub = await BackendService.getSubscription(storeId: _userId);
      if (sub != null && sub.isNotEmpty) {
        await _applyServer(sub);
      }
    } catch (e) {
      debugPrint('[Subscription] Erreur chargement backend: $e');
      // Serveur indisponible : droits lus dans le certificat signé (copie
      // Firebase / locale), impossible à falsifier.
      if (await _loadFromCertificate()) return;
      rethrow;
    }
  }

  /// Applique un abonnement renvoyé par le serveur (+ son certificat).
  Future<void> _applyServer(Map<String, dynamic> sub) async {
    _subscription = Subscription.fromJson(sub);
    final json = _subscription.toJson();
    await _db.setSetting(_storageKey, json.entries.map((e) => '${e.key}:${e.value}').join('|'));
    final cert = sub['certificate'];
    if (_userId != null && cert is String && cert.isNotEmpty) {
      final c = await SubscriptionCertificate.verify(cert, _userId!);
      if (c != null) {
        _appliedCertIssuedAt = c.issuedAt;
        await _db.setSetting(SubscriptionCertificate.settingKey(_userId!), cert);
      }
    }
  }

  DateTime? _appliedCertIssuedAt;

  /// Applique le dernier certificat connu (reçu du serveur ou via Firebase)
  /// s'il est valide et plus récent que l'état déjà appliqué.
  Future<bool> _loadFromCertificate() async {
    final id = _userId;
    if (id == null || id.isEmpty) return false;
    final c = await SubscriptionCertificate.verify(
        await _db.getSetting(SubscriptionCertificate.settingKey(id)), id);
    if (c == null) return false;
    if (_appliedCertIssuedAt != null && !c.issuedAt.isAfter(_appliedCertIssuedAt!)) {
      return true; // déjà appliqué
    }
    final start = _subscription.startDate;
    _subscription = Subscription.fromJson(c.toSubscriptionJson())..startDate = start ?? DateTime.now();
    _appliedCertIssuedAt = c.issuedAt;
    final json = _subscription.toJson();
    await _db.setSetting(_storageKey, json.entries.map((e) => '${e.key}:${e.value}').join('|'));
    return true;
  }

  void _startExpiryTimer() {
    _expiryTimer?.cancel();
    _expiryTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_subscription.isExpired) {
        notifyListeners();
      }
    });
  }

  Map<String, dynamic> _parsePipeString(String raw) {
    final map = <String, dynamic>{};
    for (final pair in raw.split('|')) {
      final idx = pair.indexOf(':');
      if (idx == -1) continue;
      final key = pair.substring(0, idx);
      final value = pair.substring(idx + 1);
      
      if (key == 'planType') {
        map[key] = int.tryParse(value) ?? 0;
      } else if (key == 'isActive' || key == 'autoRenew' || key == 'isAnnual' || key == 'isTrial') {
        map[key] = value == 'true';
      } else if (key == 'extraSecretariesCount') {
        map[key] = int.tryParse(value) ?? 0;
      } else if (value == 'null') {
        map[key] = null;
      } else {
        map[key] = value;
      }
    }
    return map;
  }

  Future<void> _persist() async {
    final json = _subscription.toJson();
    final pipeStr = json.entries.map((e) => '${e.key}:${e.value}').join('|');
    await _db.setSetting(_storageKey, pipeStr);
    // Pas d'envoi au serveur : seul le serveur décide d'un abonnement
    // (administration, paiement vérifié, code d'activation).
  }

  /// Repousse l'abonnement local vers le backend (utile quand le serveur
  /// n'a pas encore de fiche abonnement pour la boutique).
  Future<void> refreshFromBackend() async {
    if (_userId == null || _userId!.isEmpty) return;
    await _loadFromPocketBase();
    notifyListeners();
  }

  /// Conservé pour compatibilité : l'abonnement n'est plus envoyé par
  /// l'application, on relit simplement l'état du serveur.
  Future<void> pushToBackend() async {
    try {
      await refreshFromBackend();
    } catch (_) {}
  }

  /// Dernière erreur d'activation (paiement ou code) renvoyée par le serveur.
  String? lastActivationError;

  Subscription get subscription => _subscription;
  bool get isLoading => _isLoading;
  bool get isInitialized => _initialized;
  bool get isActive => _subscription.isActive && !_subscription.isExpired;

  String get planLabel {
    switch (_subscription.planType) {
      case PlanType.soloStandard:
        return 'Solo Standard';
      case PlanType.soloPro:
        return 'Solo Pro';
      case PlanType.soloProDb:
        return 'Solo Pro DB';
      case PlanType.soloProMulti:
        return 'Solo Pro Multi';
    }
  }

  bool get canAddSecretary {
    if (_subscription.planType == PlanType.soloStandard) return false;
    if (_subscription.planType == PlanType.soloPro) return false;
    return true;
  }

  int get maxSecretaries {
    switch (_subscription.planType) {
      case PlanType.soloStandard:
        return 0;
      case PlanType.soloPro:
        return 0;
      case PlanType.soloProDb:
        return 1;
      case PlanType.soloProMulti:
        return 4 + _subscription.extraSecretariesCount;
    }
  }

  int limitForRole(String role) {
    switch (_subscription.planType) {
      case PlanType.soloStandard:
      case PlanType.soloPro:
        return 0;
      case PlanType.soloProDb:
        return 1;
      case PlanType.soloProMulti:
        return 4 + _subscription.extraSecretariesCount;
    }
  }

  bool canAccess(String feature) {
    switch (_subscription.planType) {
      case PlanType.soloStandard:
        return _baseFeatures.contains(feature);
      case PlanType.soloPro:
        return _baseFeatures.contains(feature) || _proFeatures.contains(feature);
      case PlanType.soloProDb:
      case PlanType.soloProMulti:
        return true;
    }
  }

  static const Set<String> _baseFeatures = {
    'products',
    'clients',
    'reports',
    'stock',
    'settings',
    'pos',
  };

  static const Set<String> _proFeatures = {
    'orders',
  };

  Future<ActivationCodeResult> activateWithCode(String code, String storeId) async {
    _isLoading = true;
    notifyListeners();

    ActivationCodeResult result;
    try {
      final data = await BackendService.redeemActivationCode(code);
      final sub = data?['subscription'];
      if (sub is Map<String, dynamic>) await _applyServer(sub);
      result = ActivationCodeResult(
        success: true,
        message: data?['message']?.toString(),
        planType: _subscription.planType.name,
      );
    } on BackendException catch (e) {
      result = ActivationCodeResult(success: false, message: e.message);
    } catch (_) {
      result = ActivationCodeResult(success: false, message: 'Erreur de connexion au serveur');
    }

    _isLoading = false;
    notifyListeners();
    return result;
  }

  Future<bool> activateSubscription(PlanType planType,
      {int extraSecretaries = 0, bool isAnnual = false, String? txnId}) async {
    if (txnId != null) {
      if (_activatedTransactionIds.contains(txnId)) {
        _isLoading = false;
        notifyListeners();
        return true;
      }
      _activatedTransactionIds.add(txnId);
    }
    _isLoading = true;
    lastActivationError = null;
    notifyListeners();

    final txn = int.tryParse(txnId ?? '');
    if (txn == null || txn <= 0) {
      // Pas de paiement à faire vérifier : on relit simplement le serveur.
      try {
        await refreshFromBackend();
      } catch (_) {}
      _isLoading = false;
      notifyListeners();
      return isActive;
    }
    try {
      final sub = await BackendService.activatePaidSubscription(
        transactionId: txn,
        planType: planType.index,
        isAnnual: isAnnual,
        extraSecretaries: extraSecretaries,
      );
      if (sub != null) await _applyServer(sub);
    } catch (e) {
      _activatedTransactionIds.remove(txnId);
      lastActivationError = e is BackendException ? e.message : 'Serveur injoignable, nouvel essai automatique';
      _isLoading = false;
      notifyListeners();
      return false;
    }

    if (onSubscriptionActivated != null) {
      await onSubscriptionActivated!(
        planType: planType.index,
        isAnnual: isAnnual,
        expiryDate: _subscription.expiryDate!,
      );
    }

    _isLoading = false;
    notifyListeners();
    return true;
  }

  Future<bool> renewSubscription() async {
    _isLoading = true;
    notifyListeners();

    // Un renouvellement passe par un paiement vérifié par le serveur.
    try {
      await refreshFromBackend();
    } catch (_) {}

    _isLoading = false;
    notifyListeners();
    return true;
  }

  Future<bool> validateActivationCode(String code) async {
    final result = await activateWithCode(code, _userId ?? '');
    return result.success;
  }

  Future<void> payWithFedaPay({
    required BuildContext context,
    required PlanType upgradeTo,
    String? customerName,
    String? customerPhone,
    String? customerEmail,
    int extraSecretaries = 0,
    bool isAnnual = false,
  }) async {
    _isLoading = true;
    notifyListeners();

    try {
      final plan = SubscriptionPlan.fromType(upgradeTo);
      final baseFee = isAnnual ? plan.annualFee : plan.monthlyFee;
      final amount = baseFee + (extraSecretaries * plan.extraSecretaryFee);

      final fedaResult = await FedaPayService.createTransaction(
        amount: amount,
        description: 'Abonnement ${isAnnual ? "6 mois" : "mensuel"} - ${upgradeTo.name}',
        customerName: customerName ?? '',
        customerPhone: customerPhone ?? '',
        customerEmail: customerEmail,
        redirectUrl: FedaPayConfig.redirectUrl,
      );

      _isLoading = false;
      notifyListeners();

      if (!fedaResult.success || fedaResult.paymentUrl == null || fedaResult.paymentUrl!.isEmpty) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(fedaResult.message ?? 'Erreur lors de la creation du paiement'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      final txnId = fedaResult.transactionId ?? 0;

      _pendingTransactionId = txnId;
      _pendingPlan = upgradeTo;
      _pendingExtraSecretaries = extraSecretaries;
      _pendingIsAnnual = isAnnual;

      await _db.setSetting(_pendingTxnKey, txnId.toString());
      await _db.setSetting(_pendingPlanKey, upgradeTo.index.toString());
      await _db.setSetting(_pendingExtraKey, extraSecretaries.toString());
      await _db.setSetting(_pendingAnnualKey, isAnnual.toString());

      await FedaPayService.openPaymentUrl(fedaResult.paymentUrl!);

      if (txnId > 0 && context.mounted) {
        _pollPaymentStatus(context, txnId, upgradeTo, extraSecretaries, isAnnual);
      }
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur de paiement: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> checkPendingTransaction({BuildContext? context}) async {
    if (_pendingTransactionId == null) {
      final rawId = await _db.getSetting(_pendingTxnKey);
      if (rawId != null && rawId.isNotEmpty) {
        _pendingTransactionId = int.tryParse(rawId);
        final rawPlan = await _db.getSetting(_pendingPlanKey);
        _pendingPlan = rawPlan != null ? PlanType.values[int.tryParse(rawPlan) ?? 0] : null;
        final rawExtra = await _db.getSetting(_pendingExtraKey);
        _pendingExtraSecretaries = int.tryParse(rawExtra ?? '') ?? 0;
        final rawAnnual = await _db.getSetting(_pendingAnnualKey);
        _pendingIsAnnual = rawAnnual == 'true';
      }
    }

    final txnId = _pendingTransactionId;
    if (txnId == null || txnId == 0) return;

    final status = await FedaPayService.checkPaymentStatus(txnId);

    if (status == 'approved') {
      final planType = _pendingPlan ?? PlanType.soloStandard;
      final isAnnual = _pendingIsAnnual;
      final extraSecretaries = _pendingExtraSecretaries;

      final ok = await activateSubscription(
        planType,
        extraSecretaries: extraSecretaries,
        isAnnual: isAnnual,
        txnId: txnId.toString(),
      );
      if (!ok) return; // réessayé plus tard (paiement conservé)
      _pendingTransactionId = null;
      _pendingPlan = null;
      _pendingExtraSecretaries = 0;
      _pendingIsAnnual = false;
      await _db.setSetting(_pendingTxnKey, '');
      await _db.setSetting(_pendingPlanKey, '');
      await _db.setSetting(_pendingExtraKey, '');
      await _db.setSetting(_pendingAnnualKey, '');
      _pendingPollTimer?.cancel();

      if (context != null && context.mounted) {
        final plan = SubscriptionPlan.fromType(planType);
        final baseFee = isAnnual ? plan.annualFee : plan.monthlyFee;
        final amount = baseFee + (extraSecretaries * plan.extraSecretaryFee);

        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => PaymentSuccessScreen(
              planName: plan.name,
              amount: amount,
              isAnnual: isAnnual,
              expiryDate: subscription.expiryDate,
            ),
          ),
        );
      }
    }
  }

  Future<bool> checkPendingAndNavigate(BuildContext context) async {
    await checkPendingTransaction(context: context);
    return _pendingTransactionId == null;
  }

  void _pollPaymentStatus(BuildContext context, int txnId, PlanType plan,
      int extraSecretaries, bool isAnnual) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _PaymentCheckDialog(
        txnId: txnId,
        prov: this,
        planType: plan,
        extraSecretaries: extraSecretaries,
        isAnnual: isAnnual,
      ),
    );
  }
}

class _PaymentCheckDialog extends StatefulWidget {
  final int txnId;
  final SubscriptionProvider prov;
  final PlanType planType;
  final int extraSecretaries;
  final bool isAnnual;

  const _PaymentCheckDialog({
    required this.txnId,
    required this.prov,
    required this.planType,
    required this.extraSecretaries,
    required this.isAnnual,
  });

  @override
  State<_PaymentCheckDialog> createState() => _PaymentCheckDialogState();
}

class _PaymentCheckDialogState extends State<_PaymentCheckDialog> {
  String _status = 'pending';
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    for (var i = 0; i < 60; i++) {
      if (!mounted) return;
      final status = await FedaPayService.checkPaymentStatus(widget.txnId);
      if (!mounted) return;
      setState(() => _status = status ?? 'pending');

      if (status == 'approved') {
        final ok = await widget.prov.activateSubscription(
          widget.planType,
          extraSecretaries: widget.extraSecretaries,
          isAnnual: widget.isAnnual,
          txnId: widget.txnId.toString(),
        );
        if (!ok) {
          // Paiement conservé : il sera de nouveau présenté au serveur.
          if (mounted) {
            setState(() {
              _checking = false;
              _status = widget.prov.lastActivationError ?? 'activation en attente';
            });
          }
          return;
        }
        setState(() => _checking = false);
        widget.prov._pendingTransactionId = null;
        await widget.prov._db.setSetting(widget.prov._pendingTxnKey, '');
        await widget.prov._db.setSetting(widget.prov._pendingPlanKey, '');
        await widget.prov._db.setSetting(widget.prov._pendingExtraKey, '');
        await widget.prov._db.setSetting(widget.prov._pendingAnnualKey, '');

        if (mounted) {
          final plan = SubscriptionPlan.fromType(widget.planType);
          final baseFee = widget.isAnnual ? plan.annualFee : plan.monthlyFee;
          final amount = baseFee + (widget.extraSecretaries * plan.extraSecretaryFee);

          Navigator.of(context).pop();
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => PaymentSuccessScreen(
                planName: plan.name,
                amount: amount,
                isAnnual: widget.isAnnual,
                expiryDate: widget.prov.subscription.expiryDate,
              ),
            ),
          );
        }
        return;
      }

      if (status == 'failed' || status == 'canceled' || status == 'declined') {
        setState(() => _checking = false);
        return;
      }

      await Future.delayed(const Duration(seconds: 4));
    }
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_checking) ...[
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            const Text('Verification du paiement...'),
          ] else if (_status == 'approved') ...[
            const Icon(Icons.check_circle, color: Colors.green, size: 48),
            const SizedBox(height: 16),
            const Text('Paiement confirme!', style: TextStyle(fontWeight: FontWeight.bold)),
          ] else ...[
            const Icon(Icons.error_outline, color: Colors.red, size: 48),
            const SizedBox(height: 16),
            Text('Paiement: $_status'),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fermer'),
        ),
      ],
    );
  }
}
