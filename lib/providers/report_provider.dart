import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/order.dart';
import '../models/payment_record.dart';
import '../models/stock_movement.dart';
import '../models/order.dart' as models;
import '../data/database_service.dart';
import '../services/sync_service.dart';
import 'order_provider.dart';

enum ReportPeriod { day, week, month, year }

class ReportData {
  final double revenue;
  final double profit;
  final int orderCount;
  final double cashReceived;
  final double debtPayments;
  final List<ChartPoint> revenueChart;
  final List<ChartPoint> profitChart;
  final List<ChartPoint> orderCountChart;

  ReportData({
    this.revenue = 0,
    this.profit = 0,
    this.orderCount = 0,
    this.cashReceived = 0,
    this.debtPayments = 0,
    this.revenueChart = const [],
    this.profitChart = const [],
    this.orderCountChart = const [],
  });

  Map<String, dynamic> toMap() => {
    'revenue': revenue,
    'profit': profit,
    'orderCount': orderCount,
    'cashReceived': cashReceived,
    'debtPayments': debtPayments,
    'revenueChart': revenueChart
        .map((c) => {'label': c.label, 'value': c.value})
        .toList(),
    'profitChart': profitChart
        .map((c) => {'label': c.label, 'value': c.value})
        .toList(),
    'orderCountChart': orderCountChart
        .map((c) => {'label': c.label, 'value': c.value})
        .toList(),
  };

  factory ReportData.fromMap(Map<String, dynamic> map) => ReportData(
    revenue: (map['revenue'] as num?)?.toDouble() ?? 0,
    profit: (map['profit'] as num?)?.toDouble() ?? 0,
     orderCount: (map['orderCount'] as num?)?.toInt() ?? 0,
    cashReceived: (map['cashReceived'] as num?)?.toDouble() ?? 0,
    debtPayments: (map['debtPayments'] as num?)?.toDouble() ?? 0,
    revenueChart:
        (map['revenueChart'] as List?)
            ?.map(
              (c) => ChartPoint(
                c['label'] as String? ?? '',
                (c['value'] as num?)?.toDouble() ?? 0,
              ),
            )
            .toList() ??
        [],
    profitChart:
        (map['profitChart'] as List?)
            ?.map(
              (c) => ChartPoint(
                c['label'] as String? ?? '',
                (c['value'] as num?)?.toDouble() ?? 0,
              ),
            )
            .toList() ??
        [],
    orderCountChart:
        (map['orderCountChart'] as List?)
            ?.map(
              (c) => ChartPoint(
                c['label'] as String? ?? '',
                (c['value'] as num?)?.toDouble() ?? 0,
              ),
            )
            .toList() ??
        [],
  );
}

class ChartPoint {
  final String label;
  final double value;
  ChartPoint(this.label, this.value);
}

class DailyReportDetail {
  final double revenue;
  final double profit;
  final int orderCount;
  final double cashReceived;
  final double debtPayments;
  final double debtsCreated;
  final List<Order> orders;
  final List<PaymentRecord> paymentRecords;
  final List<StockMovement> stockMovements;
  final Map<String, double> topProducts;
  final Map<String, double> topProductsProfit;

  DailyReportDetail({
    this.revenue = 0,
    this.profit = 0,
    this.orderCount = 0,
    this.cashReceived = 0,
    this.debtPayments = 0,
    this.debtsCreated = 0,
    this.orders = const [],
    this.paymentRecords = const [],
    this.stockMovements = const [],
    this.topProducts = const {},
    this.topProductsProfit = const {},
  });
}

class ReportProvider extends ChangeNotifier {
  final OrderProvider _orderProvider;
  final DatabaseService _db;
  final SyncService _sync;
  ReportPeriod _selectedPeriod = ReportPeriod.day;
  String? _selectedSeller;
  DateTime? _anchorDate;
  ReportData? _data;

  ReportProvider(this._orderProvider, this._db, this._sync);

  ReportPeriod get selectedPeriod => _selectedPeriod;
  String? get selectedSeller => _selectedSeller;
  DateTime? get anchorDate => _anchorDate;
  ReportData? get data => _data;

  Future<void> setPeriod(ReportPeriod period) async {
    _selectedPeriod = period;
    await _computeFromLoadedOrders();
  }

  Future<void> setSeller(String? seller) async {
    _selectedSeller = seller;
    await _computeFromLoadedOrders();
    notifyListeners();
  }

  Future<void> setAnchorDate(DateTime? date) async {
    _anchorDate = date;
    await _computeFromLoadedOrders();
  }

  Future<void> recompute() async {
    await _computeFromLoadedOrders();
  }

  Future<void> refresh() async {
    final now = DateTime.now();
    final key = _reportKey(_selectedPeriod, now);
    final saved = await _db.loadReport(key);
    if (saved != null) {
      _data = ReportData.fromMap(saved);
      notifyListeners();
    }
    await _orderProvider.loadOrdersWithItems();
    await _computeFromLoadedOrders();
  }

  String _reportKey(ReportPeriod period, DateTime now) {
    final sellerSuffix = _selectedSeller != null && _selectedSeller!.isNotEmpty ? '_$_selectedSeller' : '';
    switch (period) {
      case ReportPeriod.day:
        return 'daily_${DateFormat('yyyyMMdd').format(now)}$sellerSuffix';
      case ReportPeriod.week:
        return 'weekly_${DateFormat("yyyy\'_W\'ww").format(now)}$sellerSuffix';
      case ReportPeriod.month:
        return 'monthly_${DateFormat('yyyyMM').format(now)}$sellerSuffix';
      case ReportPeriod.year:
        return 'yearly_${DateFormat('yyyy').format(now)}$sellerSuffix';
    }
  }

  Future<void> _computeFromLoadedOrders() async {
    final allOrders = _orderProvider.orders;
    final now = _anchorDate ?? DateTime.now();

    var orders = allOrders
        .where((o) => o.status == OrderStatus.completed)
        .toList();

    if (_selectedSeller != null && _selectedSeller!.isNotEmpty) {
      orders = orders.where((o) => o.sellerName == _selectedSeller).toList();
    }

    List<Order> filtered;
    List<DateTime> buckets;

    switch (_selectedPeriod) {
      case ReportPeriod.day:
        filtered = orders.where((o) => _isSameDay(o.createdAt, now)).toList();
        buckets = _generateDayBuckets(now);
      case ReportPeriod.week:
        filtered = orders.where((o) => _isSameWeek(o.createdAt, now)).toList();
        buckets = _generateWeekBuckets(now);
      case ReportPeriod.month:
        filtered = orders.where((o) => _isSameMonth(o.createdAt, now)).toList();
        buckets = _generateMonthBuckets(now);
      case ReportPeriod.year:
        filtered = orders.where((o) => _isSameYear(o.createdAt, now)).toList();
        buckets = _generateYearBuckets(now);
    }

    final revenue = filtered.fold(0.0, (s, o) => s + o.total);
    final profit = filtered.fold(0.0, (s, o) => s + o.totalProfit);
    final orderCount = filtered.length;

    final cancelledOrderIds = allOrders
        .where((o) => o.status == OrderStatus.cancelled)
        .map((o) => o.id)
        .toSet();
    final filteredOrderIds = filtered.map((o) => o.id).toSet();

    double cashReceived = 0;
    double debtPayments = 0;
    try {
      final allPayments = await _db.loadPaymentRecords();
      final ordersWithRecord = <int>{};
      for (final r in allPayments) {
        if (r.createdAt == null) continue;
        if (cancelledOrderIds.contains(r.orderId)) continue;
        if (!filteredOrderIds.contains(r.orderId)) continue;
        ordersWithRecord.add(r.orderId);
        if (r.type == 'sale' || r.type == 'payment') {
          cashReceived += r.amount;
        } else if (r.type == 'debt_payment') {
          debtPayments += r.amount;
        }
      }
      for (final o in filtered) {
        if (!ordersWithRecord.contains(o.id) && o.amountPaid > 0) {
          cashReceived += o.amountPaid;
        }
      }
    } catch (_) {}

    final revenueChart = buckets.map((b) {
      final periodOrders = filtered
          .where((o) => _isInBucket(o.createdAt, b, _selectedPeriod))
          .toList();
      final val = periodOrders.fold(0.0, (s, o) => s + o.total);
      return ChartPoint(_formatBucket(b, _selectedPeriod), val);
    }).toList();

    final profitChart = buckets.map((b) {
      final periodOrders = filtered
          .where((o) => _isInBucket(o.createdAt, b, _selectedPeriod))
          .toList();
      final val = periodOrders.fold(0.0, (s, o) => s + o.totalProfit);
      return ChartPoint(_formatBucket(b, _selectedPeriod), val);
    }).toList();

    final orderCountChart = buckets.map((b) {
      final count = filtered
          .where((o) => _isInBucket(o.createdAt, b, _selectedPeriod))
          .length;
      return ChartPoint(_formatBucket(b, _selectedPeriod), count.toDouble());
    }).toList();

    _data = ReportData(
      revenue: revenue,
      profit: profit,
      orderCount: orderCount,
      cashReceived: cashReceived,
      debtPayments: debtPayments,
      revenueChart: revenueChart,
      profitChart: profitChart,
      orderCountChart: orderCountChart,
    );
    notifyListeners();
    _saveCurrentReport();
  }

  void _saveCurrentReport() {
    if (_data == null) return;
    final now = DateTime.now();
    final key = _reportKey(_selectedPeriod, now);
    _db.saveReport(key, _data!.toMap());
    _sync.syncReport(key, _data!.toMap());
  }

  bool _isSameDay(DateTime? dt, DateTime now) {
    if (dt == null) return false;
    return dt.year == now.year && dt.month == now.month && dt.day == now.day;
  }

  bool _isSameWeek(DateTime? dt, DateTime now) {
    if (dt == null) return false;
    final today = DateTime(now.year, now.month, now.day);
    final startOfWeek = today.subtract(Duration(days: now.weekday - 1));
    final endOfWeek = startOfWeek.add(const Duration(days: 7));
    return !dt.isBefore(startOfWeek) && dt.isBefore(endOfWeek);
  }

  bool _isSameMonth(DateTime? dt, DateTime now) {
    if (dt == null) return false;
    return dt.year == now.year && dt.month == now.month;
  }

  bool _isSameYear(DateTime? dt, DateTime now) {
    if (dt == null) return false;
    return dt.year == now.year;
  }

  bool _isInBucket(DateTime? dt, DateTime bucketStart, ReportPeriod period) {
    if (dt == null) return false;
    switch (period) {
      case ReportPeriod.day:
        return dt.hour >= bucketStart.hour && dt.hour < bucketStart.hour + 1;
      case ReportPeriod.week:
        return _isSameDay(dt, bucketStart);
      case ReportPeriod.month:
        return !dt.isBefore(bucketStart) &&
            dt.isBefore(bucketStart.add(const Duration(days: 7)));
      case ReportPeriod.year:
        return _isSameMonth(dt, bucketStart);
    }
  }

  List<DateTime> _generateDayBuckets(DateTime now) {
    return List.generate(24, (i) => DateTime(now.year, now.month, now.day, i));
  }

  List<DateTime> _generateWeekBuckets(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final start = today.subtract(Duration(days: now.weekday - 1));
    return List.generate(7, (i) => start.add(Duration(days: i)));
  }

  List<DateTime> _generateMonthBuckets(DateTime now) {
    final start = DateTime(now.year, now.month, 1);
    final weeks = ((DateTime(now.year, now.month + 1, 0).day - 1) ~/ 7) + 1;
    return List.generate(weeks, (i) => start.add(Duration(days: i * 7)));
  }

  List<DateTime> _generateYearBuckets(DateTime now) {
    return List.generate(12, (i) => DateTime(now.year, i + 1, 1));
  }

  String _formatBucket(DateTime dt, ReportPeriod period) {
    switch (period) {
      case ReportPeriod.day:
        return '${dt.hour}h';
      case ReportPeriod.week:
        return DateFormat('EEE', 'fr').format(dt);
      case ReportPeriod.month:
        return 'S${(dt.day ~/ 7) + 1}';
      case ReportPeriod.year:
        return DateFormat('MMM', 'fr').format(dt);
    }
  }

  double get totalProfit {
    return _orderProvider.orders
        .where((o) => o.status == OrderStatus.completed)
        .fold(0.0, (s, o) => s + o.totalProfit);
  }

  Future<String> generateReportText() async {
    if (_data == null) return '';
    final buf = StringBuffer();
    final nf = NumberFormat.currency(
      locale: 'fr',
      symbol: 'FCFA',
      decimalDigits: 0,
    );
    final periodLabels = {
      ReportPeriod.day: 'Jour',
      ReportPeriod.week: 'Semaine',
      ReportPeriod.month: 'Mois',
      ReportPeriod.year: 'Année',
    };

    buf.writeln('=== RAPPORT DE VENTES ===');
    buf.writeln('Période: ${periodLabels[_selectedPeriod]}');
    buf.writeln(
      'Date: ${DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now())}',
    );
    buf.writeln('');
    buf.writeln('Chiffre d\'affaires: ${nf.format(_data!.revenue)}');
    buf.writeln('Bénéfice: ${nf.format(_data!.profit)}');
    buf.writeln('Commandes: ${_data!.orderCount}');
    buf.writeln('Encaissements: ${nf.format(_data!.cashReceived)}');
    buf.writeln('Paiements dettes: ${nf.format(_data!.debtPayments)}');
    buf.writeln('');
    buf.writeln('--- Évolution ---');
    for (var i = 0; i < _data!.revenueChart.length; i++) {
      buf.writeln(
        '${_data!.revenueChart[i].label}: ${nf.format(_data!.revenueChart[i].value)} (CA) / ${nf.format(_data!.profitChart[i].value)} (Bénéfice)',
      );
    }
    return buf.toString();
  }

  Future<DailyReportDetail> computeDetailedDailyData({DateTime? anchor}) async {
    final now = anchor ?? DateTime.now();
    var allOrders = _orderProvider.orders
        .where((o) => o.status == OrderStatus.completed)
        .where((o) => _isSameDay(o.createdAt, now))
        .toList()
      ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));

    if (_selectedSeller != null && _selectedSeller!.isNotEmpty) {
      allOrders = allOrders.where((o) => o.sellerName == _selectedSeller).toList();
    }

    final cancelledOrderIds = _orderProvider.orders
        .where((o) => o.status == OrderStatus.cancelled)
        .map((o) => o.id)
        .toSet();

    final orderIds = allOrders.map((o) => o.id).toSet();

    List<PaymentRecord> todayPayments = [];
    try {
      final allPayments = await _db.loadPaymentRecords();
      todayPayments = allPayments
          .where((r) =>
              r.createdAt != null &&
              _isSameDay(r.createdAt, now) &&
              orderIds.contains(r.orderId))
          .toList();
    } catch (_) {}

    List<StockMovement> todayMovements = [];
    try {
      final allMovements = await _db.loadStockMovements();
      todayMovements = allMovements
          .where((m) => m.createdAt != null && _isSameDay(m.createdAt, now))
          .toList();
    } catch (_) {}

    final revenue = allOrders.fold(0.0, (s, o) => s + o.total);
    final profit = allOrders.fold(0.0, (s, o) => s + o.totalProfit);

    double cashReceived = 0;
    double debtPayments = 0;
    for (final r in todayPayments) {
      if (cancelledOrderIds.contains(r.orderId)) continue;
      if (r.type == 'sale') {
        cashReceived += r.amount;
      } else if (r.type == 'debt_payment') {
        debtPayments += r.amount;
      }
    }

    double debtsCreated = 0;
    for (final o in allOrders) {
      if (o.amountPaid < o.total) {
        debtsCreated += o.total - o.amountPaid;
      }
    }

    final topProducts = <String, double>{};
    final topProductsProfit = <String, double>{};
    for (final o in allOrders) {
      for (final item in o.items) {
        topProducts[item.productName] =
            (topProducts[item.productName] ?? 0) + item.quantity;
        if (item.costPrice != null) {
          final itemProfit = item.totalPrice - item.costPrice! * item.quantity;
          topProductsProfit[item.productName] =
              (topProductsProfit[item.productName] ?? 0) + itemProfit;
        }
      }
    }
    final sortedProducts = topProducts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final topProductsMap = Map.fromEntries(sortedProducts.take(5));
    final topProductsProfitMap = Map.fromEntries(
      sortedProducts.take(5).map((e) => MapEntry(e.key, topProductsProfit[e.key] ?? 0)),
    );

    return DailyReportDetail(
      revenue: revenue,
      profit: profit,
      orderCount: allOrders.length,
      cashReceived: cashReceived,
      debtPayments: debtPayments,
      debtsCreated: debtsCreated,
      orders: allOrders,
      paymentRecords: todayPayments,
      stockMovements: todayMovements,
      topProducts: topProductsMap,
      topProductsProfit: topProductsProfitMap,
    );
  }

  String periodTitle(ReportPeriod period, {DateTime? anchor}) {
    final now = anchor ?? DateTime.now();
    switch (period) {
      case ReportPeriod.day:
        return DateFormat('EEEE dd MMMM yyyy', 'fr').format(now);
      case ReportPeriod.week:
        final start = now.subtract(Duration(days: now.weekday - 1));
        final end = start.add(const Duration(days: 6));
        return '${DateFormat('dd MMM', 'fr').format(start)} - ${DateFormat('dd MMM yyyy', 'fr').format(end)}';
      case ReportPeriod.month:
        return DateFormat('MMMM yyyy', 'fr').format(now);
      case ReportPeriod.year:
        return DateFormat('yyyy').format(now);
    }
  }

  String periodLabel(ReportPeriod period) {
    switch (period) {
      case ReportPeriod.day:
        return 'Journalier';
      case ReportPeriod.week:
        return 'Hebdomadaire';
      case ReportPeriod.month:
        return 'Mensuel';
      case ReportPeriod.year:
        return 'Annuel';
    }
  }

  Future<PeriodReportDetail> computePeriodDetailData(ReportPeriod period, {DateTime? anchor}) async {
    final now = anchor ?? DateTime.now();
    final allOrders = _orderProvider.orders;
    final completedOrders = allOrders
        .where((o) => o.status == OrderStatus.completed)
        .toList();

    var sellerOrders = _selectedSeller != null && _selectedSeller!.isNotEmpty
        ? completedOrders.where((o) => o.sellerName == _selectedSeller).toList()
        : completedOrders;

    List<Order> filtered;
    List<DateTime> buckets;

    switch (period) {
      case ReportPeriod.day:
        filtered = sellerOrders.where((o) => _isSameDay(o.createdAt, now)).toList();
        buckets = _generateDayBuckets(now);
      case ReportPeriod.week:
        filtered = sellerOrders.where((o) => _isSameWeek(o.createdAt, now)).toList();
        buckets = _generateWeekBuckets(now);
      case ReportPeriod.month:
        filtered = sellerOrders.where((o) => _isSameMonth(o.createdAt, now)).toList();
        buckets = _generateMonthBuckets(now);
      case ReportPeriod.year:
        filtered = sellerOrders.where((o) => _isSameYear(o.createdAt, now)).toList();
        buckets = _generateYearBuckets(now);
    }

    filtered.sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));

    final cancelledOrderIds = allOrders
        .where((o) => o.status == OrderStatus.cancelled)
        .map((o) => o.id)
        .toSet();
    final filteredOrderIds = filtered.map((o) => o.id).toSet();

    final revenue = filtered.fold(0.0, (s, o) => s + o.total);
    final profit = filtered.fold(0.0, (s, o) => s + o.totalProfit);

    double cashReceived = 0;
    double debtPayments = 0;
    try {
      final allPayments = await _db.loadPaymentRecords();
      final ordersWithRecord = <int>{};
      for (final r in allPayments) {
        if (r.createdAt == null) continue;
        if (cancelledOrderIds.contains(r.orderId)) continue;
        if (!filteredOrderIds.contains(r.orderId)) continue;
        ordersWithRecord.add(r.orderId);
        if (r.type == 'sale' || r.type == 'payment') {
          cashReceived += r.amount;
        } else if (r.type == 'debt_payment') {
          debtPayments += r.amount;
        }
      }
      for (final o in filtered) {
        if (!ordersWithRecord.contains(o.id) && o.amountPaid > 0) {
          cashReceived += o.amountPaid;
        }
      }
    } catch (_) {}

    double debtsCreated = 0;
    for (final o in filtered) {
      if (o.amountPaid < o.total) {
        debtsCreated += o.total - o.amountPaid;
      }
    }

    final revenueChart = buckets.map((b) {
      final periodOrders = filtered
          .where((o) => _isInBucket(o.createdAt, b, period))
          .toList();
      final val = periodOrders.fold(0.0, (s, o) => s + o.total);
      return ChartPoint(_formatBucket(b, period), val);
    }).toList();
    final profitChart = buckets.map((b) {
      final periodOrders = filtered
          .where((o) => _isInBucket(o.createdAt, b, period))
          .toList();
      final val = periodOrders.fold(0.0, (s, o) => s + o.totalProfit);
      return ChartPoint(_formatBucket(b, period), val);
    }).toList();

    final orderCountChart = buckets.map((b) {
      final count = filtered
          .where((o) => _isInBucket(o.createdAt, b, period))
          .length;
      return ChartPoint(_formatBucket(b, period), count.toDouble());
    }).toList();

    final margeChart = List.generate(buckets.length, (i) {
      final rev = revenueChart[i].value;
      final prof = profitChart[i].value;
      final marge = rev > 0 ? (prof / rev * 100) : 0.0;
      return ChartPoint(revenueChart[i].label, marge);
    });

    final topProducts = <String, double>{};
    final topProductsProfit = <String, double>{};
    for (final o in filtered) {
      for (final item in o.items) {
        topProducts[item.productName] =
            (topProducts[item.productName] ?? 0) + item.quantity;
        if (item.costPrice != null) {
          final itemProfit = item.totalPrice - item.costPrice! * item.quantity;
          topProductsProfit[item.productName] =
              (topProductsProfit[item.productName] ?? 0) + itemProfit;
        }
      }
    }
    final sortedProducts = topProducts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final topProductsMap = Map.fromEntries(sortedProducts.take(10));
    final topProductsProfitMap = Map.fromEntries(
      sortedProducts.take(10).map((e) => MapEntry(e.key, topProductsProfit[e.key] ?? 0)),
    );

    return PeriodReportDetail(
      period: period,
      revenue: revenue,
      profit: profit,
      orderCount: filtered.length,
      cashReceived: cashReceived,
      debtPayments: debtPayments,
      debtsCreated: debtsCreated,
      orders: filtered,
      revenueChart: revenueChart,
      profitChart: profitChart,
      orderCountChart: orderCountChart,
      margeChart: margeChart,
      cashReceivedChart: const [],
      debtPaymentsChart: const [],
      debtsCreatedChart: const [],
      topProducts: topProductsMap,
      topProductsProfit: topProductsProfitMap,
    );
  }

  List<PeriodSummary> summarizePeriods(ReportPeriod period, {String? seller}) {
    final completed = _orderProvider.orders
        .where((o) => o.status == OrderStatus.completed)
        .toList();

    if (seller != null && seller.isNotEmpty) {
      completed.removeWhere((o) => o.sellerName != seller);
    }

    final map = <DateTime, List<Order>>{};
    for (final o in completed) {
      final a = o.createdAt;
      if (a == null) continue;
      final key = bucketAnchor(a, period);
      (map[key] ??= []).add(o);
    }

    final keys = map.keys.toList()..sort((x, y) => y.compareTo(x));
    return keys.map((k) {
      final list = map[k]!;
      final revenue = list.fold(0.0, (s, o) => s + o.total);
      final profit = list.fold(0.0, (s, o) => s + o.totalProfit);
      return PeriodSummary(
        anchor: k,
        period: period,
        revenue: revenue,
        profit: profit,
        orderCount: list.length,
      );
    }).toList();
  }


  static DateTime bucketAnchor(DateTime d, ReportPeriod period) {
    switch (period) {
      case ReportPeriod.day:
        return DateTime(d.year, d.month, d.day);
      case ReportPeriod.week:
        final start = d.subtract(Duration(days: d.weekday - 1));
        return DateTime(start.year, start.month, start.day);
      case ReportPeriod.month:
        return DateTime(d.year, d.month);
      case ReportPeriod.year:
        return DateTime(d.year);
    }
  }

  static String bucketLabel(DateTime anchor, ReportPeriod period) {
    switch (period) {
      case ReportPeriod.day:
        return DateFormat('EEEE dd MMM yyyy', 'fr').format(anchor);
      case ReportPeriod.week:
        final end = anchor.add(const Duration(days: 6));
        return '${DateFormat('dd MMM', 'fr').format(anchor)} - ${DateFormat('dd MMM yyyy', 'fr').format(end)}';
      case ReportPeriod.month:
        return DateFormat('MMMM yyyy', 'fr').format(anchor);
      case ReportPeriod.year:
        return DateFormat('yyyy', 'fr').format(anchor);
    }
  }

  void clearCache() {
    _data = null;
    _selectedSeller = null;
    _anchorDate = null;
    notifyListeners();
  }
}

class PeriodReportDetail {
  final ReportPeriod period;
  final double revenue;
  final double profit;
  final int orderCount;
  final double cashReceived;
  final double debtPayments;
  final double debtsCreated;
  final List<Order> orders;
  final List<ChartPoint> revenueChart;
  final List<ChartPoint> profitChart;
  final List<ChartPoint> orderCountChart;
  final List<ChartPoint> margeChart;
  final List<ChartPoint> cashReceivedChart;
  final List<ChartPoint> debtPaymentsChart;
  final List<ChartPoint> debtsCreatedChart;
  final Map<String, double> topProducts;
  final Map<String, double> topProductsProfit;

  PeriodReportDetail({
    required this.period,
    this.revenue = 0,
    this.profit = 0,
    this.orderCount = 0,
    this.cashReceived = 0,
    this.debtPayments = 0,
    this.debtsCreated = 0,
    this.orders = const [],
    this.revenueChart = const [],
    this.profitChart = const [],
    this.orderCountChart = const [],
    this.margeChart = const [],
    this.cashReceivedChart = const [],
    this.debtPaymentsChart = const [],
    this.debtsCreatedChart = const [],
    this.topProducts = const {},
    this.topProductsProfit = const {},
  });
}

class PeriodSummary {
  final DateTime anchor;
  final ReportPeriod period;
  final double revenue;
  final double profit;
  final int orderCount;

  PeriodSummary({
    required this.anchor,
    required this.period,
    this.revenue = 0,
    this.profit = 0,
    this.orderCount = 0,
  });

  String get label => ReportProvider.bucketLabel(anchor, period);
}