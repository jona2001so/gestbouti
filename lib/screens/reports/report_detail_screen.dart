import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import '../../theme/app_colors.dart';
import '../../widgets/glassmorphism.dart';
import '../../providers/report_provider.dart';
import '../../models/order.dart';
import '../../utils/responsive.dart';

class ReportDetailScreen extends StatefulWidget {
  final ReportPeriod period;
  final DateTime? anchor;

  const ReportDetailScreen({super.key, required this.period, this.anchor});

  @override
  State<ReportDetailScreen> createState() => _ReportDetailScreenState();
}

class _ReportDetailScreenState extends State<ReportDetailScreen> {
  late Future<PeriodReportDetail> _detailFuture;

  @override
  void initState() {
    super.initState();
    _detailFuture = context.read<ReportProvider>().computePeriodDetailData(
      widget.period,
      anchor: widget.anchor,
    );
  }

  @override
  Widget build(BuildContext context) {
    final nf = NumberFormat.currency(locale: 'fr', symbol: 'FCFA', decimalDigits: 0);
    final provider = context.read<ReportProvider>();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          '${provider.periodLabel(widget.period)} - ${provider.periodTitle(widget.period, anchor: widget.anchor)}',
          style: TextStyle(fontSize: context.isMobile ? 14 : 16),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, size: context.iconMd),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: FutureBuilder<PeriodReportDetail>(
        future: _detailFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline, size: 48, color: Colors.red),
                  const SizedBox(height: 16),
                  Text('Erreur: ${snapshot.error}'),
                ],
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: Text('Aucune donnée disponible'));
          }
          final detail = snapshot.data!;

          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              context.horizontalPadding.left,
              0,
              context.horizontalPadding.right,
              24,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildSummaryCards(detail, nf),
                const SizedBox(height: 24),
                _buildRevenueChart(detail, nf),
                const SizedBox(height: 24),
                _buildProfitChart(detail, nf),
                const SizedBox(height: 24),
                _buildTopProducts(detail, nf),
                const SizedBox(height: 24),
                _buildOrderList(detail, nf),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildSummaryCards(PeriodReportDetail detail, NumberFormat nf) {
    final margin = detail.revenue > 0 ? (detail.profit / detail.revenue * 100) : 0.0;
    final crossCount = context.isMobile ? 2 : (context.isDesktop ? 3 : 3);
    return GridView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossCount,
        crossAxisSpacing: context.isMobile ? 10 : 12,
        mainAxisSpacing: context.isMobile ? 10 : 12,
        childAspectRatio: context.isMobile ? 2.2 : (context.isDesktop ? 3.5 : 3.0),
      ),
      children: [
        _statTile(Icons.receipt_long_rounded, 'Chiffre d\'affaires', nf.format(detail.revenue), AppColors.primary),
        _statTile(Icons.trending_up_rounded, 'Bénéfice', '${nf.format(detail.profit)} (${margin.toStringAsFixed(1)}%)', AppColors.success),
        _statTile(Icons.shopping_cart_rounded, 'Commandes', '${detail.orderCount}', AppColors.warning),
        _statTile(Icons.payments_rounded, 'Encaissements', nf.format(detail.cashReceived), AppColors.success),
        _statTile(Icons.receipt_rounded, 'Paiements dettes', nf.format(detail.debtPayments), AppColors.primary),
        if (detail.debtsCreated > 0)
          _statTile(Icons.warning_amber_rounded, 'Dettes créées', nf.format(detail.debtsCreated), AppColors.error),
      ],
    );
  }

  Widget _statTile(IconData icon, String label, String value, Color color) {
    final theme = Theme.of(context);
    final onSurfaceDim = theme.colorScheme.onSurface.withValues(alpha: 0.6);
    return GlassCard(
      child: Row(
        children: [
          Container(
            width: context.isMobile ? 34 : 40,
            height: context.isMobile ? 34 : 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(context.isMobile ? 8 : 10),
            ),
            child: Icon(icon, color: color, size: context.isMobile ? 17 : 20),
          ),
          SizedBox(width: context.isMobile ? 8 : 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(label, style: TextStyle(fontSize: context.isMobile ? 10 : 11, color: onSurfaceDim), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(value, style: TextStyle(fontSize: context.isMobile ? 12 : 14, fontWeight: FontWeight.bold, color: color), maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }

  double _barWidth() {
    if (context.isDesktop) return 22;
    if (context.isTablet) return 16;
    return context.isMobileLandscape ? 12 : 14;
  }

  double _chartHeight() {
    if (context.isDesktop) return 220;
    if (context.isTablet) return 200;
    return context.isMobileLandscape ? 160 : 180;
  }

  String _formatChartValue(double value) {
    if (value >= 1000000) return '${(value / 1000000).toStringAsFixed(1)}M';
    if (value >= 1000) return '${(value / 1000).toStringAsFixed(0)}k';
    return value.toInt().toString();
  }

  Widget _buildChartCard(String title, List<ChartPoint> chartData, Color color) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final onSurfaceDim = onSurface.withValues(alpha: 0.6);
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: context.fontSizeLg, fontWeight: FontWeight.w600, color: onSurface)),
          const SizedBox(height: 20),
          SizedBox(
            height: _chartHeight(),
            child: chartData.every((p) => p.value == 0)
                ? Center(child: Text('Aucune donnée', style: TextStyle(color: onSurfaceDim)))
                : BarChart(
                    BarChartData(
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        getDrawingHorizontalLine: (value) => FlLine(
                          color: theme.dividerColor.withValues(alpha: 0.3),
                          strokeWidth: 1,
                        ),
                      ),
                      titlesData: FlTitlesData(
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: context.isMobile ? 40 : 50,
                            getTitlesWidget: (value, meta) => Text(
                              _formatChartValue(value),
                              style: TextStyle(fontSize: 9, color: onSurfaceDim),
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            getTitlesWidget: (value, meta) {
                              final i = value.toInt();
                              if (i < 0 || i >= chartData.length) return const SizedBox();
                              return Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(chartData[i].label, style: TextStyle(fontSize: 9, color: onSurfaceDim)),
                              );
                            },
                            reservedSize: 30,
                          ),
                        ),
                        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      ),
                      borderData: FlBorderData(show: false),
                      barGroups: chartData.asMap().entries.map((e) {
                        return BarChartGroupData(
                          x: e.key,
                          barRods: [
                            BarChartRodData(
                              toY: e.value.value,
                              color: color,
                              width: _barWidth(),
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(4),
                                topRight: Radius.circular(4),
                              ),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                    duration: const Duration(milliseconds: 300),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildRevenueChart(PeriodReportDetail detail, NumberFormat nf) {
    return _buildChartCard('Évolution du chiffre d\'affaires', detail.revenueChart, AppColors.primary);
  }

  Widget _buildProfitChart(PeriodReportDetail detail, NumberFormat nf) {
    return _buildChartCard('Évolution du bénéfice', detail.profitChart, AppColors.success);
  }

  Widget _buildTopProducts(PeriodReportDetail detail, NumberFormat nf) {
    if (detail.topProducts.isEmpty) return const SizedBox();
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final onSurfaceDim = onSurface.withValues(alpha: 0.6);

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.leaderboard_rounded, color: AppColors.primary, size: context.iconMd),
              const SizedBox(width: 8),
              Text('Top produits', style: TextStyle(fontSize: context.fontSizeLg, fontWeight: FontWeight.w600, color: onSurface)),
            ],
          ),
          const SizedBox(height: 16),
          ...detail.topProducts.entries.toList().asMap().entries.map((entry) {
            final index = entry.key;
            final e = entry.value;
            final itemProfit = detail.topProductsProfit[e.key] ?? 0;
            final maxQty = detail.topProducts.values.fold<double>(0, (a, b) => a > b ? a : b);
            final fraction = maxQty > 0 ? e.value / maxQty : 0.0;

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: _rankColor(index).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Center(
                          child: Text(
                            '${index + 1}',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _rankColor(index)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(e.key, style: TextStyle(fontSize: context.fontSizeMd, fontWeight: FontWeight.w500, color: onSurface), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      Text('${e.value.toStringAsFixed(0)} u.', style: TextStyle(fontSize: context.fontSizeCaption, color: onSurfaceDim)),
                      const SizedBox(width: 8),
                      Text(
                        nf.format(itemProfit),
                        style: TextStyle(fontSize: context.fontSizeCaption, fontWeight: FontWeight.w600, color: itemProfit >= 0 ? AppColors.success : AppColors.error),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: fraction,
                      backgroundColor: theme.dividerColor.withValues(alpha: 0.2),
                      color: _rankColor(index),
                      minHeight: context.isMobile ? 3 : 4,
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Color _rankColor(int index) {
    switch (index) {
      case 0:
        return const Color(0xFFFFD700);
      case 1:
        return const Color(0xFFC0C0C0);
      case 2:
        return const Color(0xFFCD7F32);
      default:
        return AppColors.primary;
    }
  }

  Widget _buildOrderList(PeriodReportDetail detail, NumberFormat nf) {
    if (detail.orders.isEmpty) return const SizedBox();
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final onSurfaceDim = onSurface.withValues(alpha: 0.6);

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.list_alt_rounded, color: AppColors.primary, size: context.iconMd),
              const SizedBox(width: 8),
              Text(
                'Détail des ventes (${detail.orderCount})',
                style: TextStyle(fontSize: context.fontSizeLg, fontWeight: FontWeight.w600, color: onSurface),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...detail.orders.map((o) => context.isMobile
              ? _buildMobileOrderTile(o, nf, theme, onSurface, onSurfaceDim)
              : _buildDesktopOrderTile(o, nf, theme, onSurface, onSurfaceDim)),
        ],
      ),
    );
  }

  Widget _buildMobileOrderTile(Order o, NumberFormat nf, ThemeData theme, Color onSurface, Color onSurfaceDim) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(o.orderNumber, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: onSurface)),
              ),
              Text(nf.format(o.total), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: onSurface)),
            ],
          ),
          if (o.customerName != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(o.customerName!, style: TextStyle(fontSize: 11, color: onSurfaceDim), maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          if (o.sellerName != null)
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text('Vendeur: ${o.sellerName}', style: TextStyle(fontSize: 11, color: onSurfaceDim), maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Bénéfice: ${nf.format(o.totalProfit)}',
                style: TextStyle(fontSize: 11, color: o.totalProfit >= 0 ? AppColors.success : AppColors.error),
              ),
              _buildPaymentBadge(o.paymentStatus),
            ],
          ),
          if (o.items.isNotEmpty) ...[
            const SizedBox(height: 6),
            ...o.items.map((item) => Padding(
              padding: const EdgeInsets.only(left: 8, top: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${item.quantity.toStringAsFixed(item.quantity == item.quantity.roundToDouble() ? 0 : 2)} x ${item.productName}',
                      style: TextStyle(fontSize: 11, color: onSurfaceDim),
                    ),
                  ),
                  Text(nf.format(item.totalPrice), style: TextStyle(fontSize: 11, color: onSurfaceDim)),
                ],
              ),
            )),
          ],
        ],
      ),
    );
  }

  Widget _buildDesktopOrderTile(Order o, NumberFormat nf, ThemeData theme, Color onSurface, Color onSurfaceDim) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(o.orderNumber, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: onSurface)),
                    const SizedBox(height: 2),
                    if (o.customerName != null)
                      Text(o.customerName!, style: TextStyle(fontSize: 11, color: onSurfaceDim), maxLines: 1, overflow: TextOverflow.ellipsis),
                    if (o.sellerName != null)
                      Text('Vendeur: ${o.sellerName}', style: TextStyle(fontSize: 11, color: onSurfaceDim), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(nf.format(o.total), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: onSurface)),
                    Text(
                      'Bénéfice: ${nf.format(o.totalProfit)}',
                      style: TextStyle(fontSize: 10, color: o.totalProfit >= 0 ? AppColors.success : AppColors.error),
                    ),
                    _buildPaymentBadge(o.paymentStatus),
                  ],
                ),
              ),
            ],
          ),
          if (o.items.isNotEmpty) ...[
            const SizedBox(height: 6),
            ...o.items.map((item) => Padding(
              padding: const EdgeInsets.only(left: 16, top: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${item.quantity.toStringAsFixed(item.quantity == item.quantity.roundToDouble() ? 0 : 2)} x ${item.productName}',
                      style: TextStyle(fontSize: 11, color: onSurfaceDim),
                    ),
                  ),
                  Text(nf.format(item.totalPrice), style: TextStyle(fontSize: 11, color: onSurfaceDim)),
                ],
              ),
            )),
          ],
        ],
      ),
    );
  }

  Widget _buildPaymentBadge(PaymentStatus status) {
    final label = _paymentLabel(status);
    final color = status == PaymentStatus.paid
        ? AppColors.success
        : status == PaymentStatus.unpaid
            ? AppColors.error
            : AppColors.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: color),
      ),
    );
  }

  String _paymentLabel(PaymentStatus status) {
    switch (status) {
      case PaymentStatus.paid:
        return 'Payé';
      case PaymentStatus.partial:
        return 'Partiel';
      case PaymentStatus.unpaid:
        return 'Impayé';
      case PaymentStatus.deposit:
        return 'Avance';
    }
  }
}
