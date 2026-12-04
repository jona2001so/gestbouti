import 'package:mailer/mailer.dart';
import 'package:mailer/smtp_server.dart';

Future<String> sendEmailPlatform({
  required String host,
  required int port,
  required String username,
  required String password,
  required String from,
  required String fromName,
  required String to,
  required String subject,
  required String html,
}) async {
  final smtpServer = SmtpServer(
    host,
    port: port,
    username: username,
    password: password,
    ssl: false,
    allowInsecure: true,
  );

  final message = Message()
    ..from = Address(username, fromName)
    ..recipients.add(to)
    ..subject = subject
    ..html = html;

  try {
    await send(message, smtpServer).timeout(const Duration(seconds: 30));
    return 'OK';
  } catch (e) {
    return 'Erreur: ${e.toString()}';
  }
}
