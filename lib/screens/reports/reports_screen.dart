import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import '../../theme/app_colors.dart';
import '../../widgets/glassmorphism.dart';
import '../../providers/report_provider.dart';
import '../../providers/order_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';
import '../../models/order.dart';
import '../../models/stock_movement.dart';
import '../../utils/report_pdf.dart';
import '../../utils/responsive.dart';
import 'report_detail_screen.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  Future<DailyReportDetail>? _detailFuture;
  Future<PeriodReportDetail>? _periodDetailFuture;
  OrderProvider? _orderProv;
  String _lastDetailBuildKey = '';
  bool _listening = false;
  int _detailRevision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = context.read<AuthProvider>();
      final reportProvider = context.read<ReportProvider>();
      if (auth.currentUserRole == 'secretaire') {
        reportProvider.setSeller(auth.currentLogin);
      }
      reportProvider.refresh();
    });
  }

  void _onOrdersChanged() {
    if (mounted) {
      _detailRevision++;
      context.read<ReportProvider>().recompute();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _orderProv ??= context.read<OrderProvider>();
    if (!_listening) {
      _orderProv!.addListener(_onOrdersChanged);
      _listening = true;
    }
  }

  @override
  void dispose() {
    _orderProv?.removeListener(_onOrdersChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reportProvider = context.watch<ReportProvider>();
    final auth = context.watch<AuthProvider>();
    final data = reportProvider.data;
    final nf = NumberFormat.currency(
      locale: 'fr',
      symbol: 'FCFA',
      decimalDigits: 0,
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              context.horizontalPadding.left,
              context.isMobile ? 16 : 24,
              context.horizontalPadding.right,
              0,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Rapports',
                        style: Theme.of(context).textTheme.displaySmall?.copyWith(
                          fontSize: context.fontSizeXl,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Analyse des ventes et bénéfices',
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          fontSize: context.fontSizeMd,
                        ),
                      ),
                    ],
                  ),
                ),
                if (data != null) ...[
                  IconButton(
                    icon: Icon(Icons.share_rounded, size: context.iconMd),
                    tooltip: 'Partager',
                    color: AppColors.primary,
                    onPressed: () => _shareReport(context, reportProvider),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: Icon(Icons.download_rounded, size: context.iconMd),
                    tooltip: 'Télécharger',
                    color: AppColors.primary,
                    onPressed: () => _downloadReport(context, reportProvider),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: context.horizontalPadding.left,
              vertical: context.isMobile ? 12 : 16,
            ),
            child: Row(
              children: [
                Expanded(child: _buildPeriodSelector(reportProvider)),
                const SizedBox(width: 8),
                _buildDateSelector(reportProvider),
                if (context.isDesktop && auth.currentUserRole == 'admin') ...[
                  const SizedBox(width: 12),
                  _buildSellerSelector(reportProvider, auth),
                ],
                const SizedBox(width: 12),
                _buildDetailButton(reportProvider),
              ],
            ),
          ),
          if (!context.isDesktop && auth.currentUserRole == 'admin')
            Padding(
              padding: EdgeInsets.fromLTRB(
                context.horizontalPadding.left,
                0,
                context.horizontalPadding.right,
                context.isMobile ? 8 : 12,
              ),
              child: _buildSellerSelector(reportProvider, auth),
            ),
          if (data != null)
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  context.horizontalPadding.left,
                  0,
                  context.horizontalPadding.right,
                  24,
                ),
                child: Column(
                  children: [
                    _buildStatsRow(data, nf),
                    const SizedBox(height: 24),
                    if (context.isDesktop)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _buildRevenueChart(data, nf)),
                          const SizedBox(width: 24),
                          Expanded(child: _buildProfitChart(data, nf)),
                        ],
                      )
                    else ...[
                      _buildRevenueChart(data, nf),
                      const SizedBox(height: 24),
                      _buildProfitChart(data, nf),
                    ],
                    const SizedBox(height: 24),
                    if (reportProvider.selectedPeriod == ReportPeriod.day)
                      _buildDetailedDailySection(nf)
                    else
                      _buildPeriodDetailTable(reportProvider.selectedPeriod, nf),
                  ],
                ),
              ),
            )
          else
            const Expanded(child: Center(child: CircularProgressIndicator())),
        ],
      ),
    );
  }

  Widget _buildPeriodSelector(ReportProvider provider) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final onSurfaceDim = onSurface.withValues(alpha: 0.6);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF1E1E36).withValues(alpha: 0.85)
            : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? const Color(0xFF2A2A45) : AppColors.border,
        ),
      ),
      child: Row(
        children: ReportPeriod.values.map((period) {
          final isSelected = provider.selectedPeriod == period;
          final labels = {
            ReportPeriod.day: 'Jour',
            ReportPeriod.week: 'Sem.',
            ReportPeriod.month: 'Mois',
            ReportPeriod.year: 'Année',
          };
          return Expanded(
            child: GestureDetector(
              onTap: () async => await provider.setPeriod(period),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: EdgeInsets.symmetric(
                  vertical: context.isMobile ? 8 : 10,
                ),
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  labels[period]!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: context.isMobile ? 12 : 13,
                    fontWeight: FontWeight.w600,
                    color: isSelected ? Colors.white : onSurfaceDim,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildDateSelector(ReportProvider provider) {
    final theme = Theme.of(context);
    final onSurfaceDim = theme.colorScheme.onSurface.withValues(alpha: 0.6);
    final isDark = theme.brightness == Brightness.dark;
    final anchor = provider.anchorDate;
    final now = DateTime.now();
    final isToday = anchor == null ||
        (anchor.year == now.year &&
            anchor.month == now.month &&
            anchor.day == now.day);

    return Container(
      constraints: const BoxConstraints(maxWidth: 180),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E36).withValues(alpha: 0.85) : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? const Color(0xFF2A2A45) : AppColors.border,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.calendar_today_rounded, size: context.isMobile ? 16 : 18, color: AppColors.primary),
          const SizedBox(width: 6),
          Flexible(
            child: InkWell(
              onTap: () async {
                final firstDate = now.subtract(const Duration(days: 730));
                final lastDate = DateTime(now.year, now.month, now.day);
                final picked = await showDatePicker(
                  context: context,
                  initialDate: anchor ?? now,
                  firstDate: firstDate,
                  lastDate: lastDate,
                  helpText: 'Sélectionner une date',
                  locale: const Locale('fr'),
                );
                if (picked != null) {
                  await provider.setAnchorDate(picked);
                }
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    isToday
                        ? 'Aujourd\'hui'
                        : DateFormat('EEE d MMM yy', 'fr').format(anchor!),
                    style: TextStyle(
                      fontSize: context.isMobile ? 12 : 13,
                      fontWeight: FontWeight.w600,
                      color: onSurfaceDim,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (!isToday) ...[
                    const SizedBox(width: 4),
                    InkWell(
                      onTap: () => provider.setAnchorDate(null),
                      child: Icon(Icons.close_rounded, size: 16, color: theme.colorScheme.error),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSellerSelector(ReportProvider provider, AuthProvider auth) {
    final theme = Theme.of(context);
    final onSurfaceDim = theme.colorScheme.onSurface.withValues(alpha: 0.6);
    final isDark = theme.brightness == Brightness.dark;

    final sellers = <String?, String?>{null: 'Tous les vendeurs'};
    sellers[auth.config.adminLogin] = 'Admin (${auth.config.adminLogin})';
    for (final sec in auth.secretaries) {
      sellers[sec.login] = '${sec.name} (${sec.login})';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E36).withValues(alpha: 0.85) : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? const Color(0xFF2A2A45) : AppColors.border,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.person_outline_rounded, size: 18, color: AppColors.primary),
          const SizedBox(width: 8),
          DropdownButtonHideUnderline(
            child: DropdownButton<String?>(
              value: provider.selectedSeller,
              isDense: true,
              style: TextStyle(
                fontSize: context.isMobile ? 12 : 13,
                fontWeight: FontWeight.w500,
                color: onSurfaceDim,
              ),
              items: sellers.entries.map((e) {
                return DropdownMenuItem<String?>(
                  value: e.key,
                  child: Text(e.value!, style: TextStyle(
                    fontSize: context.isMobile ? 12 : 13,
                    color: theme.colorScheme.onSurface,
                  )),
                );
              }).toList(),
              onChanged: (value) => provider.setSeller(value),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailButton(ReportProvider provider) {
    return Material(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ReportDetailScreen(
                period: provider.selectedPeriod,
                anchor: provider.anchorDate,
              ),
            ),
          );
        },
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: context.isMobile ? 10 : 16,
            vertical: 10,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.analytics_rounded, color: Colors.white, size: context.isMobile ? 18 : 20),
              if (!context.isMobile) ...[
                const SizedBox(width: 6),
                const Text(
                  'Voir le détail',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatsRow(ReportData data, NumberFormat nf) {
    final margin = data.revenue > 0 ? (data.profit / data.revenue * 100) : 0.0;

    final tiles = <Widget>[
      _statTile(
        Icons.receipt_long_rounded,
        'Chiffre d\'affaires',
        nf.format(data.revenue),
        AppColors.primary,
      ),
      _statTile(
        Icons.trending_up_rounded,
        'Bénéfice',
        '${nf.format(data.profit)} (${margin.toStringAsFixed(1)}%)',
        AppColors.success,
      ),
      _statTile(
        Icons.shopping_cart_rounded,
        'Commandes',
        '${data.orderCount}',
        AppColors.warning,
      ),
      _statTile(
        Icons.payments_rounded,
        'Encaissements',
        nf.format(data.cashReceived),
        AppColors.success,
      ),
    ];

    if (context.isDesktop) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
            if (i > 0) const SizedBox(width: 16),
            Expanded(child: tiles[i]),
          ],
        ],
      );
    }

    return GridView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: context.isMobile ? 2 : 3,
        crossAxisSpacing: context.isMobile ? 10 : 16,
        mainAxisSpacing: context.isMobile ? 10 : 16,
        childAspectRatio: context.isMobile ? 2.3 : 3.0,
      ),
      children: tiles,
    );
  }

  Widget _statTile(IconData icon, String label, String value, Color color) {
    final theme = Theme.of(context);
    final onSurfaceDim = theme.colorScheme.onSurface.withValues(alpha: 0.6);
    return GlassCard(
      child: SizedBox(
        height: context.isMobile ? 64 : 72,
        child: Row(
          children: [
            Container(
              width: context.isMobile ? 36 : 44,
              height: context.isMobile ? 36 : 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(context.isMobile ? 8 : 10),
              ),
              child: Icon(icon, color: color, size: context.isMobile ? 18 : 22),
            ),
            SizedBox(width: context.isMobile ? 8 : 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: context.isMobile ? 11 : 12,
                      color: onSurfaceDim,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      style: TextStyle(
                        fontSize: context.isMobile ? 13 : 16,
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                      maxLines: 1,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  double _barWidth() {
    if (context.isDesktop) return 24;
    if (context.isTablet) return 18;
    return context.isMobileLandscape ? 14 : 12;
  }

  double _chartHeight() {
    if (context.isDesktop) return 280;
    if (context.isTablet) return 240;
    return context.isMobileLandscape ? 180 : 200;
  }

  Widget _buildRevenueChart(ReportData data, NumberFormat nf) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final onSurfaceDim = onSurface.withValues(alpha: 0.6);
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Chiffre d\'affaires',
            style: TextStyle(
              fontSize: context.fontSizeLg,
              fontWeight: FontWeight.w600,
              color: onSurface,
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: _chartHeight(),
            child: data.revenueChart.every((p) => p.value == 0)
                ? Center(
                    child: Text(
                      'Aucune donnée',
                      style: TextStyle(color: onSurfaceDim),
                    ),
                  )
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
                              _formatChartLabel(value),
                              style: TextStyle(
                                fontSize: 9,
                                color: onSurfaceDim,
                              ),
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            getTitlesWidget: (value, meta) {
                              final i = value.toInt();
                              if (i < 0 || i >= data.revenueChart.length) {
                                return const SizedBox();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  data.revenueChart[i].label,
                                  style: TextStyle(
                                    fontSize: 9,
                                    color: onSurfaceDim,
                                  ),
                                ),
                              );
                            },
                            reservedSize: 30,
                          ),
                        ),
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      barGroups: data.revenueChart.asMap().entries.map((e) {
                        return BarChartGroupData(
                          x: e.key,
                          barRods: [
                            BarChartRodData(
                              toY: e.value.value,
                              color: AppColors.primary,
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

  Widget _buildProfitChart(ReportData data, NumberFormat nf) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final onSurfaceDim = onSurface.withValues(alpha: 0.6);
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Bénéfice',
            style: TextStyle(
              fontSize: context.fontSizeLg,
              fontWeight: FontWeight.w600,
              color: onSurface,
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: _chartHeight(),
            child: data.profitChart.every((p) => p.value == 0)
                ? Center(
                    child: Text(
                      'Aucune donnée',
                      style: TextStyle(color: onSurfaceDim),
                    ),
                  )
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
                              _formatChartLabel(value),
                              style: TextStyle(
                                fontSize: 9,
                                color: onSurfaceDim,
                              ),
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            getTitlesWidget: (value, meta) {
                              final i = value.toInt();
                              if (i < 0 || i >= data.profitChart.length) {
                                return const SizedBox();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  data.profitChart[i].label,
                                  style: TextStyle(
                                    fontSize: 9,
                                    color: onSurfaceDim,
                                  ),
                                ),
                              );
                            },
                            reservedSize: 30,
                          ),
                        ),
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      barGroups: data.profitChart.asMap().entries.map((e) {
                        return BarChartGroupData(
                          x: e.key,
                          barRods: [
                            BarChartRodData(
                              toY: e.value.value,
                              color: AppColors.success,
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

  String _formatChartLabel(double value) {
    if (value >= 1000000) return '${(value / 1000000).toStringAsFixed(1)}M';
    if (value >= 1000) return '${(value / 1000).toStringAsFixed(0)}k';
    return value.toInt().toString();
  }

  Widget _buildDetailedDailySection(NumberFormat nf) {
    final reportProvider = context.read<ReportProvider>();
    final buildKey = '${reportProvider.selectedPeriod.index}_${reportProvider.selectedSeller ?? ''}_${reportProvider.anchorDate?.toIso8601String() ?? 'now'}_$_detailRevision';
    if (_detailFuture == null || _lastDetailBuildKey != buildKey) {
      _lastDetailBuildKey = buildKey;
      _detailFuture = reportProvider.computeDetailedDailyData(
        anchor: reportProvider.anchorDate,
      );
    }
    return FutureBuilder<DailyReportDetail>(
      key: ValueKey('detail_$buildKey'),
      future: _detailFuture,
      builder: (context, snapshot) {
        final theme = Theme.of(context);
        if (!snapshot.hasData) {
          if (snapshot.hasError) {
            return GlassCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(Icons.error_outline_rounded, color: theme.colorScheme.error),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Impossible de charger le rapport détaillé du jour.',
                        style: TextStyle(color: theme.colorScheme.onSurface),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }
          return const GlassCard(child: Center(child: CircularProgressIndicator()));
        }
        final detail = snapshot.data!;
        final onSurface = theme.colorScheme.onSurface;
        final onSurfaceDim = onSurface.withValues(alpha: 0.6);

        return GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.description_rounded, color: AppColors.primary, size: context.iconMd),
                  const SizedBox(width: 8),
                  Text(
                    'Rapport détaillé du jour',
                    style: TextStyle(fontSize: context.fontSizeLg, fontWeight: FontWeight.w600, color: onSurface),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _detailRow('Ventes totales', '${detail.orderCount} facture(s)', AppColors.primary),
              _detailRow('Chiffre d\'affaires', nf.format(detail.revenue), AppColors.primary),
              _detailRow('Bénéfice', nf.format(detail.profit), AppColors.success),
              if (detail.revenue > 0)
                _detailRow('Marge', '${(detail.profit / detail.revenue * 100).toStringAsFixed(1)}%', AppColors.success),
              const Divider(height: 20),
              _detailRow('Encaissements (ventes)', nf.format(detail.cashReceived), AppColors.success),
              _detailRow('Paiements dettes reçus', nf.format(detail.debtPayments), AppColors.warning),
              if (detail.debtsCreated > 0)
                _detailRow('Dettes créées', nf.format(detail.debtsCreated), AppColors.error),
              if (detail.topProducts.isNotEmpty ||
                  detail.stockMovements.isNotEmpty) ...[
                const Divider(height: 20),
                if (context.isDesktop &&
                    detail.topProducts.isNotEmpty &&
                    detail.stockMovements.isNotEmpty)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _buildTopProductsList(
                            detail, nf, onSurface, onSurfaceDim),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        child: _buildStockMovementsList(
                            detail, onSurface, onSurfaceDim),
                      ),
                    ],
                  )
                else ...[
                  if (detail.topProducts.isNotEmpty)
                    _buildTopProductsList(detail, nf, onSurface, onSurfaceDim),
                  if (detail.stockMovements.isNotEmpty) ...[
                    const Divider(height: 20),
                    _buildStockMovementsList(detail, onSurface, onSurfaceDim),
                  ],
                ],
              ],
              if (detail.orders.isNotEmpty) ...[
                const Divider(height: 20),
                Text('Détail des ventes', style: TextStyle(fontSize: context.fontSizeMd, fontWeight: FontWeight.w600, color: onSurface)),
                const SizedBox(height: 8),
                if (context.isMobile)
                  ...detail.orders.map((o) => _buildMobileOrderTile(o, nf, theme, onSurface, onSurfaceDim))
                else
                  ...detail.orders.map((o) => _buildDesktopOrderTile(o, nf, theme, onSurface, onSurfaceDim)),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildMobileOrderTile(Order o, NumberFormat nf, ThemeData theme, Color onSurface, Color onSurfaceDim) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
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
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Bénéfice: ${nf.format(o.totalProfit)}',
                  style: TextStyle(
                    fontSize: 11,
                    color: o.totalProfit >= 0 ? AppColors.success : AppColors.error,
                  ),
                ),
                _buildPaymentBadge(o.paymentStatus),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopOrderTile(Order o, NumberFormat nf, ThemeData theme, Color onSurface, Color onSurfaceDim) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(o.orderNumber, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: onSurface)),
                  if (o.customerName != null)
                    Text(o.customerName!, style: TextStyle(fontSize: 11, color: onSurfaceDim)),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(nf.format(o.total), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: onSurface)),
                Text(
                  'Bénéfice: ${nf.format(o.totalProfit)}',
                  style: TextStyle(
                    fontSize: 10,
                    color: o.totalProfit >= 0 ? AppColors.success : AppColors.error,
                  ),
                ),
                _buildPaymentBadge(o.paymentStatus),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopProductsList(
    DailyReportDetail detail,
    NumberFormat nf,
    Color onSurface,
    Color onSurfaceDim,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Top produits',
          style: TextStyle(
            fontSize: context.fontSizeMd,
            fontWeight: FontWeight.w600,
            color: onSurface,
          ),
        ),
        const SizedBox(height: 8),
        ...detail.topProducts.entries.map((e) {
          final itemProfit = detail.topProductsProfit[e.key] ?? 0;
          return Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                Icon(Icons.inventory_2_rounded, size: 14, color: onSurfaceDim),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    e.key,
                    style: TextStyle(
                      fontSize: context.fontSizeCaption,
                      color: onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '${e.value.toStringAsFixed(0)} u',
                  style: TextStyle(
                    fontSize: context.fontSizeCaption,
                    fontWeight: FontWeight.w500,
                    color: onSurface,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  nf.format(itemProfit),
                  style: TextStyle(
                    fontSize: context.fontSizeCaption,
                    fontWeight: FontWeight.w600,
                    color: itemProfit >= 0 ? AppColors.success : AppColors.error,
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildStockMovementsList(
    DailyReportDetail detail,
    Color onSurface,
    Color onSurfaceDim,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Mouvements de stock',
          style: TextStyle(
            fontSize: context.fontSizeMd,
            fontWeight: FontWeight.w600,
            color: onSurface,
          ),
        ),
        const SizedBox(height: 8),
        ...detail.stockMovements.take(10).map((m) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Icon(
                    m.type == StockMoveType.exit
                        ? Icons.arrow_downward_rounded
                        : Icons.arrow_upward_rounded,
                    size: 14,
                    color: m.type == StockMoveType.exit
                        ? AppColors.error
                        : AppColors.success,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      m.reason ?? 'Mouvement',
                      style: TextStyle(
                        fontSize: context.fontSizeCaption,
                        color: onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    '${m.type == StockMoveType.exit ? '-' : '+'}${m.quantity.toStringAsFixed(0)}',
                    style: TextStyle(
                      fontSize: context.fontSizeCaption,
                      fontWeight: FontWeight.w600,
                      color: m.type == StockMoveType.exit
                          ? AppColors.error
                          : AppColors.success,
                    ),
                  ),
                ],
              ),
            )),
      ],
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

  Widget _detailRow(String label, String value, Color color) {
    final theme = Theme.of(context);
    final onSurfaceDim = theme.colorScheme.onSurface.withValues(alpha: 0.6);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: TextStyle(fontSize: context.fontSizeMd, color: onSurfaceDim))),
          Text(value, style: TextStyle(fontSize: context.fontSizeMd, fontWeight: FontWeight.w600, color: color)),
        ],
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

  Widget _buildPeriodDetailTable(ReportPeriod period, NumberFormat nf) {
    final reportProvider = context.read<ReportProvider>();
    final buildKey = '${period.index}_${reportProvider.selectedSeller ?? ''}_${reportProvider.anchorDate?.toIso8601String() ?? 'now'}_$_detailRevision';
    if (_periodDetailFuture == null || _lastDetailBuildKey != buildKey) {
      _lastDetailBuildKey = buildKey;
      _periodDetailFuture = reportProvider.computePeriodDetailData(
        period,
        anchor: reportProvider.anchorDate,
      );
    }
    return FutureBuilder<PeriodReportDetail>(
      key: ValueKey('period_detail_$buildKey'),
      future: _periodDetailFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return GlassCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.error_outline_rounded, color: Theme.of(context).colorScheme.error),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Impossible de charger le récapitulatif de la période.',
                      style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const GlassCard(child: Center(child: CircularProgressIndicator()));
        }
        final detail = snapshot.data!;
        final theme = Theme.of(context);
        final onSurface = theme.colorScheme.onSurface;
        final onSurfaceDim = onSurface.withValues(alpha: 0.6);
        final margin = detail.revenue > 0 ? (detail.profit / detail.revenue * 100) : 0.0;

        final periodLabel = {
          ReportPeriod.week: 'Hebdomadaire',
          ReportPeriod.month: 'Mensuel',
          ReportPeriod.year: 'Annuel',
        }[period] ?? '';

        return Column(
          children: [
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.table_chart_rounded, color: AppColors.primary, size: context.iconMd),
                      const SizedBox(width: 8),
                      Text(
                        'Tableau récapitulatif — $periodLabel',
                        style: TextStyle(fontSize: context.fontSizeLg, fontWeight: FontWeight.w600, color: onSurface),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _detailRow('Période', reportProvider.periodTitle(period, anchor: reportProvider.anchorDate), AppColors.primary),
                  _detailRow('Chiffre d\'affaires', nf.format(detail.revenue), AppColors.primary),
                  _detailRow('Bénéfice', nf.format(detail.profit), AppColors.success),
                  _detailRow('Marge', '${margin.toStringAsFixed(1)}%', AppColors.success),
                  _detailRow('Commandes', '${detail.orderCount}', AppColors.warning),
                  _detailRow('Encaissements', nf.format(detail.cashReceived), AppColors.success),
                  _detailRow('Paiements dettes', nf.format(detail.debtPayments), AppColors.warning),
                  if (detail.debtsCreated > 0)
                    _detailRow('Dettes créées', nf.format(detail.debtsCreated), AppColors.error),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _buildEvolutionTable(detail, nf, theme, onSurface, onSurfaceDim),
            if (detail.topProducts.isNotEmpty) ...[
              const SizedBox(height: 16),
              _buildTopProductsTable(detail, nf, theme, onSurface, onSurfaceDim),
            ],
            if (detail.orders.isNotEmpty) ...[
              const SizedBox(height: 16),
              _buildOrdersTable(detail, nf, theme, onSurface, onSurfaceDim),
            ],
          ],
        );
      },
    );
  }

  Widget _buildEvolutionTable(PeriodReportDetail detail, NumberFormat nf, ThemeData theme, Color onSurface, Color onSurfaceDim) {
    final totalRev = detail.revenueChart.fold(0.0, (s, p) => s + p.value);
    final totalProf = detail.profitChart.fold(0.0, (s, p) => s + p.value);
    final totalOrd = detail.orderCountChart.fold(0.0, (s, p) => s + p.value);
    final totalMarg = totalRev > 0 ? (totalProf / totalRev * 100) : 0.0;
    final totalCash = detail.cashReceivedChart.fold(0.0, (s, p) => s + p.value);
    final totalDettesRecues = detail.debtPaymentsChart.fold(0.0, (s, p) => s + p.value);
    final totalDettesCrees = detail.debtsCreatedChart.fold(0.0, (s, p) => s + p.value);

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.table_chart_rounded, color: AppColors.primary, size: context.iconMd),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Tableau récapitulatif détaillé',
                  style: TextStyle(fontSize: context.fontSizeLg, fontWeight: FontWeight.w600, color: onSurface),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: MediaQuery.of(context).size.width - 80),
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(
                  AppColors.primary.withValues(alpha: 0.08),
                ),
                headingTextStyle: TextStyle(
                  fontSize: context.isMobile ? 10 : 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
                dataTextStyle: TextStyle(
                  fontSize: context.isMobile ? 10 : 12,
                  color: onSurface,
                ),
                columnSpacing: context.isMobile ? 10 : 20,
                columns: const [
                  DataColumn(label: Text('Période')),
                  DataColumn(label: Text('CA'), numeric: true),
                  DataColumn(label: Text('Bénéfice'), numeric: true),
                  DataColumn(label: Text('Marge'), numeric: true),
                  DataColumn(label: Text('Cmd'), numeric: true),
                  DataColumn(label: Text('Encaissé'), numeric: true),
                  DataColumn(label: Text('Dettes reç.'), numeric: true),
                  DataColumn(label: Text('Dettes créées'), numeric: true),
                ],
                rows: [
                  ...List.generate(detail.revenueChart.length, (i) {
                    final rev = detail.revenueChart[i];
                    final prof = i < detail.profitChart.length ? detail.profitChart[i].value : 0.0;
                    final ord = i < detail.orderCountChart.length ? detail.orderCountChart[i].value.toInt() : 0;
                    final marg = i < detail.margeChart.length ? detail.margeChart[i].value : 0.0;
                    final cash = i < detail.cashReceivedChart.length ? detail.cashReceivedChart[i].value : 0.0;
                    final detRec = i < detail.debtPaymentsChart.length ? detail.debtPaymentsChart[i].value : 0.0;
                    final detCre = i < detail.debtsCreatedChart.length ? detail.debtsCreatedChart[i].value : 0.0;
                    return DataRow(cells: [
                      DataCell(Text(rev.label, style: const TextStyle(fontWeight: FontWeight.w500))),
                      DataCell(Text(nf.format(rev.value))),
                      DataCell(Text(
                        nf.format(prof),
                        style: TextStyle(
                          color: prof >= 0 ? AppColors.success : AppColors.error,
                          fontWeight: FontWeight.w500,
                        ),
                      )),
                      DataCell(Text(
                        '${marg.toStringAsFixed(1)}%',
                        style: TextStyle(
                          color: marg >= 0 ? AppColors.success : AppColors.error,
                          fontWeight: FontWeight.w500,
                        ),
                      )),
                      DataCell(Text('$ord')),
                      DataCell(Text(nf.format(cash))),
                      DataCell(Text(
                        nf.format(detRec),
                        style: TextStyle(color: detRec > 0 ? AppColors.warning : onSurfaceDim),
                      )),
                      DataCell(Text(
                        nf.format(detCre),
                        style: TextStyle(color: detCre > 0 ? AppColors.error : onSurfaceDim),
                      )),
                    ]);
                  }),
                  DataRow(
                    color: WidgetStateProperty.all(AppColors.primary.withValues(alpha: 0.12)),
                    cells: [
                      const DataCell(Text('TOTAL', style: TextStyle(fontWeight: FontWeight.w800))),
                      DataCell(Text(nf.format(totalRev), style: const TextStyle(fontWeight: FontWeight.w800))),
                      DataCell(Text(
                        nf.format(totalProf),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: totalProf >= 0 ? AppColors.success : AppColors.error,
                        ),
                      )),
                      DataCell(Text(
                        '${totalMarg.toStringAsFixed(1)}%',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: totalMarg >= 0 ? AppColors.success : AppColors.error,
                        ),
                      )),
                      DataCell(Text('${totalOrd.toInt()}', style: const TextStyle(fontWeight: FontWeight.w800))),
                      DataCell(Text(nf.format(totalCash), style: const TextStyle(fontWeight: FontWeight.w800))),
                      DataCell(Text(
                        nf.format(totalDettesRecues),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: totalDettesRecues > 0 ? AppColors.warning : onSurfaceDim,
                        ),
                      )),
                      DataCell(Text(
                        nf.format(totalDettesCrees),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: totalDettesCrees > 0 ? AppColors.error : onSurfaceDim,
                        ),
                      )),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopProductsTable(PeriodReportDetail detail, NumberFormat nf, ThemeData theme, Color onSurface, Color onSurfaceDim) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.leaderboard_rounded, color: AppColors.primary, size: context.iconMd),
              const SizedBox(width: 8),
              Text(
                'Top produits',
                style: TextStyle(fontSize: context.fontSizeLg, fontWeight: FontWeight.w600, color: onSurface),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: MediaQuery.of(context).size.width - 80),
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(
                  AppColors.primary.withValues(alpha: 0.08),
                ),
                headingTextStyle: TextStyle(
                  fontSize: context.isMobile ? 11 : 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
                dataTextStyle: TextStyle(
                  fontSize: context.isMobile ? 11 : 13,
                  color: onSurface,
                ),
                columnSpacing: context.isMobile ? 12 : 24,
                columns: const [
                  DataColumn(label: Text('#')),
                  DataColumn(label: Text('Produit')),
                  DataColumn(label: Text('Quantité'), numeric: true),
                  DataColumn(label: Text('Bénéfice'), numeric: true),
                ],
                rows: detail.topProducts.entries.toList().asMap().entries.map((entry) {
                  final idx = entry.key;
                  final e = entry.value;
                  final profit = detail.topProductsProfit[e.key] ?? 0;
                  final colors = [AppColors.primary, AppColors.warning, AppColors.success];
                  final color = idx < colors.length ? colors[idx] : onSurfaceDim;
                  return DataRow(cells: [
                    DataCell(Container(
                      width: 24, height: 24,
                      decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(6)),
                      child: Center(child: Text('${idx + 1}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color))),
                    )),
                    DataCell(SizedBox(
                      width: context.isMobile ? 120 : 200,
                      child: Text(e.key, maxLines: 1, overflow: TextOverflow.ellipsis),
                    )),
                    DataCell(Text('${e.value.toStringAsFixed(0)} u')),
                    DataCell(Text(
                      nf.format(profit),
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: profit >= 0 ? AppColors.success : AppColors.error,
                      ),
                    )),
                  ]);
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrdersTable(PeriodReportDetail detail, NumberFormat nf, ThemeData theme, Color onSurface, Color onSurfaceDim) {
    final displayOrders = detail.orders.length > 20 ? detail.orders.sublist(0, 20) : detail.orders;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.receipt_long_rounded, color: AppColors.primary, size: context.iconMd),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Détail des ventes (${detail.orderCount} facture${detail.orderCount > 1 ? 's' : ''})',
                  style: TextStyle(fontSize: context.fontSizeLg, fontWeight: FontWeight.w600, color: onSurface),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: MediaQuery.of(context).size.width - 80),
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(
                  AppColors.primary.withValues(alpha: 0.08),
                ),
                headingTextStyle: TextStyle(
                  fontSize: context.isMobile ? 11 : 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
                dataTextStyle: TextStyle(
                  fontSize: context.isMobile ? 11 : 13,
                  color: onSurface,
                ),
                columnSpacing: context.isMobile ? 12 : 24,
                columns: const [
                  DataColumn(label: Text('N° facture')),
                  DataColumn(label: Text('Client')),
                  DataColumn(label: Text('Total'), numeric: true),
                  DataColumn(label: Text('Bénéfice'), numeric: true),
                  DataColumn(label: Text('Statut')),
                ],
                rows: displayOrders.map((o) {
                  final statusColor = o.paymentStatus == PaymentStatus.paid
                      ? AppColors.success
                      : o.paymentStatus == PaymentStatus.unpaid
                          ? AppColors.error
                          : AppColors.warning;
                  final statusLabel = _paymentLabel(o.paymentStatus);
                  return DataRow(cells: [
                    DataCell(Text(o.orderNumber, style: const TextStyle(fontWeight: FontWeight.w500))),
                    DataCell(SizedBox(
                      width: context.isMobile ? 80 : 120,
                      child: Text(o.customerName ?? '—', maxLines: 1, overflow: TextOverflow.ellipsis),
                    )),
                    DataCell(Text(nf.format(o.total), style: const TextStyle(fontWeight: FontWeight.w600))),
                    DataCell(Text(
                      nf.format(o.totalProfit),
                      style: TextStyle(
                        fontWeight: FontWeight.w500,
                        color: o.totalProfit >= 0 ? AppColors.success : AppColors.error,
                      ),
                    )),
                    DataCell(Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(statusLabel, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: statusColor)),
                    )),
                  ]);
                }).toList(),
              ),
            ),
          ),
          if (detail.orders.length > 20)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '... et ${detail.orders.length - 20} autres factures',
                style: TextStyle(fontSize: 12, color: onSurfaceDim),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _shareReport(
    BuildContext context,
    ReportProvider provider,
  ) async {
    final data = provider.data;
    if (data == null) return;
    final companyName = context.read<SettingsProvider>().companyName;
    final logo = context.read<SettingsProvider>().logoBase64;
    try {
      final detail = await provider.computePeriodDetailData(
        provider.selectedPeriod,
        anchor: provider.anchorDate,
      );

      final bytes = await generateReportPdfBytes(
        data: data,
        period: provider.selectedPeriod,
        companyName: companyName,
        logoBase64: logo,
        orders: detail.orders,
        topProducts: detail.topProducts,
        topProductsProfit: detail.topProductsProfit,
        anchorDate: provider.anchorDate,
      );

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: 'application/pdf', name: 'rapport_ventes.pdf')],
          subject: 'Rapport de ventes $companyName',
        ),
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Impossible de partager le rapport.')),
        );
      }
    }
  }

  Future<void> _downloadReport(
    BuildContext context,
    ReportProvider provider,
  ) async {
    final data = provider.data;
    if (data == null) return;
    final companyName = context.read<SettingsProvider>().companyName;
    final logo = context.read<SettingsProvider>().logoBase64;
    try {
      final detail = await provider.computePeriodDetailData(
        provider.selectedPeriod,
        anchor: provider.anchorDate,
      );

      await generateReportPdf(
        data: data,
        period: provider.selectedPeriod,
        companyName: companyName,
        logoBase64: logo,
        orders: detail.orders,
        topProducts: detail.topProducts,
        topProductsProfit: detail.topProductsProfit,
        anchorDate: provider.anchorDate,
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Impossible de télécharger le rapport.')),
        );
      }
    }
  }
}
