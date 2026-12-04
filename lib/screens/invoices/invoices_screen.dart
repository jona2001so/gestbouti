import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../theme/app_colors.dart';
import '../../widgets/glassmorphism.dart';
import '../../providers/order_provider.dart';
import '../../providers/stock_provider.dart';
import '../../providers/settings_provider.dart';
import '../../models/order.dart';
import '../../utils/responsive.dart';
import '../../utils/print_utils.dart';
import 'invoice_dialogs.dart';

class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key});

  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<OrderProvider>();
    final allInvoices = provider.orders
        .where((o) => o.status == OrderStatus.completed)
        .toList();
    final query = _query.trim().toLowerCase();
    final invoices = query.isEmpty
        ? allInvoices
        : allInvoices.where((o) {
            final num = o.orderNumber.toLowerCase();
            final cust = o.customerName?.toLowerCase() ?? '';
            final seller = o.sellerName?.toLowerCase() ?? '';
            return num.contains(query) ||
                cust.contains(query) ||
                seller.contains(query);
          }).toList();
    final stockProvider = context.watch<StockProvider>();
    final companyName = context.select<SettingsProvider, String>(
      (s) => s.companyName,
    );
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final onSurfaceDim = onSurface.withValues(alpha: 0.6);
    final currencyFmt = NumberFormat.currency(
      locale: 'fr',
      symbol: 'FCFA',
      decimalDigits: 0,
    );
    final isMobile = context.isMobile;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: context.responsivePadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Factures',
                  style: Theme.of(context).textTheme.displaySmall,
                ),
                const SizedBox(height: 4),
                Text(
                  '${invoices.length} facture(s)',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              context.horizontalPadding.left,
              4,
              context.horizontalPadding.right,
              8,
            ),
            child: _buildSearchField(context, theme),
          ),
          Expanded(
            child: allInvoices.isEmpty
                ? _buildEmptyState(context)
                : invoices.isEmpty
                    ? _buildNoResult(context)
                    : ListView.builder(
                        padding: context.horizontalPadding,
                        itemCount: invoices.length,
                        itemBuilder: (context, index) {
                          final order = invoices[index];
                          final delivered = isOrderDelivered(order, stockProvider.movements);
                          return GlassCard(
                            margin: const EdgeInsets.only(bottom: 8),
                            glowOpacity: 0.03,
                            child: InkWell(
                              onTap: () =>
                                  showInvoiceDetail(context, order, companyName),
                              borderRadius: BorderRadius.circular(12),
                              child: Padding(
                                padding: EdgeInsets.all(isMobile ? 8 : 0),
                                child: isMobile
                                    ? _buildMobileCard(
                                        context, order, companyName,
                                        onSurface, onSurfaceDim, currencyFmt, delivered,
                                      )
                                    : _buildWideCard(
                                        context, order, companyName,
                                        onSurface, onSurfaceDim, currencyFmt, delivered,
                                      ),
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchField(BuildContext context, ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    return TextField(
      onChanged: (v) => setState(() => _query = v),
      style: TextStyle(fontSize: context.fontSizeMd, color: theme.colorScheme.onSurface),
      decoration: InputDecoration(
        hintText: 'Rechercher par n°, client ou vendeur…',
        hintStyle: TextStyle(fontSize: context.fontSizeMd),
        prefixIcon: const Icon(Icons.search_rounded, size: 20),
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.clear_rounded, size: 18),
                onPressed: () => setState(() => _query = ''),
              ),
        isDense: true,
        filled: true,
        fillColor: isDark
            ? const Color(0xFF1E1E36).withValues(alpha: 0.85)
            : Colors.white,
        contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: isDark ? const Color(0xFF2A2A45) : AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: isDark ? const Color(0xFF2A2A45) : AppColors.border),
        ),
      ),
    );
  }

  Widget _buildNoResult(BuildContext context) {
    final theme = Theme.of(context);
    final onSurfaceDim = theme.colorScheme.onSurface.withValues(alpha: 0.6);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.search_off_rounded, size: 48, color: onSurfaceDim.withValues(alpha: 0.4)),
          const SizedBox(height: 12),
          Text(
            'Aucune facture trouvée',
            style: TextStyle(
              fontSize: context.fontSizeLg,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Essayez un autre numéro, client ou vendeur',
            style: TextStyle(fontSize: context.fontSizeMd, color: onSurfaceDim),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileCard(
    BuildContext context,
    Order order,
    String companyName,
    Color onSurface,
    Color onSurfaceDim,
    NumberFormat currencyFmt,
    bool delivered,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.description_rounded,
                color: AppColors.primary,
                size: context.iconMd,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                order.orderNumber,
                style: TextStyle(
                  fontSize: context.fontSizeMd,
                  fontWeight: FontWeight.w500,
                  color: onSurface,
                ),
              ),
            ),
            Text(
              currencyFmt.format(order.total),
              style: TextStyle(
                fontSize: context.fontSizeMd,
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (order.customerName != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(
                  children: [
                    Icon(Icons.person_rounded,
                        size: context.fontSizeSm, color: onSurfaceDim),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        order.customerName!,
                        style: TextStyle(fontSize: context.fontSizeSm, color: onSurfaceDim),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            if (order.sellerName != null && order.sellerName!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(
                  children: [
                    Icon(Icons.badge_rounded,
                        size: context.fontSizeSm, color: onSurfaceDim),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        order.sellerName!,
                        style: TextStyle(fontSize: context.fontSizeSm, color: onSurfaceDim),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Row(
                children: [
                  Icon(Icons.calendar_today_rounded,
                      size: context.fontSizeSm, color: onSurfaceDim),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      DateFormat('dd/MM/yyyy HH:mm')
                          .format(order.createdAt ?? DateTime.now()),
                      style: TextStyle(fontSize: context.fontSizeSm, color: onSurfaceDim),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _actionButton(
              context,
              Icons.receipt_rounded,
              'Facture',
              AppColors.primary,
               () => (() async {
                 final l = context.read<SettingsProvider>().logoBase64;
                 try {
                   await printInvoice(order, companyName, logoBase64: l, comment: context.read<SettingsProvider>().ticketComment);
                 } catch (e) {
                   if (context.mounted) {
                     ScaffoldMessenger.of(context).showSnackBar(
                       SnackBar(content: Text('Erreur impression: $e'), backgroundColor: AppColors.error),
                     );
                   }
                 }
               })(),
            ),
            if (order.paymentStatus == PaymentStatus.deposit && !delivered)
              _actionButton(
                context,
                Icons.local_shipping_rounded,
                'Livrer',
                AppColors.success,
                () => confirmDeliver(context, order),
                tooltipLabel: 'Livrer et générer le bon de livraison',
              )
            else
              _actionButton(
                context,
                Icons.local_shipping_rounded,
                'Bon',
                AppColors.success,
                () => (() async {
                 final l = context.read<SettingsProvider>().logoBase64;
                 try {
                   await printDeliveryNote(order, companyName, logoBase64: l, comment: context.read<SettingsProvider>().ticketComment);
                 } catch (e) {
                   if (context.mounted) {
                     ScaffoldMessenger.of(context).showSnackBar(
                       SnackBar(content: Text('Erreur impression: $e'), backgroundColor: AppColors.error),
                     );
                   }
                 }
               })(),
              ),
            if (order.amountDue > 0) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  currencyFmt.format(order.amountDue),
                  style: TextStyle(
                    fontSize: context.fontSizeSm,
                    fontWeight: FontWeight.w600,
                    color: AppColors.error,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _actionButton(
                context,
                Icons.payments_rounded,
                'Payer',
                AppColors.warning,
                () => payRemaining(context, order),
                tooltipLabel: 'Encaisser le reste à payer',
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildWideCard(
    BuildContext context,
    Order order,
    String companyName,
    Color onSurface,
    Color onSurfaceDim,
    NumberFormat currencyFmt,
    bool delivered,
  ) {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            Icons.description_rounded,
            color: AppColors.primary,
            size: context.iconLg,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                order.orderNumber,
                style: TextStyle(
                  fontSize: context.fontSizeMd,
                  fontWeight: FontWeight.w500,
                  color: onSurface,
                ),
              ),
              if (order.customerName != null)
                Text(
                  order.customerName!,
                  style: TextStyle(
                    fontSize: context.fontSizeSm,
                    color: onSurfaceDim,
                  ),
                ),
              if (order.sellerName != null && order.sellerName!.isNotEmpty)
                Text(
                  order.sellerName!,
                  style: TextStyle(
                    fontSize: context.fontSizeSm,
                    color: onSurfaceDim,
                  ),
                ),
            ],
          ),
        ),
        Text(
          DateFormat('dd/MM/yyyy HH:mm')
              .format(order.createdAt ?? DateTime.now()),
          style: TextStyle(fontSize: context.fontSizeSm, color: onSurfaceDim),
        ),
        const SizedBox(width: 12),
        Text(
          currencyFmt.format(order.total),
          style: TextStyle(
            fontSize: context.fontSizeMd,
            fontWeight: FontWeight.w600,
            color: onSurface,
          ),
        ),
        const SizedBox(width: 8),
        _actionButton(
          context,
          Icons.receipt_rounded,
          'Facture',
          AppColors.primary,
          () => (() async { final l = context.read<SettingsProvider>().logoBase64; await printInvoice(order, companyName, logoBase64: l, comment: context.read<SettingsProvider>().ticketComment); })(),
        ),
        const SizedBox(width: 4),
        if (order.paymentStatus == PaymentStatus.deposit && !delivered)
          _actionButton(
            context,
            Icons.local_shipping_rounded,
            'Livrer',
            AppColors.success,
            () => confirmDeliver(context, order),
            tooltipLabel: 'Livrer et générer le bon de livraison',
          )
        else
          _actionButton(
            context,
            Icons.local_shipping_rounded,
            'Bon',
            AppColors.success,
            () => (() async { final l = context.read<SettingsProvider>().logoBase64; await printDeliveryNote(order, companyName, logoBase64: l, comment: context.read<SettingsProvider>().ticketComment); })(),
          ),
        if (order.amountDue > 0) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.error.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              currencyFmt.format(order.amountDue),
              style: TextStyle(
                fontSize: context.fontSizeSm,
                fontWeight: FontWeight.w600,
                color: AppColors.error,
              ),
            ),
          ),
          const SizedBox(width: 8),
          _actionButton(
            context,
            Icons.payments_rounded,
            'Payer',
            AppColors.warning,
            () => payRemaining(context, order),
            tooltipLabel: 'Encaisser le reste à payer',
          ),
        ],
      ],
    );
  }

  Widget _actionButton(
    BuildContext context,
    IconData icon,
    String tooltip,
    Color color,
    VoidCallback onPressed, {
    String? tooltipLabel,
  }) {
    return Tooltip(
      message: tooltipLabel ?? (tooltip == 'Facture'
          ? 'Imprimer la facture'
          : 'Imprimer le bon de livraison'),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: context.iconSm, color: color),
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final onSurfaceDim = onSurface.withValues(alpha: 0.6);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.receipt_long_rounded,
            size: 64,
            color: onSurfaceDim.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 16),
          Text(
            'Aucune facture',
            style: TextStyle(
              fontSize: context.fontSizeXl,
              fontWeight: FontWeight.w600,
              color: onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Les factures apparaîtront ici après chaque vente',
            style: TextStyle(fontSize: context.fontSizeMd, color: onSurfaceDim),
          ),
        ],
      ),
    );
  }
}
