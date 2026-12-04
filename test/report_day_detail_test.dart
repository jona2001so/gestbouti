import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:gestbouti/data/database_service.dart';
import 'package:gestbouti/models/category.dart';
import 'package:gestbouti/models/client.dart';
import 'package:gestbouti/models/order.dart';
import 'package:gestbouti/models/payment_record.dart';
import 'package:gestbouti/models/product.dart';
import 'package:gestbouti/models/stock_movement.dart';
import 'package:gestbouti/providers/order_provider.dart';
import 'package:gestbouti/providers/report_provider.dart';
import 'package:gestbouti/services/sync_service.dart';

class _FakeDb implements DatabaseService {
  _FakeDb({required this.orders, required this.payments});
  final List<Order> orders;
  final List<PaymentRecord> payments;
  final List<StockMovement> movements = const [];

  @override
  void Function()? onDataChanged;

  @override
  Future<void> init() async {}
  @override
  Future<void> initForStore(String storeId) async {}
  @override
  Future<bool> hasLocalData() async => false;
  @override
  Future<bool> adoptGlobalDataIfEmpty() async => false;
  @override
  Future<List<LocalStoreInfo>> listLocalStores() async => [];
  @override
  Future<int> importLocalStore(String? storeId) async => 0;

  @override
  Future<List<Order>> loadOrders() async => orders;
  @override
  Future<List<Order>> loadOrdersWithItems() async => orders;
  @override
  Future<List<Order>> loadOrdersInRange(DateTime start, DateTime end) async =>
      orders.where((o) {
        final c = o.createdAt;
        return c != null && !c.isBefore(start) && !c.isAfter(end);
      }).toList();
  @override
  Future<Order?> getOrderWithItems(int orderId) async {
    for (final o in orders) {
      if (o.id == orderId) return o;
    }
    return null;
  }
  @override
  Future<void> addOrder(Order order) async {}
  @override
  Future<void> updateOrderStatus(int orderId, OrderStatus status) async {}
  @override
  Future<void> updateOrderPayment(int orderId, PaymentStatus paymentStatus, double amountPaid) async {}

  @override
  Future<List<PaymentRecord>> loadPaymentRecords() async => payments;
  @override
  Future<void> addPaymentRecord(PaymentRecord record) async {}
  @override
  Future<List<PaymentRecord>> getPaymentsForOrder(int orderId) async => [];
  @override
  Future<void> importPaymentRecord(int id, Map<String, dynamic> data) async {}

  @override
  Future<List<StockMovement>> loadStockMovements() async => movements;
  @override
  Future<void> addStockMovement(StockMovement movement) async {}
  @override
  Future<List<StockMovement>> getMovementsForProduct(int productId) async => [];

  @override
  Future<void> addCategory(Category category) async {}
  @override
  Future<void> addClient(Client client) async {}
  @override
  Future<void> addProduct(Product product) async {}
  @override
  Future<List<Category>> loadCategories() async => [];
  @override
  Future<List<Client>> loadClients() async => [];
  @override
  Future<List<Product>> loadProducts() async => [];
  @override
  Future<void> clearAll() async {}
  @override
  Future<void> deleteCategory(int id) async {}
  @override
  Future<void> deleteClient(int id) async {}
  @override
  Future<void> deleteProduct(int id) async {}
  @override
  Future<Product?> getProduct(int id) async => null;
  @override
  Future<String?> getSetting(String key) async => null;
  @override
  Future<void> importCategory(int id, Map<String, dynamic> data) async {}
  @override
  Future<void> importClient(int id, Map<String, dynamic> data) async {}
  @override
  Future<void> importOrder(int id, Map<String, dynamic> data) async {}
  @override
  Future<void> importOrderItem(int id, int orderId, Map<String, dynamic> data) async {}
  @override
  Future<void> importProduct(int id, Map<String, dynamic> data) async {}
  @override
  Future<void> importSettings(Map<String, dynamic> data) async {}
  @override
  Future<void> importStockMovement(int id, Map<String, dynamic> data) async {}
  @override
  Future<void> importReport(String key, Map<String, dynamic> data) async {}
  @override
  Future<Map<String, dynamic>?> loadReport(String key) async => null;
  @override
  Future<List<Map<String, dynamic>>> listReports(String prefix) async => [];
  @override
  Future<void> saveReport(String key, Map<String, dynamic> data) async {}
  @override
  Future<void> setSetting(String key, String value) async {}
  @override
  Future<void> updateCategory(Category category) async {}
  @override
  Future<void> updateClient(Client client) async {}
  @override
  Future<void> updateProduct(Product product) async {}
  @override
  Future<void> updateProductStock(int productId, double quantity) async {}
}

Future<void> main() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr');

  final now = DateTime.now();

  Order today(int id, String seller, double total, double profit) {
    final o = Order()
      ..id = id
      ..orderNumber = 'F-$id'
      ..status = OrderStatus.completed
      ..sellerName = seller
      ..subtotal = total
      ..total = total
      ..totalProfit = profit
      ..amountPaid = total
      ..paymentStatus = PaymentStatus.paid
      ..createdAt = now;
    o.items.add(OrderItem()
      ..orderId = id
      ..productId = 1
      ..productName = 'Produit $id'
      ..quantity = 1
      ..unitPrice = total
      ..totalPrice = total
      ..costPrice = total - profit);
    return o;
  }

  Order yesterday(int id, String seller) {
    final o = today(id, seller, 999, 10);
    o.createdAt = now.subtract(const Duration(days: 1));
    return o;
  }

  final cancelled = Order()
    ..id = 500
    ..orderNumber = 'F-C'
    ..status = OrderStatus.cancelled
    ..sellerName = 'A'
    ..subtotal = 77
    ..total = 77
    ..createdAt = now;

  final orders = [
    today(1, 'A', 100, 30),
    today(2, 'B', 50, 10),
    today(3, 'A', 40, 8),
    yesterday(4, 'A'),
    cancelled,
  ];

  final payments = <PaymentRecord>[
    PaymentRecord()..orderId = 1..amount = 100..type = 'sale'..createdAt = now,
    PaymentRecord()..orderId = 2..amount = 50..type = 'sale'..createdAt = now,
    PaymentRecord()..orderId = 3..amount = 10..type = 'debt_payment'..createdAt = now,
    PaymentRecord()..orderId = 4..amount = 999..type = 'sale'..createdAt = now.subtract(const Duration(days: 1)),
    PaymentRecord()..orderId = 500..amount = 999..type = 'sale'..createdAt = now,
  ];

  test('computeDetailedDailyData filtre les paiements par vendeur et par jour', () async {
    final db = _FakeDb(orders: orders, payments: payments);
    final orderProv = OrderProvider(db, SyncService(db));
    await orderProv.loadOrders();
    final reportProv = ReportProvider(orderProv, db, SyncService(db));

    // Tous les vendeurs
    reportProv.setSeller(null);
    final all = await reportProv.computeDetailedDailyData();
    expect(all.orderCount, 3);
    expect(all.revenue, 190);
    expect(all.cashReceived, 150, reason: 'exclut payments yesterday + cancelled + debt');
    expect(all.debtPayments, 10);
    expect(all.debtsCreated, 0);

    // Tour du vendeur A uniquement
    reportProv.setSeller('A');
    final a = await reportProv.computeDetailedDailyData();
    expect(a.orderCount, 2);
    expect(a.revenue, 140);
    expect(a.cashReceived, 100, reason: 'seuls les paiements des commandes de A');
    expect(a.debtPayments, 10);

    // Tour du vendeur B uniquement
    reportProv.setSeller('B');
    final b = await reportProv.computeDetailedDailyData();
    expect(b.orderCount, 1);
    expect(b.revenue, 50);
    expect(b.cashReceived, 50);
  });

  test('computeDetailedDailyData ne crashe pas si la table paiements est indisponible', () async {
    final db = _ThrowOnPaymentsDb();
    final orderProv = OrderProvider(db, SyncService(db));
    await orderProv.loadOrders();
    final reportProv = ReportProvider(orderProv, db, SyncService(db));
    final result = await reportProv.computeDetailedDailyData();
    expect(result, isNotNull);
    expect(result.orderCount, 0);
    expect(result.cashReceived, 0);
    expect(result.debtPayments, 0);
  });

  test('vue hebdo inclut les ventes de lundi matin quelle que soit l\'heure actuelle', () async {
    final ref = DateTime.now();
    final mondayMorning = DateTime(ref.year, ref.month, ref.day)
        .subtract(Duration(days: ref.weekday - 1))
        .add(const Duration(minutes: 1));
    final o = Order()
      ..id = 10
      ..orderNumber = 'F-10'
      ..status = OrderStatus.completed
      ..sellerName = 'A'
      ..subtotal = 200
      ..total = 200
      ..totalProfit = 50
      ..amountPaid = 200
      ..paymentStatus = PaymentStatus.paid
      ..createdAt = mondayMorning;
    final db = _FakeDb(orders: [o], payments: const []);
    final orderProv = OrderProvider(db, SyncService(db));
    await orderProv.loadOrders();
    final reportProv = ReportProvider(orderProv, db, SyncService(db));

    final week = await reportProv.computePeriodDetailData(ReportPeriod.week);
    expect(week.orderCount, 1,
        reason: 'une vente de lundi matin fait partie de la semaine en cours');
    expect(week.revenue, 200);
  });
}

class _ThrowOnPaymentsDb extends _FakeDb {
  _ThrowOnPaymentsDb() : super(orders: const [], payments: const []);
  @override
  Future<List<PaymentRecord>> loadPaymentRecords() async => throw Exception('db table payment_records introuvable');

  @override
  Future<List<Order>> loadOrders() async => [];
  @override
  Future<List<Order>> loadOrdersWithItems() async => [];
}