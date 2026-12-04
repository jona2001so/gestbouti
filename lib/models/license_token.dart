import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';

class LicenseToken {
  final String storeId;
  final String displayId;
  final DateTime activationDate;
  final DateTime expirationDate;
  final String signature;
  final int planType;
  final bool isAnnual;

  LicenseToken({
    required this.storeId,
    required this.displayId,
    required this.activationDate,
    required this.expirationDate,
    required this.signature,
    required this.planType,
    required this.isAnnual,
  });

  bool get isExpired => DateTime.now().isAfter(expirationDate);

  int get daysRemaining => expirationDate.difference(DateTime.now()).inDays;

  bool get isExpiringSoon => daysRemaining <= 7 && !isExpired;

  Map<String, dynamic> toJson() => {
    'storeId': storeId,
    'displayId': displayId,
    'activationDate': activationDate.toIso8601String(),
    'expirationDate': expirationDate.toIso8601String(),
    'signature': signature,
    'planType': planType,
    'isAnnual': isAnnual,
  };

  factory LicenseToken.fromJson(Map<String, dynamic> json) {
    return LicenseToken(
      storeId: json['storeId'] ?? '',
      displayId: json['displayId'] ?? '',
      activationDate: DateTime.parse(json['activationDate'] ?? DateTime.now().toIso8601String()),
      expirationDate: DateTime.parse(json['expirationDate'] ?? DateTime.now().toIso8601String()),
      signature: json['signature'] ?? '',
      planType: json['planType'] ?? 0,
      isAnnual: json['isAnnual'] ?? false,
    );
  }

  static String generateSignature(String storeId, DateTime expirationDate, String secretKey) {
    final data = '$storeId:${expirationDate.millisecondsSinceEpoch}:$secretKey';
    final bytes = utf8.encode(data);
    final digest = sha256.convert(bytes);
    return digest.toString().substring(0, 32);
  }

  bool verifySignature(String secretKey) {
    final expectedSignature = generateSignature(storeId, expirationDate, secretKey);
    return signature == expectedSignature;
  }

  String encode() {
    final json = jsonEncode(toJson());
    final bytes = utf8.encode(json);
    return base64Encode(bytes);
  }

  factory LicenseToken.decode(String encoded) {
    final bytes = base64Decode(encoded);
    final json = utf8.decode(bytes);
    return LicenseToken.fromJson(jsonDecode(json));
  }
}
