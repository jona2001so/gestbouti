import 'backend_service.dart';
import 'email_platform.dart';

class EmailService {
  EmailService();

  Future<Map<String, String>?> getSmtpConfig(String storeId) async {
    try {
      BackendService.setStoreId(storeId);
      final settings = await BackendService.getSettings();
      if (settings != null && settings['smtpHost'] != null && settings['smtpHost'].toString().isNotEmpty) {
        return {
          'smtpEmail': settings['smtpEmail'] ?? '',
          'smtpPassword': settings['smtpPassword'] ?? '',
          'smtpHost': settings['smtpHost'] ?? '',
          'smtpPort': '${settings['smtpPort'] ?? 587}',
        };
      }
    } catch (_) {}
    return null;
  }

  Future<bool> saveSmtpConfig(String storeId, Map<String, String> config) async {
    try {
      config['storeId'] = storeId;
      return await BackendService.upsertSettings(config);
    } catch (_) {
      return false;
    }
  }

  Future<String> sendRecoveryEmail({
    required String recipientEmail,
    required String temporaryPassword,
    required String storeName,
    required String login,
    required Map<String, String> smtpConfig,
  }) async {
    final htmlBody = _buildRecoveryHtml(temporaryPassword, storeName, login);

    try {
      await sendEmailPlatform(
        host: smtpConfig['smtpHost']!,
        port: int.tryParse(smtpConfig['smtpPort'] ?? '587') ?? 587,
        username: smtpConfig['smtpEmail']!,
        password: smtpConfig['smtpPassword']!,
        from: smtpConfig['smtpEmail']!,
        fromName: 'Gest-Boutique',
        to: recipientEmail,
        subject: 'Recuperation de mot de passe - $storeName',
        html: htmlBody,
      );
      return 'OK';
    } catch (e) {
      return 'Erreur: $e';
    }
  }

  String _buildRecoveryHtml(String tempPassword, String storeName, String login) {
    return '''
<!DOCTYPE html>
<html>
<body style="font-family: Arial, sans-serif; max-width: 500px; margin: 0 auto; padding: 20px;">
  <h2 style="color: #1B5E20;">Gest-Boutique - Recuperation</h2>
  <p>Bonjour,</p>
  <p>Une demande de recuperation de mot de passe a ete effectuee pour <b>$storeName</b>.</p>
  <p><b>Login:</b> $login</p>
  <p><b>Mot de passe temporaire:</b></p>
  <div style="background: #f5f5f5; padding: 12px; border-radius: 8px; text-align: center; font-size: 20px; font-weight: bold; letter-spacing: 2px;">$tempPassword</div>
  <p style="color: #666; font-size: 12px;">Ce mot de passe est temporaire. Changez-le apres connexion.</p>
  <hr style="border: none; border-top: 1px solid #eee; margin: 20px 0;">
  <p style="color: #999; font-size: 11px;">Gest-Boutique</p>
</body>
</html>''';
  }
}
