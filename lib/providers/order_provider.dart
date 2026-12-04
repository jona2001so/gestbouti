import 'package:flutter/material.dart';
import '../models/order.dart';
import '../models/stock_movement.dart';
import '../models/payment_record.dart';
import '../data/database_service.dart';
import '../services/sync_service.dart';
import 'client_provider.dart';
import 'stock_provider.dart';

class OrderProvider extends ChangeNotifier {
  final DatabaseService _db;
  final SyncService _sync;
  List<Order> _orders = [];
  bool _isLoading = false;

  OrderProvider(this._db, this._sync);

  List<Order> get orders => _orders;
  bool get isLoading => _isLoading;

  Future<void> loadOrders() async {
    _isLoading = true;
    notifyListeners();
    _orders = await _db.loadOrdersWithItems();
    _isLoading = false;
    notifyListeners();
  }

  Future<List<Order>> loadOrdersWithItems() async {
    _orders = await _db.loadOrdersWithItems();
    notifyListeners();
    return _orders;
  }

  Future<Order?> getOrderWithItems(int orderId) async {
    return _db.getOrderWithItems(orderId);
  }

  Future<void> addOrder(Order order) async {
    await _db.addOrder(order);
    _sync.syncOrder(order);
    _sync.updateStoreOrderStats(order.total);
    if (order.amountPaid > 0) {
      final record = PaymentRecord()
        ..orderId = order.id
        ..amount = order.amountPaid
        ..type = 'sale'
        ..createdAt = DateTime.now();
      await _db.addPaymentRecord(record);
      _sync.syncPaymentRecord(record);
    }
    await loadOrdersWithItems();
  }

  Future<void> updateOrderStatus(int orderId, OrderStatus status) async {
    await _db.updateOrderStatus(orderId, status);
    _sync.updateOrderStatus(orderId, status.index);
    await loadOrdersWithItems();
  }

  Future<void> cancelOrder(
    Order order, {
    StockProvider? stockProvider,
    ClientProvider? clientProvider,
  }) async {
    await _db.updateOrderStatus(order.id, OrderStatus.cancelled);
    _sync.updateOrderStatus(order.id, OrderStatus.cancelled.index);
    _sync.cancelStoreOrderStats(order.total);

    if (stockProvider != null) {
      final hadStockExit = stockProvider.movements.any((m) =>
          m.reason?.contains(order.orderNumber) == true &&
          (m.type == StockMoveType.exit ||
              m.type == StockMoveType.detailExit));
      if (hadStockExit) {
        for (final item in order.items) {
          final reversal = StockMovement()
            ..productId = item.productId
            ..type = item.sellByPackage ? StockMoveType.entry : StockMoveType.detailEntry
            ..quantity = item.quantity
            ..reason = 'Annulation - ${order.orderNumber}';
          await stockProvider.addMovement(reversal);
        }
      }
    }

    if (clientProvider != null && order.customerId != null) {
      final client = clientProvider.clients
          .where((c) => c.id == order.customerId)
          .firstOrNull;
      if (client != null) {
        client.balance -= (order.total - order.amountPaid);
        await clientProvider.updateClient(client);
      }
    }

    await loadOrdersWithItems();
  }

  Future<void> updatePayment(
    Order order,
    PaymentStatus newStatus,
    double newAmountPaid, {
    ClientProvider? clientProvider,
  }) async {
    final oldDue = order.total - order.amountPaid;
    final newDue = order.total - newAmountPaid;
    final balanceDelta = newDue - oldDue;
    final paymentAmount = newAmountPaid - order.amountPaid;

    await _db.updateOrderPayment(order.id, newStatus, newAmountPaid);
    order
      ..paymentStatus = newStatus
      ..amountPaid = newAmountPaid
      ..updatedAt = DateTime.now();
    _sync.syncOrder(order);

    if (paymentAmount > 0) {
      final record = PaymentRecord()
        ..orderId = order.id
        ..amount = paymentAmount
        ..type = 'debt_payment'
        ..createdAt = DateTime.now();
      await _db.addPaymentRecord(record);
      _sync.syncPaymentRecord(record);
    }

    if (clientProvider != null && order.customerId != null) {
      final client = clientProvider.clients
          .where((c) => c.id == order.customerId)
          .firstOrNull;
      if (client != null) {
        client.balance += balanceDelta;
        await clientProvider.updateClient(client);
      }
    }

    await loadOrdersWithItems();
  }

  /// Revenu total du mois en cours (remis automatiquement à 0 à chaque fin de mois).
  double get totalRevenue {
    final now = DateTime.now();
    return _orders
        .where(
          (o) =>
              o.status == OrderStatus.completed &&
              o.createdAt != null &&
              o.createdAt!.year == now.year &&
              o.createdAt!.month == now.month,
        )
        .fold(0.0, (sum, o) => sum + o.total);
  }

  int get pendingCount {
    return _orders.where((o) => o.status == OrderStatus.pending).length;
  }

  int get todayOrderCount {
    final today = DateTime.now();
    return _orders
        .where(
          (o) =>
              o.status == OrderStatus.completed &&
              o.createdAt != null &&
              o.createdAt!.year == today.year &&
              o.createdAt!.month == today.month &&
              o.createdAt!.day == today.day,
        )
        .length;
  }

  Future<double> getDailyCashReceived() => getDailyCashReceivedFor(DateTime.now());

  Future<double> getDailyCashReceivedFor(DateTime day) async {
    final records = await _db.loadPaymentRecords();
    final today = DateTime(day.year, day.month, day.day);
    final orders = await _db.loadOrders();
    final cancelledIds = orders
        .where((o) => o.status == OrderStatus.cancelled)
        .map((o) => o.id)
        .toSet();
    final ordersWithRecord = records.map((r) => r.orderId).toSet();
    final fromRecords = records
        .where((r) =>
            r.createdAt != null &&
            r.createdAt!.year == today.year &&
            r.createdAt!.month == today.month &&
            r.createdAt!.day == today.day &&
            !cancelledIds.contains(r.orderId))
        .fold<double>(0.0, (sum, r) => sum + r.amount);
    final fromOrdersWithoutRecord = orders
        .where((o) =>
            o.status == OrderStatus.completed &&
            o.amountPaid > 0 &&
            o.createdAt != null &&
            o.createdAt!.year == today.year &&
            o.createdAt!.month == today.month &&
            o.createdAt!.day == today.day &&
            !ordersWithRecord.contains(o.id))
        .fold<double>(0.0, (sum, o) => sum + o.amountPaid);
    return fromRecords + fromOrdersWithoutRecord;
  }

  double revenueForDay(DateTime day) {
    return _orders
        .where(
          (o) =>
              o.status == OrderStatus.completed &&
              o.createdAt != null &&
              o.createdAt!.year == day.year &&
              o.createdAt!.month == day.month &&
              o.createdAt!.day == day.day,
        )
        .fold(0.0, (sum, o) => sum + o.total);
  }

  int orderCountForDay(DateTime day) {
    return _orders
        .where(
          (o) =>
              o.status == OrderStatus.completed &&
              o.createdAt != null &&
              o.createdAt!.year == day.year &&
              o.createdAt!.month == day.month &&
              o.createdAt!.day == day.day,
        )
        .length;
  }

  double _pctChange(double today, double yesterday) {
    if (yesterday <= 0) return today > 0 ? 100 : 0;
    return ((today - yesterday) / yesterday) * 100;
  }

  double get todayRevenuePct {
    final now = DateTime.now();
    final yesterday = now.subtract(const Duration(days: 1));
    return _pctChange(revenueForDay(now), revenueForDay(yesterday));
  }

  double get todayOrderCountPct {
    final now = DateTime.now();
    final yesterday = now.subtract(const Duration(days: 1));
    return _pctChange(
      orderCountForDay(now).toDouble(),
      orderCountForDay(yesterday).toDouble(),
    );
  }

  Future<double> todayCashPct() async {
    final now = DateTime.now();
    final yesterday = now.subtract(const Duration(days: 1));
    final todayVal = await getDailyCashReceivedFor(now);
    final yesterdayVal = await getDailyCashReceivedFor(yesterday);
    return _pctChange(todayVal, yesterdayVal);
  }

  void clearCache() {
    _orders.clear();
    notifyListeners();
  }
}
