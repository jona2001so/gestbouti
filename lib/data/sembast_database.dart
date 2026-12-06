import 'dart:math';
import 'package:sembast/sembast.dart';
import 'database_platform.dart' if (dart.library.js_interop) 'database_platform_web.dart';
import 'database_service.dart';
import '../models/category.dart';
import '../models/client.dart';
import '../models/product.dart';
import '../models/stock_movement.dart';
import '../models/order.dart';
import '../models/payment_record.dart';

class SembastDatabase implements DatabaseService {
  @override
  void Function()? onDataChanged;

  Database? _settingsDb;
  Database? _db;
  String? _currentStoreId;

  StoreRef<int, Map<String, dynamic>> get _categories =>
      intMapStoreFactory.store('categories');
  StoreRef<int, Map<String, dynamic>> get _products =>
      intMapStoreFactory.store('products');
  StoreRef<int, Map<String, dynamic>> get _stockMovements =>
      intMapStoreFactory.store('stock_movements');
  StoreRef<int, Map<String, dynamic>> get _orders =>
      intMapStoreFactory.store('orders');
  StoreRef<int, Map<String, dynamic>> get _orderItems =>
      intMapStoreFactory.store('order_items');
  StoreRef<int, Map<String, dynamic>> get _clients =>
      intMapStoreFactory.store('clients');
  StoreRef<int, Map<String, dynamic>> get _settings =>
      intMapStoreFactory.store('settings');
  StoreRef<String, Map<String, dynamic>> get _reports =>
      stringMapStoreFactory.store('reports');
  StoreRef<int, Map<String, dynamic>> get _paymentRecords =>
      intMapStoreFactory.store('payment_records');

  int _nextCategoryId = 1;
  int _nextProductId = 1;
  int _nextMovementId = 1;
  int _nextOrderId = 1;
  int _nextOrderItemId = 1;
  int _nextClientId = 1;
  int _nextPaymentRecordId = 1;

  // Identifiants uniques entre appareils : (millisecondes × 1000) + aléa.
  // Avant, chaque appareil numérotait 1, 2, 3… : deux appareils créaient le
  // même identifiant pour des éléments différents (collisions et doublons à
  // la synchronisation). Reste < 2^53 (entiers exacts aussi sur le web).
  static final _idRandom = Random();
  int _lastUniqueId = 0;
  int _uniqueId() {
    var id = DateTime.now().millisecondsSinceEpoch * 1000 + _idRandom.nextInt(1000);
    if (id <= _lastUniqueId) id = _lastUniqueId + 1;
    _lastUniqueId = id;
    return id;
  }

  @override
  Future<void> init() async {
    if (_db != null && _db != _settingsDb) await _db!.close();
    _currentStoreId = null;
    final path = await databasePath();
    if (_settingsDb == null) {
      _settingsDb = await databaseFactory.openDatabase(path);
    }
    _db = _settingsDb;
    await _initCounters();
  }

  @override
  Future<void> initForStore(String storeId) async {
    if (_currentStoreId == storeId) return;
    _currentStoreId = storeId;
    if (_db != null && _db != _settingsDb) await _db!.close();
    final path = await databasePath(storeId: storeId);
    try {
      _db = await databaseFactory.openDatabase(path);
    } catch (_) {
      // Fichier illisible : le sauvegarder AVANT de repartir sur une base
      // vide (récupération/réparation possible). Ne jamais supprimer sans
      // sauvegarde : c'était une perte de données définitive.
      final backupPath = '${path}_corrupted_${DateTime.now().millisecondsSinceEpoch}';
      try {
        await backupDatabaseFile(path, backupPath);
      } catch (_) {}
      try {
        await databaseFactory.deleteDatabase(path);
      } catch (_) {}
      _db = await databaseFactory.openDatabase(path);
    }
    await _initCounters();
  }

  @override
  Future<bool> hasLocalData() async {
    if (_db == null) return false;
    final catCount = await _categories.count(_db!);
    final prodCount = await _products.count(_db!);
    final orderCount = await _orders.count(_db!);
    return catCount > 0 || prodCount > 0 || orderCount > 0;
  }

  Future<void> _initCounters() async {
    _nextCategoryId = (await _getMaxId(_categories)) + 1;
    _nextProductId = (await _getMaxId(_products)) + 1;
    _nextMovementId = (await _getMaxId(_stockMovements)) + 1;
    _nextOrderId = (await _getMaxId(_orders)) + 1;
    _nextOrderItemId = (await _getMaxId(_orderItems)) + 1;
    _nextClientId = (await _getMaxId(_clients)) + 1;
    _nextPaymentRecordId = (await _getMaxId(_paymentRecords)) + 1;
  }

  Future<int> _getMaxId(StoreRef<int, Map<String, dynamic>> store) async {
    try {
      final records = await store.find(_db!);
      if (records.isEmpty) return 0;
      return records.map((r) => r.key).reduce((a, b) => a > b ? a : b);
    } catch (_) {
      return 0;
    }
  }

  // === Categories ===

  @override
  Future<List<Category>> loadCategories() async {
    final records = await _categories.find(_db!);
    return records.map((r) => _categoryFromMap(r.value, r.key)).toList();
  }

  @override
  Future<void> addCategory(Category category) async {
    final id = _uniqueId();
    category.id = id;
    category.updatedAt = DateTime.now();
    await _categories.record(id).put(_db!, _categoryToMap(category));
  }

  @override
  Future<void> updateCategory(Category category) async {
    category.updatedAt = DateTime.now();
    await _categories
        .record(category.id)
        .update(_db!, _categoryToMap(category));
  }

  @override
  Future<void> deleteCategory(int id) async {
    await _categories.record(id).delete(_db!);
  }

  Map<String, dynamic> _categoryToMap(Category c) => {
    'name': c.name,
    if (c.description != null) 'description': c.description,
    'color': c.color,
    'icon': c.icon,
    if (c.createdAt != null) 'createdAt': c.createdAt!.millisecondsSinceEpoch,
    if (c.updatedAt != null) 'updatedAt': c.updatedAt!.millisecondsSinceEpoch,
  };

  Category _categoryFromMap(Map<String, dynamic> map, int id) => Category()
    ..id = id
    ..name = _asString(map['name']) ?? ''
    ..description = _asString(map['description'])
    ..color = _asInt(map['color'])
    ..icon = _asInt(map['icon'])
    ..createdAt = _asDateTime(map['createdAt'])
    ..updatedAt = _asDateTime(map['updatedAt']);

  // === Clients ===

  @override
  Future<List<Client>> loadClients() async {
    final records = await _clients.find(_db!);
    return records.map((r) => _clientFromMap(r.value, r.key)).toList();
  }

  @override
  Future<void> addClient(Client client) async {
    final id = _uniqueId();
    client.id = id;
    client.updatedAt = DateTime.now();
    await _clients.record(client.id).put(_db!, _clientToMap(client));
  }

  @override
  Future<void> updateClient(Client client) async {
    client.updatedAt = DateTime.now();
    await _clients.record(client.id).update(_db!, _clientToMap(client));
  }

  @override
  Future<void> deleteClient(int id) async {
    await _clients.record(id).delete(_db!);
  }

  Map<String, dynamic> _clientToMap(Client c) => {
    'name': c.name,
    if (c.phone != null) 'phone': c.phone,
    if (c.email != null) 'email': c.email,
    if (c.address != null) 'address': c.address,
    'balance': c.balance,
    if (c.createdAt != null) 'createdAt': c.createdAt!.millisecondsSinceEpoch,
    if (c.updatedAt != null) 'updatedAt': c.updatedAt!.millisecondsSinceEpoch,
  };

  Client _clientFromMap(Map<String, dynamic> map, int id) => Client()
    ..id = id
    ..name = _asString(map['name']) ?? ''
    ..phone = _asString(map['phone'])
    ..email = _asString(map['email'])
    ..address = _asString(map['address'])
    ..balance = _asNum(map['balance'])?.toDouble() ?? 0
    ..createdAt = _asDateTime(map['createdAt'])
    ..updatedAt = _asDateTime(map['updatedAt']);

  // === Products ===

  @override
  Future<List<Product>> loadProducts() async {
    final records = await _products.find(_db!);
    return records.map((r) => _productFromMap(r.value, r.key)).toList();
  }

  @override
  Future<void> addProduct(Product product) async {
    final id = _uniqueId();
    product.id = id;
    product.createdAt ??= DateTime.now();
    product.updatedAt ??= DateTime.now();
    await _products.record(product.id).put(_db!, _productToMap(product));
  }

  @override
  Future<void> updateProduct(Product product) async {
    product.updatedAt = DateTime.now();
    await _products.record(product.id).update(_db!, _productToMap(product));
  }

  @override
  Future<void> deleteProduct(int id) async {
    await _products.record(id).delete(_db!);
  }

  @override
  Future<Product?> getProduct(int id) async {
    final record = await _products.record(id).get(_db!);
    if (record == null) return null;
    return _productFromMap(record, id);
  }

  @override
  Future<void> updateProductStock(int productId, double quantity) async {
    final product = await getProduct(productId);
    if (product != null) {
      product.stockQuantity = quantity;
      product.updatedAt = DateTime.now();
      await _products.record(productId).update(_db!, _productToMap(product));
    }
  }

  Map<String, dynamic> _productToMap(Product p) => {
    'name': p.name,
    if (p.description != null) 'description': p.description,
    if (p.barcode != null) 'barcode': p.barcode,
    'price': p.price,
    if (p.costPrice != null) 'costPrice': p.costPrice,
    if (p.categoryId != null) 'categoryId': p.categoryId,
    'stockQuantity': p.stockQuantity,
    'detailStock': p.detailStock,
    if (p.minStock != null) 'minStock': p.minStock,
    if (p.imagePath != null) 'imagePath': p.imagePath,
    'isActive': p.isActive,
    if (p.createdAt != null) 'createdAt': p.createdAt!.millisecondsSinceEpoch,
    if (p.updatedAt != null) 'updatedAt': p.updatedAt!.millisecondsSinceEpoch,
    if (p.discountTiers.isNotEmpty) 'discountTiers': p.discountTiersJson,
    if (p.packageTiers.isNotEmpty) 'packageTiers': p.packageTiersJson,
    if (p.manualDiscountMax != null) 'manualDiscountMax': p.manualDiscountMax,
    if (p.fixedDiscount != null) 'fixedDiscount': p.fixedDiscount,
    if (p.packagesCount != null) 'packagesCount': p.packagesCount,
  };

  Product _productFromMap(Map<String, dynamic> map, int id) => Product()
    ..id = id
    ..name = _asString(map['name']) ?? ''
    ..description = _asString(map['description'])
    ..barcode = _asString(map['barcode'])
    ..price = _asNum(map['price'])?.toDouble() ?? 0
    ..costPrice = _asNum(map['costPrice'])?.toDouble()
    ..categoryId = _asInt(map['categoryId'])
    ..stockQuantity = _asNum(map['stockQuantity'])?.toDouble() ?? 0
    ..detailStock = _asNum(map['detailStock'])?.toDouble() ?? 0
    ..minStock = _asNum(map['minStock'])?.toDouble()
    ..imagePath = _asString(map['imagePath'])
    ..isActive = _asBool(map['isActive']) ?? true
    ..createdAt = _asDateTime(map['createdAt'])
    ..updatedAt = _asDateTime(map['updatedAt'])
    ..discountTiers = _asDiscountTiers(map['discountTiers'])
    ..packageTiers = _asPackageTiers(map['packageTiers'])
    ..manualDiscountMax = _asNum(map['manualDiscountMax'])?.toDouble()
    ..fixedDiscount = _asNum(map['fixedDiscount'])?.toDouble()
    ..packagesCount = _asInt(map['packagesCount']);

  // === Stock Movements ===

  @override
  Future<List<StockMovement>> loadStockMovements() async {
    final records = await _stockMovements.find(_db!);
    final list = records.map((r) => _movementFromMap(r.value, r.key)).toList();
    list.sort(
      (a, b) =>
          (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)),
    );
    return list;
  }

  @override
  Future<void> addStockMovement(StockMovement movement) async {
    final product = await getProduct(movement.productId);
    if (product != null) {
      movement.previousStock = product.stockQuantity;
      final pc = product.packagesCount ?? 1;
      switch (movement.type) {
        case StockMoveType.entry:
          product.stockQuantity += movement.quantity;
          product.detailStock += movement.quantity * pc;
          break;
        case StockMoveType.exit:
          product.stockQuantity -= movement.quantity;
          product.detailStock -= movement.quantity * pc;
          break;
        case StockMoveType.detailExit:
          product.detailStock -= movement.quantity;
          product.stockQuantity -= movement.quantity / pc;
          break;
        case StockMoveType.detailEntry:
          product.detailStock += movement.quantity;
          product.stockQuantity += movement.quantity / pc;
          break;
        case StockMoveType.adjustment:
          product.stockQuantity = movement.quantity;
          product.detailStock = movement.quantity * pc;
          movement.quantity = product.stockQuantity - movement.previousStock;
          break;
      }
    movement.newStock = product.stockQuantity;
    movement.updatedAt = DateTime.now();
    await _products.record(product.id).update(_db!, _productToMap(product));
    }
    final id = _uniqueId();
    movement.id = id;
    await _stockMovements.record(id).put(_db!, _movementToMap(movement));
  }

  @override
  Future<List<StockMovement>> getMovementsForProduct(int productId) async {
    final records = await _stockMovements.find(_db!);
    final list =
        records
            .where((r) => r.value['productId'] == productId)
            .map((r) => _movementFromMap(r.value, r.key))
            .toList()
          ..sort(
            (a, b) => (b.createdAt ?? DateTime(0)).compareTo(
              a.createdAt ?? DateTime(0),
            ),
          );
    return list;
  }

  Map<String, dynamic> _movementToMap(StockMovement m) => {
    'productId': m.productId,
    'type': m.type.index,
    'quantity': m.quantity,
    'previousStock': m.previousStock,
    'newStock': m.newStock,
    if (m.reason != null) 'reason': m.reason,
    if (m.reference != null) 'reference': m.reference,
    if (m.createdAt != null) 'createdAt': m.createdAt!.millisecondsSinceEpoch,
    if (m.updatedAt != null) 'updatedAt': m.updatedAt!.millisecondsSinceEpoch,
    if (m.userId != null) 'userId': m.userId,
  };

  StockMovement _movementFromMap(Map<String, dynamic> map, int id) {
    final rawType = _asInt(map['type']) ?? 0;
    final type = (rawType >= 0 && rawType < StockMoveType.values.length)
        ? StockMoveType.values[rawType]
        : StockMoveType.exit;
    return StockMovement()
      ..id = id
      ..productId = _asInt(map['productId']) ?? 0
      ..type = type
      ..quantity = _asNum(map['quantity'])?.toDouble() ?? 0
      ..previousStock = _asNum(map['previousStock'])?.toDouble() ?? 0
      ..newStock = _asNum(map['newStock'])?.toDouble() ?? 0
      ..reason = _asString(map['reason'])
      ..reference = _asString(map['reference'])
      ..createdAt = _asDateTime(map['createdAt'])
      ..updatedAt = _asDateTime(map['updatedAt'])
      ..userId = _asInt(map['userId']);
  }

  // === Orders ===

  @override
  Future<List<Order>> loadOrders() async {
    final records = await _orders.find(_db!);
    final list = <Order>[];
    for (final r in records) {
      try {
        list.add(_orderFromMap(r.value, r.key));
      } catch (_) {
        // Ne JAMAIS supprimer à la lecture : un enregistrement illisible
        // est ignoré, pas détruit (perte de données sinon).
      }
    }
    list.sort(
      (a, b) =>
          (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)),
    );
    return list;
  }

  @override
  Future<List<Order>> loadOrdersInRange(DateTime start, DateTime end) async {
    final finder = Finder(
      filter: Filter.and([
        Filter.greaterThanOrEquals('createdAt', start.millisecondsSinceEpoch),
        Filter.lessThanOrEquals('createdAt', end.millisecondsSinceEpoch),
      ]),
      sortOrders: [SortOrder('createdAt', false)],
    );
    final records = await _orders.find(_db!, finder: finder);
    final list = <Order>[];
    for (final r in records) {
      try {
        list.add(_orderFromMap(r.value, r.key));
      } catch (_) {}
    }
    
    if (list.isEmpty) return list;
    
    // Load items for these specific orders
    final orderIdSet = list.map((o) => o.id).toSet();
    final allItems = await _orderItems.find(_db!);
    
    final itemsByOrderId = <int, List<OrderItem>>{};
    for (final r in allItems) {
      final orderId = _asInt(r.value['orderId'] ?? r.value['order_id']);
      if (orderId != null && orderIdSet.contains(orderId)) {
        try {
          itemsByOrderId.putIfAbsent(orderId, () => []).add(_orderItemFromMap(r.value, r.key));
        } catch (_) {}
      }
    }
    
    for (final order in list) {
      if (itemsByOrderId.containsKey(order.id)) {
        order.items.addAll(itemsByOrderId[order.id]!);
      }
    }
    return list;
  }

  @override
  Future<List<Order>> loadOrdersWithItems() async {
    final orders = await loadOrders();
    final allItems = await _orderItems.find(_db!);
    
    final itemsByOrderId = <int, List<OrderItem>>{};
    for (final r in allItems) {
      final orderId = _asInt(r.value['orderId'] ?? r.value['order_id']);
      if (orderId != null) {
        try {
          itemsByOrderId.putIfAbsent(orderId, () => []).add(_orderItemFromMap(r.value, r.key));
        } catch (_) {
          // Ne JAMAIS supprimer à la lecture (voir loadOrders).
        }
      }
    }
    
    for (final order in orders) {
      if (itemsByOrderId.containsKey(order.id)) {
        order.items.addAll(itemsByOrderId[order.id]!);
      }
    }
    return orders;
  }

  @override
  Future<Order?> getOrderWithItems(int orderId) async {
    final record = await _orders.record(orderId).get(_db!);
    if (record == null) return null;
    final order = _orderFromMap(record, orderId);
    final items = await _orderItems.find(_db!, finder: Finder(filter: Filter.equals('orderId', orderId)));
    order.items.addAll(
      items.map((r) => _orderItemFromMap(r.value, r.key)),
    );
    return order;
  }

  @override
  Future<void> addOrder(Order order) async {
    final id = _uniqueId();
    order.id = id;
    order.createdAt ??= DateTime.now();
    order.updatedAt = DateTime.now();
    final orderMap = _orderToMap(order);
    // Remove items from order map (stored separately)
    final orderKey = id;
    await _orders.record(orderKey).put(_db!, orderMap);
    // Update the order id to the auto-generated key
    order.id = orderKey;
    for (final item in order.items) {
      final itemId = _uniqueId();
      item.id = itemId;
      item.orderId = orderKey;
      await _orderItems.record(itemId).put(_db!, _orderItemToMap(item));
    }
  }

  @override
  Future<void> updateOrderStatus(int orderId, OrderStatus status) async {
    final map = await _orders.record(orderId).get(_db!);
    if (map != null) {
      final updated = Map<String, dynamic>.from(map);
      updated['status'] = status.index;
      updated['updatedAt'] = DateTime.now().millisecondsSinceEpoch;
      await _orders.record(orderId).update(_db!, updated);
    }
  }

  @override
  Future<void> updateOrderPayment(int orderId, PaymentStatus paymentStatus, double amountPaid) async {
    final map = await _orders.record(orderId).get(_db!);
    if (map != null) {
      final updated = Map<String, dynamic>.from(map);
      updated['paymentStatus'] = paymentStatus.index;
      updated['amountPaid'] = amountPaid;
      updated['updatedAt'] = DateTime.now().millisecondsSinceEpoch;
      await _orders.record(orderId).update(_db!, updated);
    }
  }

  Map<String, dynamic> _orderToMap(Order o) => {
    'orderNumber': o.orderNumber,
    'status': o.status.index,
    'subtotal': o.subtotal,
    'tax': o.tax,
    'discount': o.discount,
    'total': o.total,
    'totalProfit': o.totalProfit,
    if (o.paymentMethod != null) 'paymentMethod': o.paymentMethod,
    if (o.customerName != null) 'customerName': o.customerName,
    if (o.customerId != null) 'customerId': o.customerId,
    if (o.sellerName != null) 'sellerName': o.sellerName,
    'paymentStatus': o.paymentStatus.index,
    'amountPaid': o.amountPaid,
    if (o.createdAt != null) 'createdAt': o.createdAt!.millisecondsSinceEpoch,
    if (o.updatedAt != null) 'updatedAt': o.updatedAt!.millisecondsSinceEpoch,
  };

  Order _orderFromMap(Map<String, dynamic> map, int id) {
    final rawStatus = _asInt(map['status']) ?? 0;
    final status = (rawStatus >= 0 && rawStatus < OrderStatus.values.length)
        ? OrderStatus.values[rawStatus]
        : OrderStatus.completed;
    final rawPayment = _asInt(map['paymentStatus']) ?? 0;
    final paymentStatus = (rawPayment >= 0 && rawPayment < PaymentStatus.values.length)
        ? PaymentStatus.values[rawPayment]
        : PaymentStatus.paid;
    return Order()
      ..id = id
      ..orderNumber = _asString(map['orderNumber']) ?? ''
      ..status = status
      ..subtotal = _asNum(map['subtotal'])?.toDouble() ?? 0
      ..tax = _asNum(map['tax'])?.toDouble() ?? 0
      ..discount = _asNum(map['discount'])?.toDouble() ?? 0
      ..total = _asNum(map['total'])?.toDouble() ?? 0
      ..totalProfit = _asNum(map['totalProfit'])?.toDouble() ?? 0
      ..paymentMethod = _asString(map['paymentMethod'])
      ..customerName = _asString(map['customerName'])
      ..customerId = _asInt(map['customerId'])
      ..sellerName = _asString(map['sellerName'])
      ..paymentStatus = paymentStatus
      ..amountPaid = _asNum(map['amountPaid'])?.toDouble() ?? 0
      ..createdAt = _asDateTime(map['createdAt'])
      ..updatedAt = _asDateTime(map['updatedAt']);
  }

  Map<String, dynamic> _orderItemToMap(OrderItem i) => {
    'orderId': i.orderId,
    'productId': i.productId,
    'productName': i.productName,
    'quantity': i.quantity,
    'unitPrice': i.unitPrice,
    'totalPrice': i.totalPrice,
    if (i.costPrice != null) 'costPrice': i.costPrice,
    'sellByPackage': i.sellByPackage,
  };

  @override
  Future<String?> getSetting(String key) async {
    final doc = await _settings.record(1).get(_settingsDb!);
    final v = doc?[key];
    if (v is bool) return v.toString();
    return _asString(v);
  }

  @override
  Future<void> setSetting(String key, String value) async {
    final doc = Map<String, dynamic>.from(
      (await _settings.record(1).get(_settingsDb!)) ?? {},
    );
    doc[key] = value;
    await _settings.record(1).put(_settingsDb!, doc);
  }

  OrderItem _orderItemFromMap(Map<String, dynamic> map, int id) => OrderItem()
    ..id = id
    ..orderId = _asInt(map['orderId'] ?? map['order_id']) ?? 0
    ..productId = _asInt(map['productId'] ?? map['product_id']) ?? 0
    ..productName = _asString(map['productName'] ?? map['product_name']) ?? ''
    ..quantity = _asNum(map['quantity'])?.toDouble() ?? 1
    ..unitPrice = _asNum(map['unitPrice'] ?? map['unit_price'])?.toDouble() ?? 0
    ..totalPrice = _asNum(map['totalPrice'] ?? map['total_price'])?.toDouble() ?? 0
    ..costPrice = _asNum(map['costPrice'] ?? map['cost_price'])?.toDouble()
    ..sellByPackage = _asBool(map['sellByPackage'] ?? map['sell_by_package']) ?? false;

  // === Import (sync Firestore → local) ===

  @override
  Future<void> importCategory(int id, Map<String, dynamic> data) async {
    final existing = await _categories.record(id).get(_db!);
    final merged = <String, dynamic>{};
    if (existing != null) merged.addAll(existing);
    merged.addAll(data);
    await _categories.record(id).put(_db!, merged);
    if (id >= _nextCategoryId) _nextCategoryId = id + 1;
  }

  @override
  Future<void> importClient(int id, Map<String, dynamic> data) async {
    final existing = await _clients.record(id).get(_db!);
    final merged = <String, dynamic>{};
    if (existing != null) merged.addAll(existing);
    merged.addAll(data);
    await _clients.record(id).put(_db!, merged);
    if (id >= _nextClientId) _nextClientId = id + 1;
  }

  @override
  Future<void> importProduct(int id, Map<String, dynamic> data) async {
    final existing = await _products.record(id).get(_db!);
    final merged = <String, dynamic>{};
    if (existing != null) merged.addAll(existing);
    merged.addAll(data);
    await _products.record(id).put(_db!, merged);
    if (id >= _nextProductId) _nextProductId = id + 1;
  }

  @override
  Future<void> importStockMovement(int id, Map<String, dynamic> data) async {
    final existing = await _stockMovements.record(id).get(_db!);
    final merged = <String, dynamic>{};
    if (existing != null) merged.addAll(existing);
    merged.addAll(data);
    await _stockMovements.record(id).put(_db!, merged);
    if (id >= _nextMovementId) _nextMovementId = id + 1;
  }

  @override
  Future<void> importOrder(int id, Map<String, dynamic> data) async {
    final existing = await _orders.record(id).get(_db!);
    final merged = <String, dynamic>{};
    if (existing != null) merged.addAll(existing);
    merged.addAll(data);
    await _orders.record(id).put(_db!, merged);
    if (id >= _nextOrderId) _nextOrderId = id + 1;
  }

  @override
  Future<void> importOrderItem(
    int id,
    int orderId,
    Map<String, dynamic> data,
  ) async {
    final existing = await _orderItems.record(id).get(_db!);
    final merged = <String, dynamic>{};
    if (existing != null) merged.addAll(existing);
    final normalized = Map<String, dynamic>.from(data)..['orderId'] = orderId;
    merged.addAll(normalized);
    await _orderItems.record(id).put(_db!, merged);
    if (id >= _nextOrderItemId) _nextOrderItemId = id + 1;
  }

  @override
  Future<void> importPaymentRecord(int id, Map<String, dynamic> data) async {
    final existing = await _paymentRecords.record(id).get(_db!);
    final merged = <String, dynamic>{};
    if (existing != null) merged.addAll(existing);
    merged.addAll(data);
    await _paymentRecords.record(id).put(_db!, merged);
    if (id >= _nextPaymentRecordId) _nextPaymentRecordId = id + 1;
  }

  // === Payment Records ===

  @override
  Future<void> addPaymentRecord(PaymentRecord record) async {
    final id = _uniqueId();
    record.id = id;
    await _paymentRecords.record(id).put(_db!, _paymentRecordToMap(record));
  }

  @override
  Future<List<PaymentRecord>> loadPaymentRecords() async {
    final records = await _paymentRecords.find(_db!);
    return records.map((r) => _paymentRecordFromMap(r.value, r.key)).toList();
  }

  @override
  Future<List<PaymentRecord>> getPaymentsForOrder(int orderId) async {
    final records = await _paymentRecords.find(_db!);
    return records
        .where((r) => r.value['orderId'] == orderId)
        .map((r) => _paymentRecordFromMap(r.value, r.key))
        .toList();
  }

  Map<String, dynamic> _paymentRecordToMap(PaymentRecord p) => {
    'orderId': p.orderId,
    'amount': p.amount,
    if (p.type != null) 'type': p.type,
    if (p.createdAt != null) 'createdAt': p.createdAt!.millisecondsSinceEpoch,
  };

  PaymentRecord _paymentRecordFromMap(Map<String, dynamic> map, int id) =>
      PaymentRecord()
        ..id = id
        ..orderId = _asInt(map['orderId']) ?? 0
        ..amount = _asNum(map['amount'])?.toDouble() ?? 0
        ..type = _asString(map['type'])
        ..createdAt = _asDateTime(map['createdAt']);

  @override
  Future<void> importSettings(Map<String, dynamic> data) async {
    final existing = Map<String, dynamic>.from(
      (await _settings.record(1).get(_settingsDb!)) ?? {},
    );
    for (final entry in data.entries) {
      existing[entry.key] = entry.value;
    }
    await _settings.record(1).put(_settingsDb!, existing);
  }

  @override
  Future<void> importReport(String key, Map<String, dynamic> data) async {
    await _reports.record(key).put(_db!, data);
  }

  @override
  Future<void> saveReport(String key, Map<String, dynamic> data) async {
    await _reports.record(key).put(_db!, data);
  }

  @override
  Future<Map<String, dynamic>?> loadReport(String key) async {
    return await _reports.record(key).get(_db!);
  }

  @override
  Future<List<Map<String, dynamic>>> listReports(String prefix) async {
    final records = await _reports.find(_db!);
    return records
        .where((r) => prefix.isEmpty || r.key.startsWith(prefix))
        .map((r) => {'key': r.key, ...r.value})
        .toList();
  }

  @override
  Future<void> clearAll() async {
    await _categories.delete(_db!);
    await _clients.delete(_db!);
    await _products.delete(_db!);
    await _stockMovements.delete(_db!);
    await _orders.delete(_db!);
    await _orderItems.delete(_db!);
    await _reports.delete(_db!);
    _nextCategoryId = 1;
    _nextProductId = 1;
    _nextMovementId = 1;
    _nextOrderId = 1;
    _nextOrderItemId = 1;
    _nextClientId = 1;
  }

  int? _asInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v);
    return null;
  }

  num? _asNum(dynamic v) {
    if (v == null) return null;
    if (v is num) return v;
    if (v is String) return num.tryParse(v);
    return null;
  }

  DateTime? _asDateTime(dynamic v) {
    if (v == null) return null;
    if (v is DateTime) return v;
    if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
    if (v is String) {
      final n = num.tryParse(v);
      if (n != null) return DateTime.fromMillisecondsSinceEpoch(n.toInt());
      return DateTime.tryParse(v);
    }
    return null;
  }

  /// Conversion texte sans jamais lever d'exception : un nombre stocké
  /// à la place d'un texte (ex. données importées du serveur) devient
  /// sa représentation texte au lieu de faire échouer la lecture.
  String? _asString(dynamic v) {
    if (v == null) return null;
    if (v is String) return v;
    if (v is num || v is bool) return v.toString();
    return null;
  }

  bool? _asBool(dynamic v) {
    if (v == null) return null;
    if (v is bool) return v;
    if (v is num) return v != 0;
    if (v is String) return v == '1' || v.toLowerCase() == 'true';
    return null;
  }

  List<DiscountTier> _asDiscountTiers(dynamic v) {
    if (v == null) return [];
    if (v is String) return Product.discountTiersFromJson(v);
    if (v is List) {
      try {
        return v
            .map((e) => DiscountTier.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      } catch (_) {
        return [];
      }
    }
    return [];
  }

  List<PackageTier> _asPackageTiers(dynamic v) {
    if (v == null) return [];
    if (v is String) return Product.packageTiersFromJson(v);
    if (v is List) {
      try {
        return v
            .map((e) => PackageTier.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      } catch (_) {
        return [];
      }
    }
    return [];
  }
}
