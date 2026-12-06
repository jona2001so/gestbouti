import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gestbouti/services/subscription_certificate.dart';

// Certificat réel émis par le serveur (aucune donnée secrète : il est signé,
// pas chiffré).
const _store = '99134c04-a55f-4da8-9c85-b6650d595798';
const _cert = 'eyJleHBpcnlEYXRlIjoxODA3OTg2NjI5MDAwLCJleHRyYVNlY3JldGFyaWVzQ291bnQiOjAsImlzQWN0aXZlIjp0cnVlLCJpc0FubnVhbCI6dHJ1ZSwiaXNUcmlhbCI6ZmFsc2UsImlzc3VlZEF0IjoxNzk2NTg3MjEyMDM4LCJwbGFuVHlwZSI6Mywic3RvcmVJZCI6Ijk5MTM0YzA0LWE1NWYtNGRhOC05Yzg1LWI2NjUwZDU5NTc5OCIsInYiOjF9.YLY6jDbZ-tLOyAtD3_nnTcKaRYvvZaHL9HGp2wIG5GiG7AxkV9IcA6ER-493BD3HqZtI7xANbnD5y11OgcJZDg';

void main() {
  test('certificat du serveur accepté', () async {
    final c = await SubscriptionCertificate.verify(_cert, _store);
    expect(c, isNotNull);
    expect(c!.isActive, isTrue);
    expect(c.planType, 3);
    expect(c.expiryDate, isNotNull);
  });

  test('certificat d\'une autre boutique refusé', () async {
    expect(await SubscriptionCertificate.verify(_cert, 'autre-boutique'), isNull);
  });

  test('certificat modifié refusé (date de fin prolongée)', () async {
    final parts = _cert.split('.');
    final m = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[0]))));
    m['expiryDate'] = DateTime(2099).millisecondsSinceEpoch;
    final forged = '${base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '')}.${parts[1]}';
    expect(await SubscriptionCertificate.verify(forged, _store), isNull);
  });

  test('texte quelconque refusé', () async {
    expect(await SubscriptionCertificate.verify('abc.def', _store), isNull);
    expect(await SubscriptionCertificate.verify(null, _store), isNull);
  });
}
