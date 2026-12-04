import 'dart:convert';
import 'package:crypto/crypto.dart';

class License {
  final String storeId;
  final String displayId;
  final String storeName;
  final String adminPhone;
  final String licenseKey;
  final DateTime issuedAt;
  final DateTime expiresAt;
  final DateTime serverTimeAtIssue;
  final int planType;
  final bool isAnnual;
  final String checksum;
  final bool isCloudUser;
  final DateTime lastHeartbeat;
  final int offlineGraceDays;

  License({
    required this.storeId,
    required this.displayId,
    required this.storeName,
    required this.adminPhone,
    required this.licenseKey,
    required this.issuedAt,
    required this.expiresAt,
    required this.serverTimeAtIssue,
    required this.planType,
    required this.isAnnual,
    required this.checksum,
    this.isCloudUser = false,
    required this.lastHeartbeat,
    this.offlineGraceDays = 7,
  });

  bool get isExpired => DateTime.now().isAfter(expiresAt);

  int get daysRemaining => expiresAt.difference(DateTime.now()).inDays;

  bool get isExpiringSoon => daysRemaining <= 7 && !isExpired;

  bool get isWithinGracePeriod {
    final daysSinceHeartbeat = DateTime.now().difference(lastHeartbeat).inDays;
    return daysSinceHeartbeat <= offlineGraceDays;
  }

  bool get isTampered {
    final now = DateTime.now();
    final expectedDrift = now.difference(serverTimeAtIssue).inDays;
    final actualDrift = now.difference(issuedAt).inDays;
    return (expectedDrift - actualDrift).abs() > 2;
  }

  String get status {
    if (isTampered) return 'TAMPERED';
    if (isExpired) return 'EXPIRED';
    if (!isWithinGracePeriod) return 'GRACE_EXPIRED';
    if (isExpiringSoon) return 'EXPIRING_SOON';
    return 'ACTIVE';
  }

  String get statusLabel {
    switch (status) {
      case 'ACTIVE':
        return 'Actif';
      case 'EXPIRING_SOON':
        return 'Expire bientôt';
      case 'EXPIRED':
        return 'Expiré';
      case 'GRACE_EXPIRED':
        return 'Connexion requise';
      case 'TAMPERED':
        return 'Date modifiée détectée';
      default:
        return 'Inconnu';
    }
  }

  Map<String, dynamic> toJson() => {
    'storeId': storeId,
    'displayId': displayId,
    'storeName': storeName,
    'adminPhone': adminPhone,
    'licenseKey': licenseKey,
    'issuedAt': issuedAt.toIso8601String(),
    'expiresAt': expiresAt.toIso8601String(),
    'serverTimeAtIssue': serverTimeAtIssue.toIso8601String(),
    'planType': planType,
    'isAnnual': isAnnual,
    'checksum': checksum,
    'isCloudUser': isCloudUser,
    'lastHeartbeat': lastHeartbeat.toIso8601String(),
    'offlineGraceDays': offlineGraceDays,
  };

  factory License.fromJson(Map<String, dynamic> json) {
    return License(
      storeId: json['storeId'] ?? '',
      displayId: json['displayId'] ?? '',
      storeName: json['storeName'] ?? '',
      adminPhone: json['adminPhone'] ?? '',
      licenseKey: json['licenseKey'] ?? '',
      issuedAt: DateTime.parse(json['issuedAt'] ?? DateTime.now().toIso8601String()),
      expiresAt: DateTime.parse(json['expiresAt'] ?? DateTime.now().toIso8601String()),
      serverTimeAtIssue: DateTime.parse(json['serverTimeAtIssue'] ?? DateTime.now().toIso8601String()),
      planType: json['planType'] ?? 0,
      isAnnual: json['isAnnual'] ?? false,
      checksum: json['checksum'] ?? '',
      isCloudUser: json['isCloudUser'] ?? false,
      lastHeartbeat: DateTime.parse(json['lastHeartbeat'] ?? DateTime.now().toIso8601String()),
      offlineGraceDays: json['offlineGraceDays'] ?? 7,
    );
  }

  static String generateChecksum(String storeId, String licenseKey, DateTime expiresAt) {
    final data = '$storeId:$licenseKey:${expiresAt.millisecondsSinceEpoch}';
    return sha256.convert(utf8.encode(data)).toString().substring(0, 16);
  }

  License copyWith({
    DateTime? lastHeartbeat,
    bool? isCloudUser,
    DateTime? expiresAt,
    int? planType,
  }) {
    return License(
      storeId: storeId,
      displayId: displayId,
      storeName: storeName,
      adminPhone: adminPhone,
      licenseKey: licenseKey,
      issuedAt: issuedAt,
      expiresAt: expiresAt ?? this.expiresAt,
      serverTimeAtIssue: serverTimeAtIssue,
      planType: planType ?? this.planType,
      isAnnual: isAnnual,
      checksum: checksum,
      isCloudUser: isCloudUser ?? this.isCloudUser,
      lastHeartbeat: lastHeartbeat ?? this.lastHeartbeat,
      offlineGraceDays: offlineGraceDays,
    );
  }
}
