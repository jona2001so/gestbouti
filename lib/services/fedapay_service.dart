import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

class FedaPayConfig {
static const String backendUrl =
      'https://gest-boutique.com/pay';

  static String? get redirectUrl {
    if (kIsWeb) {
      try {
        return Uri.base.origin;
      } catch (_) {
        return null;
      }
    }
    return 'gestbouti://payment-callback';
  }
}

class FedaPayResult {
  final bool success;
  final String? message;
  final int? transactionId;
  final String? paymentUrl;

  FedaPayResult({
    required this.success,
    this.message,
    this.transactionId,
    this.paymentUrl,
  });
}

class FedaPayService {
  static Future<FedaPayResult> createTransaction({
    required double amount,
    required String description,
    required String customerName,
    required String customerPhone,
    String? customerEmail,
    String? redirectUrl,
  }) async {
    try {
      final body = {
        'amount': amount.toInt(),
        'description': description,
        'customer_name': customerName,
        'customer_phone': customerPhone,
        if (customerEmail != null && customerEmail.isNotEmpty)
          'customer_email': customerEmail,
        if (redirectUrl != null && redirectUrl.isNotEmpty)
          'redirect_url': redirectUrl,
      };

      final response = await http
          .post(
            Uri.parse('${FedaPayConfig.backendUrl}/create-payment'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 20));

      final data = jsonDecode(response.body) as Map<String, dynamic>;

      if (response.statusCode == 200 && data['success'] == true) {
        return FedaPayResult(
          success: true,
          transactionId: data['transaction_id'] is int
              ? data['transaction_id']
              : int.tryParse(data['transaction_id']?.toString() ?? ''),
          paymentUrl: data['payment_url']?.toString(),
        );
      }

      return FedaPayResult(
        success: false,
        message: data['message']?.toString() ?? 'Erreur du serveur de paiement (${response.statusCode})',
      );
    } on TimeoutException {
      return FedaPayResult(
        success: false,
        message:
            'La requête a expiré. Vérifiez que le serveur backend est lancé.',
      );
    } on http.ClientException catch (e) {
      return FedaPayResult(
        success: false,
        message: 'Impossible de contacter le serveur de paiement (${e.message})',
      );
    } catch (e) {
      return FedaPayResult(
        success: false,
        message: 'Erreur de connexion au serveur de paiement.',
      );
    }
  }

  static Future<bool> openPaymentUrl(String url) async {
    final uri = Uri.parse(url);
    try {
      if (kIsWeb) {
        return await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
      // Mobile : tenter d'ouvrir directement le navigateur (Android 11+
      // nécessite le <queries> VIEW https dans le manifeste).
      try {
        if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          return true;
        }
      } catch (_) {}
      // Repli : vérifier la disponibilité puis relancer.
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
    return false;
  }

  static Future<String?> checkPaymentStatus(int transactionId) async {
    try {
      final response = await http
          .get(
            Uri.parse(
                '${FedaPayConfig.backendUrl}/transaction-status/$transactionId'),
            headers: {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 15));

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (data['success'] == true && data['status'] != null) {
        return data['status'] as String;
      }
      return null;
    } catch (e) {
      return null;
    }
  }
}
