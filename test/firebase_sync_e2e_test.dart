// Test d'intégration de la synchronisation Firebase entre deux appareils
// (deux bases Sembast locales) sur une boutique de test réelle.
//
// Ignoré par défaut. Pour l'exécuter :
//   FB_TEST_SID=<boutique de test> FB_TEST_REFRESH=<jeton de rafraîchissement
//   Firebase de cette boutique> flutter test test/firebase_sync_e2e_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gestbouti/data/sembast_database.dart';
import 'package:gestbouti/models/category.dart';
import 'package:gestbouti/models/client.dart';
import 'package:gestbouti/models/order.dart';
import 'package:gestbouti/models/product.dart';
import 'package:gestbouti/services/sync_service.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _FakePaths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  String dir = '';
  @override
  Future<String?> getApplicationDocumentsPath() async => dir;
}

class _Device {
  final SembastDatabase db;
  final SyncService sync;
  _Device(this.db, this.sync);
}

void main() {
  final sid = Platform.environment['FB_TEST_SID'] ?? '';
  final refresh = Platform.environment['FB_TEST_REFRESH'] ?? '';
  final skip = sid.isEmpty || refresh.isEmpty;
  final paths = _FakePaths();
  PathProviderPlatform.instance = paths;
  final tmp = Directory.systemTemp.createTempSync('fbsync');

  Future<_Device> device(String name) async {
    paths.dir = (Directory('${tmp.path}/$name')..createSync()).path;
    final db = SembastDatabase();
    await db.init();
    await db.initForStore(sid);
    await db.setSetting('fb_refresh_$sid', refresh);
    final s = SyncService(db);
    await s.init();
    s.setStoreId(sid);
    return _Device(db, s);
  }

  Future<void> sync(_Device d) async {
    await d.sync.fullBidirectionalSync();
    expect(d.sync.activeEngine, 'firebase', reason: '${d.sync.firebaseLastError}');
  }

  Future<Map<String, int>> counts(_Device d) async => {
        'categories': (await d.db.loadCategories()).length,
        'clients': (await d.db.loadClients()).length,
        'products': (await d.db.loadProducts()).length,
        'orders': (await d.db.loadOrdersWithItems()).length,
        'items': (await d.db.loadOrdersWithItems())
            .fold<int>(0, (a, o) => a + o.items.length),
      };

  test('deux appareils : création, modification, suppression, sans doublon', () async {
    final a = await device('A');
    final b = await device('B');

    // A crée des données.
    final cat = Category()..name = 'Boissons';
    await a.db.addCategory(cat);
    final cl = Client()..name = 'Awa';
    await a.db.addClient(cl);
    final p = Product()
      ..name = 'Coca 33cl'
      ..price = 500
      ..stockQuantity = 24
      ..detailStock = 0
      ..categoryId = cat.id;
    await a.db.addProduct(p);
    final o = Order()
      ..orderNumber = 'CMD-E2E-1'
      ..status = OrderStatus.values.first
      ..subtotal = 1000
      ..total = 1000
      ..customerId = cl.id;
    o.items.add(OrderItem()
      ..productId = p.id
      ..productName = p.name
      ..quantity = 2
      ..unitPrice = 500
      ..totalPrice = 1000);
    await a.db.addOrder(o);

    await sync(a);
    await sync(b);
    final expected = {'categories': 1, 'clients': 1, 'products': 1, 'orders': 1, 'items': 1};
    expect(await counts(b), expected);
    expect((await b.db.loadProducts()).single.id, p.id, reason: 'même identifiant partout');

    // Synchronisations répétées : aucun doublon, aucune réécriture.
    for (var i = 0; i < 3; i++) {
      await sync(a);
      await sync(b);
    }
    expect(await counts(a), expected);
    expect(await counts(b), expected);

    // B modifie le produit -> A reçoit la modification.
    await Future<void>.delayed(const Duration(seconds: 1));
    final pb = (await b.db.loadProducts()).single
      ..price = 600
      ..updatedAt = DateTime.now();
    await b.db.updateProduct(pb);
    await sync(b);
    await sync(a);
    expect((await a.db.loadProducts()).single.price, 600);
    expect(await counts(a), expected);

    // A supprime le client -> supprimé aussi sur B.
    await a.db.deleteClient(cl.id);
    await a.sync.deleteClient(cl.id);
    await sync(a);
    await sync(b);
    expect((await b.db.loadClients()), isEmpty);
    // et il ne revient pas.
    await sync(a);
    await sync(b);
    expect((await a.db.loadClients()), isEmpty);

    // Un 3e appareil qui démarre récupère tout, une seule fois.
    final c = await device('C');
    await sync(c);
    await sync(c);
    expect(await counts(c), {...expected, 'clients': 0});
  }, skip: skip, timeout: const Timeout(Duration(minutes: 5)));
}
