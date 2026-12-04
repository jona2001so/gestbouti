import 'package:web/web.dart' as web;

String _last = '';
void logBoot(String message) {
  _last = message;
  try {
    web.document.title = 'GB-BOOT: $message';
    web.document.body?.dataset['boot'] = message;
  } catch (_) {}
}

String lastBoot() => _last;

Future<void> waitForFirstFrame() async {
  try {
    await Future.delayed(const Duration(milliseconds: 16));
  } catch (_) {}
}
