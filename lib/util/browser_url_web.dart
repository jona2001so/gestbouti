import 'dart:js_interop';

@JS('window')
@staticInterop
class _Window {
  external factory _Window();
}

extension _WindowExt on _Window {
  external JSString? get __gestboutiUrl;
  external _Location get location;
}

@JS()
@staticInterop
class _Location {
  external factory _Location();
}

extension _LocationExt on _Location {
  external JSString get href;
}

@JS('window')
external _Window get _window;

/// URL réelle de la page. Priorité à la capture JS faite dans `web/index.html`
/// avant le démarrage de Flutter (`window.__gestboutiUrl`), car le
/// `HashUrlStrategy` de Flutter peut réécrire/nettoyer l'URL (et donc perdre
/// le token du fragment) pendant le boot de l'app.
Uri get browserUrl {
  final w = _window;
  final captured = w.__gestboutiUrl?.toDart ?? '';
  final href = captured.isNotEmpty ? captured : w.location.href.toDart;
  return Uri.parse(href);
}