import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../theme/app_colors.dart';
import '../../widgets/stat_card.dart';
import '../../widgets/glassmorphism.dart';
import '../../providers/product_provider.dart';
import '../../providers/order_provider.dart';
import '../../models/order.dart';
import '../../utils/responsive.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  double _dailyCashReceived = 0;
  double _dailyCashPct = 0;
  OrderProvider? _orderProv;
  bool _listening = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadDailyCash();
    });
  }

  Future<void> _loadDailyCash() async {
    if (!mounted) return;
    final orderProv = context.read<OrderProvider>();
    try {
      final cash = await orderProv.getDailyCashReceived();
      final pct = await orderProv.todayCashPct();
      if (mounted) {
        setState(() {
          _dailyCashReceived = cash;
          _dailyCashPct = pct;
        });
      }
    } catch (_) {}
  }

  Future<void> _openHelp() async {
    final uri = Uri.parse('https://www.facebook.com/profile.php?id=61594368814496');
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Impossible d\'ouvrir le lien d\'aide.')),
          );
        }
      }
    } catch (e) {
      debugPrint('Erreur ouverture aide: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: ${e.toString()}')),
        );
      }
    }
  }

  void _onOrdersChanged() {
    _loadDailyCash();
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
    final productProvider = context.watch<ProductProvider>();
    final orderProvider = context.watch<OrderProvider>();
    final isWide = MediaQuery.of(context).size.width >= 768;

    return SingleChildScrollView(
      padding: context.responsivePadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Tableau de bord',
                  style: Theme.of(context).textTheme.displaySmall,
                ),
              ),
              OutlinedButton.icon(
                onPressed: _openHelp,
                icon: Icon(Icons.help_outline_rounded, size: context.iconMd),
                label: const Text('Aide'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.primary),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Aperçu de votre activité',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 24),
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: isWide ? 4 : 2,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
              childAspectRatio: isWide ? 1.1 : 0.78,
            ),
            children: [
              StatCard(
                icon: Icons.receipt_long_rounded,
                iconColor: AppColors.primary,
                iconBgColor: AppColors.primary.withValues(alpha: 0.1),
                value: NumberFormat.currency(
                  locale: 'fr',
                  symbol: 'FCFA',
                  decimalDigits: 0,
                ).format(orderProvider.totalRevenue),
                title: 'Revenu total',
                sparklineData: [
                  FlSpot(0, 100),
                  FlSpot(1, 200),
                  FlSpot(2, 150),
                  FlSpot(3, 300),
                  FlSpot(4, 250),
                  FlSpot(5, 400),
                ],
              ),
              StatCard(
                icon: Icons.payments_rounded,
                iconColor: AppColors.success,
                iconBgColor: AppColors.success.withValues(alpha: 0.1),
                value: NumberFormat.currency(
                  locale: 'fr',
                  symbol: 'FCFA',
                  decimalDigits: 0,
                ).format(_dailyCashReceived),
                title: 'Encaissé aujourd\'hui',
                percentage: _dailyCashPct != 0 ? _dailyCashPct : null,
                isUp: _dailyCashPct >= 0,
                sparklineData: [
                  FlSpot(0, 0),
                  FlSpot(1, 0),
                  FlSpot(2, 0),
                  FlSpot(3, 0),
                  FlSpot(4, 0),
                  FlSpot(5, 0),
                ],
              ),
              StatCard(
                icon: Icons.account_balance_wallet_rounded,
                iconColor: AppColors.primary,
                iconBgColor: AppColors.primary.withValues(alpha: 0.1),
                value: NumberFormat.currency(
                  locale: 'fr',
                  symbol: 'FCFA',
                  decimalDigits: 0,
                ).format(productProvider.totalCapital),
                title: 'Capital',
                sparklineData: [
                  FlSpot(0, 80),
                  FlSpot(1, 95),
                  FlSpot(2, 90),
                  FlSpot(3, 110),
                  FlSpot(4, 105),
                  FlSpot(5, 120),
                ],
              ),
              StatCard(
                icon: Icons.inventory_2_rounded,
                iconColor: AppColors.warning,
                iconBgColor: AppColors.warning.withValues(alpha: 0.1),
                value: '${productProvider.products.length}',
                title: 'Produits',
                sparklineData: [
                  FlSpot(0, 50),
                  FlSpot(1, 60),
                  FlSpot(2, 55),
                  FlSpot(3, 70),
                  FlSpot(4, 65),
                  FlSpot(5, 80),
                ],
              ),
              StatCard(
                icon: Icons.shopping_cart_rounded,
                iconColor: AppColors.success,
                iconBgColor: AppColors.success.withValues(alpha: 0.1),
                value: '${orderProvider.todayOrderCount}',
                title: 'Ventes aujourd\'hui',
                percentage: orderProvider.todayOrderCountPct,
                isUp: orderProvider.todayOrderCountPct >= 0,
                sparklineData: [
                  FlSpot(0, 30),
                  FlSpot(1, 25),
                  FlSpot(2, 35),
                  FlSpot(3, 20),
                  FlSpot(4, 28),
                  FlSpot(5, 15),
                ],
              ),
              StatCard(
                icon: Icons.warning_amber_rounded,
                iconColor: AppColors.error,
                iconBgColor: AppColors.error.withValues(alpha: 0.1),
                value: '${productProvider.lowStockCount}',
                title: 'Stock faible',
                sparklineData: [
                  FlSpot(0, 8),
                  FlSpot(1, 6),
                  FlSpot(2, 10),
                  FlSpot(3, 7),
                  FlSpot(4, 5),
                  FlSpot(5, 4),
                ],
              ),
            ],
          ),
          const SizedBox(height: 24),
          if (productProvider.lowStockCount + productProvider.outOfStockCount >
              0)
            _buildStockAlerts(context, productProvider),
          if (productProvider.lowStockCount + productProvider.outOfStockCount >
              0)
            const SizedBox(height: 24),
          if (isWide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: _buildRevenueChart(context, orderProvider),
                ),
                const SizedBox(width: 16),
                Expanded(
                  flex: 2,
                  child: _buildRecentOrders(context, orderProvider),
                ),
              ],
            )
          else
            Column(
              children: [
                _buildRevenueChart(context, orderProvider),
                const SizedBox(height: 16),
                _buildRecentOrders(context, orderProvider),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildStockAlerts(
    BuildContext context,
    ProductProvider productProvider,
  ) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final alerts =
        productProvider.products
            .where(
              (p) =>
                  p.stockQuantity <= 0 ||
                  (p.minStock != null && p.stockQuantity <= p.minStock!),
            )
            .toList()
          ..sort((a, b) => a.stockQuantity.compareTo(b.stockQuantity));

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                size: context.iconSm,
                color: AppColors.warning,
              ),
              const SizedBox(width: 8),
              Text(
                'Alertes stock',
                style: TextStyle(
                  fontSize: context.fontSizeLg,
                  fontWeight: FontWeight.w600,
                  color: onSurface,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${alerts.length}',
                  style: TextStyle(
                    fontSize: context.fontSizeSm,
                    fontWeight: FontWeight.w600,
                    color: AppColors.error,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...alerts.map((product) {
            final isOutOfStock = product.stockQuantity <= 0;
            return Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: AppColors.border.withValues(alpha: 0.3),
                  ),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isOutOfStock ? AppColors.error : AppColors.warning,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      product.name,
                      style: TextStyle(
                        fontSize: context.fontSizeMd,
                        fontWeight: FontWeight.w500,
                        color: onSurface,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isOutOfStock
                          ? AppColors.error.withValues(alpha: 0.1)
                          : AppColors.warning.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      isOutOfStock
                          ? 'Rupture'
                          : '${product.stockQuantity.toStringAsFixed(0)} / ${product.minStock!.toStringAsFixed(0)}',
                      style: TextStyle(
                        fontSize: context.fontSizeSm,
                        fontWeight: FontWeight.w600,
                        color: isOutOfStock
                            ? AppColors.error
                            : AppColors.warning,
                      ),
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

  Widget _buildRevenueChart(BuildContext context, OrderProvider orderProvider) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final onSurfaceDim = onSurface.withValues(alpha: 0.6);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dayNames = ['Dim', 'Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam'];
    final currencyFmt = NumberFormat.currency(
      locale: 'fr',
      symbol: '',
      decimalDigits: 0,
    );

    final spots = List.generate(7, (i) {
      final day = today.subtract(Duration(days: 6 - i));
      final dayStart = DateTime(day.year, day.month, day.day);
      final dayEnd = dayStart.add(
        const Duration(hours: 23, minutes: 59, seconds: 59),
      );
      final total = orderProvider.orders
          .where(
            (o) =>
                o.status == OrderStatus.completed &&
                o.createdAt != null &&
                o.createdAt!.isAfter(
                  dayStart.subtract(const Duration(seconds: 1)),
                ) &&
                o.createdAt!.isBefore(dayEnd),
          )
          .fold(0.0, (sum, o) => sum + o.total);
      return FlSpot(i.toDouble(), total);
    });

    final maxY = spots.fold(0.0, (max, s) => s.y > max ? s.y : max);
    final interval = maxY > 0
        ? (maxY / 4).ceilToDouble().clamp(1, double.infinity)
        : 100;

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Revenus',
            style: TextStyle(
              fontSize: context.fontSizeLg,
              fontWeight: FontWeight.w600,
              color: onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Évolution des 7 derniers jours',
            style: TextStyle(fontSize: context.fontSizeSm, color: onSurfaceDim),
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 220,
            child: LineChart(
              LineChartData(
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: interval.toDouble(),
                  getDrawingHorizontalLine: (value) {
                    return FlLine(
                      color: AppColors.border.withValues(alpha: 0.3),
                      strokeWidth: 1,
                    );
                  },
                ),
                titlesData: FlTitlesData(
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 50,
                      getTitlesWidget: (value, meta) {
                        return Text(
                          currencyFmt.format(value),
                          style: TextStyle(
                            fontSize: context.fontSizeCaption,
                            color: onSurfaceDim,
                          ),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (value, meta) {
                        final idx = value.toInt();
                        if (idx < 0 || idx >= 7) return const SizedBox();
                        final day = today.subtract(Duration(days: 6 - idx));
                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            dayNames[day.weekday % 7],
                            style: TextStyle(
                              fontSize: context.fontSizeCaption,
                              color: onSurfaceDim,
                            ),
                          ),
                        );
                      },
                      interval: 1,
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
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    color: AppColors.primary,
                    barWidth: 3,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (spot, percent, barData, index) {
                        return FlDotCirclePainter(
                          radius: 4,
                          color: Colors.white,
                          strokeWidth: 2,
                          strokeColor: AppColors.primary,
                        );
                      },
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          AppColors.primary.withValues(alpha: 0.2),
                          AppColors.primary.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentOrders(BuildContext context, OrderProvider orderProvider) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Dernières commandes',
            style: TextStyle(
              fontSize: context.fontSizeLg,
              fontWeight: FontWeight.w600,
              color: onSurface,
            ),
          ),
          const SizedBox(height: 16),
          ...(() {
            final recent = orderProvider.orders
                  .where((o) => o.createdAt != null)
                  .toList()
                ..sort((a, b) => (b.createdAt ?? DateTime(0))
                    .compareTo(a.createdAt ?? DateTime(0)));
              return recent.take(5).map((order) {
                return Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: AppColors.border.withValues(alpha: 0.3),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          order.orderNumber,
                          style: TextStyle(
                            fontSize: context.fontSizeMd,
                            fontWeight: FontWeight.w500,
                            color: onSurface,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: order.status == OrderStatus.completed
                          ? AppColors.success.withValues(alpha: 0.1)
                          : order.status == OrderStatus.pending
                          ? AppColors.warning.withValues(alpha: 0.1)
                          : AppColors.error.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      order.status == OrderStatus.completed
                          ? 'Terminée'
                          : order.status == OrderStatus.pending
                          ? 'En attente'
                          : 'Annulée',
                      style: TextStyle(
                        fontSize: context.fontSizeSm,
                        fontWeight: FontWeight.w600,
                        color: order.status == OrderStatus.completed
                            ? AppColors.success
                            : order.status == OrderStatus.pending
                            ? AppColors.warning
                            : AppColors.error,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      NumberFormat.currency(
                        locale: 'fr',
                        symbol: 'FCFA',
                        decimalDigits: 0,
                      ).format(order.total),
                      style: TextStyle(
                        fontSize: context.fontSizeMd,
                        fontWeight: FontWeight.w600,
                        color: onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            );
          }).toList();
          })(),
        ],
      ),
    );
  }
}
