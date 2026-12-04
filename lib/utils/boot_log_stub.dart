String _last = '';
void logBoot(String message) {
  _last = message;
}

String lastBoot() => _last;

Future<void> waitForFirstFrame() async {}