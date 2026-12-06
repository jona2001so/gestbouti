import 'dart:convert';

import 'package:cryptography/cryptography.dart';

/// Certificat d'abonnement signé par le serveur (Ed25519).
///
/// Format : base64url(JSON) + "." + base64url(signature). Il est rangé dans
/// Firebase pour que tous les appareils de la boutique connaissent leurs
/// droits même si le serveur est en panne. Sans la clé privée du serveur,
/// impossible de le modifier ou d'en fabriquer un.
class SubscriptionCertificate {
  /// Clé publique du serveur (la clé privée ne quitte jamais le serveur).
  static const _publicKeyB64 = 'sDO4dE6K9ixG83SvfqfPF59eHf49peiTyymeKgE4iwM=';

  final String raw;
  final String storeId;
  final bool isActive;
  final int planType;
  final bool isAnnual;
  final bool isTrial;
  final int extraSecretariesCount;
  final DateTime? expiryDate;
  final DateTime issuedAt;

  SubscriptionCertificate._(
    this.raw, {
    required this.storeId,
    required this.isActive,
    required this.planType,
    required this.isAnnual,
    required this.isTrial,
    required this.extraSecretariesCount,
    required this.expiryDate,
    required this.issuedAt,
  });

  static List<int> _b64url(String s) => base64Url.decode(base64Url.normalize(s));

  static int _int(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

  /// Vérifie la signature et la boutique. Retourne null si invalide.
  static Future<SubscriptionCertificate?> verify(String? cert, String storeId) async {
    if (cert == null || cert.isEmpty || storeId.isEmpty) return null;
    final dot = cert.indexOf('.');
    if (dot <= 0) return null;
    final payloadB64 = cert.substring(0, dot);
    try {
      final ok = await Ed25519().verify(
        utf8.encode(payloadB64),
        signature: Signature(
          _b64url(cert.substring(dot + 1)),
          publicKey: SimplePublicKey(base64.decode(_publicKeyB64), type: KeyPairType.ed25519),
        ),
      );
      if (!ok) return null;
      final m = jsonDecode(utf8.decode(_b64url(payloadB64))) as Map<String, dynamic>;
      if ('${m['storeId']}' != storeId) return null;
      final exp = _int(m['expiryDate']);
      return SubscriptionCertificate._(
        cert,
        storeId: storeId,
        isActive: m['isActive'] == true,
        planType: _int(m['planType']),
        isAnnual: m['isAnnual'] == true,
        isTrial: m['isTrial'] == true,
        extraSecretariesCount: _int(m['extraSecretariesCount']),
        expiryDate: exp > 0 ? DateTime.fromMillisecondsSinceEpoch(exp) : null,
        issuedAt: DateTime.fromMillisecondsSinceEpoch(_int(m['issuedAt'])),
      );
    } catch (_) {
      return null;
    }
  }

  /// Même contenu (hors date d'émission) : sert à éviter des écritures
  /// Firebase inutiles à chaque rafraîchissement.
  bool sameRights(SubscriptionCertificate o) =>
      isActive == o.isActive &&
      planType == o.planType &&
      isAnnual == o.isAnnual &&
      isTrial == o.isTrial &&
      extraSecretariesCount == o.extraSecretariesCount &&
      expiryDate?.millisecondsSinceEpoch == o.expiryDate?.millisecondsSinceEpoch;

  /// Champs au format de [Subscription.fromJson].
  Map<String, dynamic> toSubscriptionJson() => {
        'planType': planType,
        'isActive': isActive,
        'isAnnual': isAnnual,
        'isTrial': isTrial,
        'extraSecretariesCount': extraSecretariesCount,
        'expiryDate': expiryDate?.toUtc().toIso8601String(),
      };

  /// Réglage local (par boutique) où l'application garde le dernier certificat.
  static String settingKey(String storeId) => 'sub_cert_$storeId';
}
