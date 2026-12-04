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
  return 'Envoi d\'email non supporté sur le navigateur';
}
