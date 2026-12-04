import 'browser_url_stub.dart'
    if (dart.library.js_interop) 'browser_url_web.dart' as impl;

/// URL réelle de la page : `window.location.href` sur le web,
/// `Uri.base` ailleurs. Évite le bug de `Uri.base` qui perd le
/// fragment (`#/...`) à cause de la balise `<base>` sur le web.
Uri get browserUrl => impl.browserUrl;