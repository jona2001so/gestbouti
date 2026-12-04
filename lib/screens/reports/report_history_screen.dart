import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../theme/app_colors.dart';
import '../../widgets/glassmorphism.dart';
import '../../providers/report_provider.dart';
import '../../providers/order_provider.dart';
import '../../models/order.dart';
import '../../providers/settings_provider.dart';
import '../../utils/responsive.dart';
import '../../utils/report_pdf.dart';

class ReportHistoryScreen extends StatefulWidget {
  const ReportHistoryScreen({super.key});

  @override
  State<ReportHistoryScreen> createState() => _ReportHistoryScreenState();
}

class _ReportHistoryScreenState extends State<ReportHistoryScreen> {
  ReportPeriod _period = ReportPeriod.day;
  String _query = '';
  int? _downloadingIndex;
  int? _expandedIndex;
  bool _listening = false;
  OrderProvider? _orderProv;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<ReportProvider>();
      provider.refresh();
      _orderProv ??= context.read<OrderProvider>();
      if (!_listening) {
        _orderProv!.addListener(_onOrdersChanged);
        _listening = true;
      }
    });
  }

  @override
  void dispose() {
    _orderProv?.removeListener(_onOrdersChanged);
    super.dispose();
  }

  void _onOrdersChanged() {
    if (mounted) {
      context.read<ReportProvider>().recompute().catchError((_) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ReportProvider>();
    final nf = NumberFormat.currency(locale: 'fr', symbol: 'FCFA', decimalDigits: 0);
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final onSurfaceDim = onSurface.withValues(alpha: 0.6);
    final isDark = theme.brightness == Brightness.dark;

    final summaries = provider.summarizePeriods(_period, seller: provider.selectedSeller);
    final filtered = _query.trim().isEmpty
        ? summaries
        : summaries
            .where((s) => s.label.toLowerCase().contains(_query.trim().toLowerCase()))
            .toList();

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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Historique des rapports',
                  style: theme.textTheme.displaySmall?.copyWith(fontSize: context.fontSizeXl),
                ),
                const SizedBox(height: 4),
                Text(
                  'Retrouvez les ventes de chaque jour, semaine, mois et année',
                  style: theme.textTheme.bodyLarge?.copyWith(fontSize: context.fontSizeMd),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              context.horizontalPadding.left,
              12,
              context.horizontalPadding.right,
              12,
            ),
            child: context.isMobile
                ? Column(
                    children: [
                      _buildPeriodSelector(context),
                      const SizedBox(height: 12),
                      _buildSearchField(context, isDark),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(child: _buildPeriodSelector(context)),
                      const SizedBox(width: 12),
                      _buildSearchField(context, isDark),
                    ],
                  ),
          ),
          Expanded(
            child: summaries.isEmpty
                ? const Center(
                    child: Text('Aucune vente enregistrée pour le moment'),
                  )
                : filtered.isEmpty
                    ? Center(child: Text('Aucune période ne correspond à « $_query »'))
                    : ListView.builder(
                        padding: EdgeInsets.fromLTRB(
                          context.horizontalPadding.left,
                          4,
                          context.horizontalPadding.right,
                          24,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final entry = filtered[index];
                          return _buildHistoryTile(
                            context,
                            nf,
                            entry,
                            index,
                            onSurface,
                            onSurfaceDim,
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodSelector(BuildContext context) {
    final theme = Theme.of(context);
    final onSurfaceDim = theme.colorScheme.onSurface.withValues(alpha: 0.6);
    final isDark = theme.brightness == Brightness.dark;
    final labels = {
      ReportPeriod.day: 'Jour',
      ReportPeriod.week: 'Semaine',
      ReportPeriod.month: 'Mois',
      ReportPeriod.year: 'Année',
    };

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E36).withValues(alpha: 0.85) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isDark ? const Color(0xFF2A2A45) : AppColors.border),
      ),
      child: Row(
        children: ReportPeriod.values.map((period) {
          final isSelected = _period == period;
          return Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _period = period),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: EdgeInsets.symmetric(vertical: context.isMobile ? 8 : 10),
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

  Widget _buildSearchField(BuildContext context, bool isDark) {
    return SizedBox(
      width: context.isMobile ? double.infinity : 200,
      child: TextField(
        onChanged: (v) => setState(() => _query = v),
        style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurface),
        decoration: InputDecoration(
          hintText: 'Rechercher…',
          hintStyle: const TextStyle(fontSize: 13),
          prefixIcon: const Icon(Icons.search_rounded, size: 18),
          isDense: true,
          filled: true,
          fillColor: isDark ? const Color(0xFF1E1E36).withValues(alpha: 0.85) : Colors.white,
          contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: isDark ? const Color(0xFF2A2A45) : AppColors.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: isDark ? const Color(0xFF2A2A45) : AppColors.border),
          ),
        ),
      ),
    );
  }

  Widget _buildHistoryTile(
    BuildContext context,
    NumberFormat nf,
    PeriodSummary entry,
    int index,
    Color onSurface,
    Color onSurfaceDim,
  ) {
    final margin = entry.revenue > 0 ? (entry.profit / entry.revenue * 100) : 0.0;
    final isDownloading = _downloadingIndex == index;
    final isExpanded = _expandedIndex == index;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.calendar_today_rounded, color: AppColors.primary, size: 20),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.label,
                          style: TextStyle(fontSize: context.fontSizeMd, fontWeight: FontWeight.w600, color: onSurface),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${entry.orderCount} facture(s) · CA ${nf.format(entry.revenue)} · Bénéfice ${nf.format(entry.profit)} · Marge ${margin.toStringAsFixed(1)}%',
                          style: TextStyle(fontSize: 12, color: onSurfaceDim),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (isDownloading)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  else
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: isExpanded ? 'Masquer les détails' : 'Voir les détails',
                          onPressed: () => setState(() => _expandedIndex = isExpanded ? null : index),
                          icon: Icon(isExpanded ? Icons.visibility_off_rounded : Icons.visibility_rounded, color: AppColors.primary, size: context.iconMd),
                        ),
                        IconButton(
                          tooltip: 'Télécharger le rapport PDF',
                          onPressed: isDownloading ? null : () => _download(context, context.read<ReportProvider>(), entry, index),
                          icon: Icon(Icons.download_rounded, color: AppColors.primary, size: context.iconMd),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            if (isExpanded)
              _buildExpandedDetail(context, nf, entry, onSurface, onSurfaceDim),
          ],
        ),
      ),
    );
  }

  Widget _buildExpandedDetail(
    BuildContext context,
    NumberFormat nf,
    PeriodSummary entry,
    Color onSurface,
    Color onSurfaceDim,
  ) {
    final provider = context.read<ReportProvider>();
    return FutureBuilder<PeriodReportDetail>(
      future: provider.computePeriodDetailData(_period, anchor: entry.anchor),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        if (!snapshot.hasData) return const SizedBox();
        final detail = snapshot.data!;
        if (detail.orders.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Text('Aucune vente pour cette période', style: TextStyle(color: onSurfaceDim)),
          );
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Divider(),
              const SizedBox(height: 8),
              Text('Détail des ventes (${detail.orderCount})', style: TextStyle(fontWeight: FontWeight.w600, color: onSurface)),
              const SizedBox(height: 8),
              ...detail.orders.map((o) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(o.orderNumber, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: onSurface))),
                        Text(nf.format(o.total), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: onSurface)),
                      ],
                    ),
                    if (o.customerName != null)
                      Text(o.customerName!, style: TextStyle(fontSize: 11, color: onSurfaceDim)),
                    if (o.sellerName != null)
                      Text('Vendeur: ${o.sellerName}', style: TextStyle(fontSize: 11, color: onSurfaceDim)),
                    const SizedBox(height: 4),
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
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Bénéfice: ${nf.format(o.totalProfit)}', style: TextStyle(fontSize: 11, color: o.totalProfit >= 0 ? AppColors.success : AppColors.error)),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: (o.paymentStatus == PaymentStatus.paid ? AppColors.success : o.paymentStatus == PaymentStatus.unpaid ? AppColors.error : AppColors.warning).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            o.paymentStatus == PaymentStatus.paid ? 'Payé' : o.paymentStatus == PaymentStatus.unpaid ? 'Impayé' : o.paymentStatus == PaymentStatus.partial ? 'Partiel' : 'Avance',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: o.paymentStatus == PaymentStatus.paid ? AppColors.success : o.paymentStatus == PaymentStatus.unpaid ? AppColors.error : AppColors.warning),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              )),
            ],
          ),
        );
      },
    );
  }

  Future<void> _download(
    BuildContext context,
    ReportProvider provider,
    PeriodSummary entry,
    int index,
  ) async {
    setState(() => _downloadingIndex = index);
    try {
      final detail = await provider.computePeriodDetailData(_period, anchor: entry.anchor);
      if (!context.mounted) return;
      final settings = context.read<SettingsProvider>();
      final safeCompany = settings.companyName
          .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
          .replaceAll(RegExp(r'\s+'), '_');
      final fileNameCompany = safeCompany.trim().isEmpty ? 'Boutique' : safeCompany;
      await generateReportPdf(
        data: ReportData(
          revenue: detail.revenue,
          profit: detail.profit,
          orderCount: detail.orderCount,
          cashReceived: detail.cashReceived,
          debtPayments: detail.debtPayments,
          revenueChart: detail.revenueChart,
          profitChart: detail.profitChart,
          orderCountChart: detail.orderCountChart,
        ),
        period: _period,
        companyName: settings.companyName,
        logoBase64: settings.logoBase64,
        orders: detail.orders,
        topProducts: detail.topProducts,
        topProductsProfit: detail.topProductsProfit,
        anchorDate: entry.anchor,
        fileName: 'Rapport_${_period.name}_${_period == ReportPeriod.day ? entry.label : entry.anchor.year}_$fileNameCompany.pdf',
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur lors du téléchargement : $e')),
        );
      }
    } finally {
      if (context.mounted) setState(() => _downloadingIndex = null);
    }
  }
}