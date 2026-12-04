import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../theme/app_colors.dart';
import '../../providers/order_provider.dart';
import '../../providers/client_provider.dart';
import '../../providers/stock_provider.dart';
import '../../providers/settings_provider.dart';
import '../../models/order.dart';
import '../../models/client.dart';
import '../../models/stock_movement.dart';
import '../../utils/responsive.dart';
import '../../utils/print_utils.dart';
import '../../utils/receipt_utils.dart';
import '../../utils/thermal_ticket_utils.dart';

void showInvoiceDetail(
  BuildContext context,
  Order order,
  String companyName,
) {
  final theme = Theme.of(context);
  final onSurface = theme.colorScheme.onSurface;
  final onSurfaceDim = onSurface.withValues(alpha: 0.6);
  final currencyFmt = NumberFormat.currency(
    locale: 'fr',
    symbol: 'FCFA',
    decimalDigits: 0,
  );
  final dateFmt = DateFormat('dd/MM/yyyy');
  final timeFmt = DateFormat('HH:mm');
  final isMobile = context.isMobile;

  showDialog(
    context: context,
    builder: (ctx) => Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: EdgeInsets.all(isMobile ? 12 : 40),
      child: SingleChildScrollView(
        child: Padding(
          padding: EdgeInsets.all(isMobile ? 16 : 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.description_rounded, color: AppColors.primary, size: context.iconLg),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      order.orderNumber,
                      style: TextStyle(fontSize: context.fontSizeXl, fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const Divider(),
              _section('Émetteur', [
                _row('Émetteur', companyName, context),
                if (order.sellerName != null)
                  _row('Vendeur', order.sellerName!, context),
              ], context),
              const SizedBox(height: 12),
              _section('Client', [
                _row('Nom', order.customerName ?? '—', context),
              ], context),
              const SizedBox(height: 12),
              _section('Facture', [
                _row('N°', order.orderNumber, context),
                _row('Date', dateFmt.format(order.createdAt ?? DateTime.now()), context),
                _row('Heure', timeFmt.format(order.createdAt ?? DateTime.now()), context),
                _row('Statut', paymentLabel(order.paymentStatus), context),
                if (order.amountDue > 0)
                  _row('Restant dû', currencyFmt.format(order.amountDue), context),
              ], context),
              const SizedBox(height: 16),
              Text(
                'Articles',
                style: TextStyle(fontSize: context.fontSizeMd, fontWeight: FontWeight.w600, color: onSurface),
              ),
              const SizedBox(height: 8),
              ...order.items.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Text(item.productName, style: TextStyle(fontSize: context.fontSizeMd, color: onSurface)),
                      ),
                      SizedBox(
                        width: isMobile ? 40 : 50,
                        child: Text('x${item.quantity.toStringAsFixed(0)}', style: TextStyle(fontSize: context.fontSizeMd, color: onSurfaceDim)),
                      ),
                      SizedBox(
                        width: isMobile ? 70 : 90,
                        child: Text(
                          '${currencyFmt.format(item.unitPrice)}${item.sellByPackage ? '/b' : ''}',
                          style: TextStyle(fontSize: context.fontSizeMd, color: onSurfaceDim),
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      SizedBox(
                        width: isMobile ? 70 : 90,
                        child: Text(currencyFmt.format(item.totalPrice), style: TextStyle(fontSize: context.fontSizeMd, fontWeight: FontWeight.w600, color: onSurface), textAlign: TextAlign.right),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(thickness: 1),
              const SizedBox(height: 4),
              _totalRow('Sous-total', currencyFmt.format(order.subtotal), context),
              if (order.tax > 0) _totalRow('Taxe', currencyFmt.format(order.tax), context),
              if (order.discount > 0) _totalRow('Remise', currencyFmt.format(order.discount), context),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Total', style: TextStyle(fontSize: context.fontSizeLg, fontWeight: FontWeight.bold, color: onSurface)),
                  Text(currencyFmt.format(order.total), style: TextStyle(fontSize: context.fontSizeXl, fontWeight: FontWeight.bold, color: AppColors.primary)),
                ],
              ),
              const SizedBox(height: 12),
              _paymentInfoBox(order, currencyFmt, context),
              if (order.paymentStatus == PaymentStatus.deposit) ...[
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    ElevatedButton.icon(
                      icon: const Icon(Icons.local_shipping_rounded, size: 18),
                      onPressed: () => confirmDeliver(ctx, order),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                      ),
                      label: const Text('Livrer - Générer le bon de livraison'),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(height: 1, color: onSurfaceDim.withValues(alpha: 0.3)),
                        const SizedBox(height: 4),
                        Text('Signature client', style: TextStyle(fontSize: context.fontSizeSm, color: onSurfaceDim)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Container(height: 1, color: onSurfaceDim.withValues(alpha: 0.3)),
                        const SizedBox(height: 4),
                        Text('Cachet / Signature', style: TextStyle(fontSize: context.fontSizeSm, color: onSurfaceDim), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildPrintButtons(context, order, companyName),
              if (order.amountPaid > 0) ...[
                const SizedBox(height: 4),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  alignment: WrapAlignment.end,
                  children: [
                    TextButton.icon(
                      icon: const Icon(Icons.payments_rounded, size: 16),
                      onPressed: () async {
                        final settings = context.read<SettingsProvider>();
                        final clientProv = context.read<ClientProvider>();
                        final client = order.customerId != null
                            ? clientProv.clients.where((c) => c.id == order.customerId).firstOrNull
                            : null;
                        final paidHere = order.amountPaid;
                        final remaining = client?.balance ?? order.amountDue;
                        await printPaymentReceipt(
                          client ?? (Client()..name = order.customerName ?? 'Client'),
                          paidHere,
                          remaining,
                          [
                            {
                              'orderNumber': order.orderNumber,
                              'total': order.total,
                              'previousPaid': 0.0,
                              'paidHere': paidHere,
                            },
                          ],
                          settings.companyName,
                          logoBase64: settings.logoBase64,
                          comment: settings.ticketComment,
                        );
                      },
                      label: const Text('Imprimer reçu'),
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.download_rounded, size: 16),
                      onPressed: () async {
                        final settings = context.read<SettingsProvider>();
                        final clientProv = context.read<ClientProvider>();
                        final client = order.customerId != null
                            ? clientProv.clients.where((c) => c.id == order.customerId).firstOrNull
                            : null;
                        final paidHere = order.amountPaid;
                        final remaining = client?.balance ?? order.amountDue;
                        await shareReceipt(
                          client ?? (Client()..name = order.customerName ?? 'Client'),
                          paidHere,
                          remaining,
                          [
                            {
                              'orderNumber': order.orderNumber,
                              'total': order.total,
                              'previousPaid': 0.0,
                              'paidHere': paidHere,
                            },
                          ],
                          settings.companyName,
                          logoBase64: settings.logoBase64,
                          comment: settings.ticketComment,
                        );
                      },
                      label: const Text('Télécharger reçu'),
                    ),
                  ],
                ),
              ],
              if (order.status != OrderStatus.cancelled)
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (order.amountDue > 0)
                      ElevatedButton.icon(
                        icon: const Icon(Icons.payments_rounded, size: 16),
                        onPressed: () => payRemaining(ctx, order, pageContext: context),
                        label: const Text('Payer le reste'),
                      ),
                    if (order.paymentStatus != PaymentStatus.paid)
                      TextButton.icon(
                        icon: const Icon(Icons.payment_rounded, size: 16),
                        onPressed: () => showEditPayment(ctx, order),
                        label: const Text('Ajuster paiement'),
                        style: TextButton.styleFrom(foregroundColor: AppColors.primary),
                      ),
                    const SizedBox(width: 4),
                    TextButton.icon(
                      icon: const Icon(Icons.cancel_outlined, size: 16),
                      onPressed: () => confirmCancel(ctx, order),
                      label: const Text('Annuler la vente'),
                      style: TextButton.styleFrom(foregroundColor: AppColors.error),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _paymentInfoBox(Order order, NumberFormat currencyFmt, BuildContext context) {
  final surface = Theme.of(context).colorScheme.surfaceContainerHighest;
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: surface,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Montant payé', style: TextStyle(fontSize: context.fontSizeMd, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6))),
            Text(
              currencyFmt.format(order.amountPaid),
              style: TextStyle(fontSize: context.fontSizeMd, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.onSurface),
            ),
          ],
        ),
        if (order.amountDue > 0) ...[
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Reste à payer', style: TextStyle(fontSize: context.fontSizeMd, color: AppColors.error)),
              Text(
                currencyFmt.format(order.amountDue),
                style: TextStyle(fontSize: context.fontSizeMd, fontWeight: FontWeight.bold, color: AppColors.error),
              ),
            ],
          ),
        ],
      ],
    ),
  );
}

Widget _section(String title, List<Widget> rows, BuildContext context) {
  final onSurfaceDim = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6);
  final surface = Theme.of(context).colorScheme.surfaceContainerHighest;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: TextStyle(fontSize: context.fontSizeSm, fontWeight: FontWeight.w600, color: onSurfaceDim)),
      const SizedBox(height: 4),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows),
      ),
    ],
  );
}

Widget _row(String label, String value, BuildContext context) {
  final onSurface = Theme.of(context).colorScheme.onSurface;
  final onSurfaceDim = onSurface.withValues(alpha: 0.6);
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: context.fontSizeMd, color: onSurfaceDim)),
        Text(value, style: TextStyle(fontSize: context.fontSizeMd, fontWeight: FontWeight.w500, color: onSurface)),
      ],
    ),
  );
}

Widget _totalRow(String label, String value, BuildContext context) {
  final onSurface = Theme.of(context).colorScheme.onSurface;
  final onSurfaceDim = onSurface.withValues(alpha: 0.6);
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: context.fontSizeMd, color: onSurfaceDim)),
        Text(value, style: TextStyle(fontSize: context.fontSizeMd, color: onSurface)),
      ],
    ),
  );
}

void confirmCancel(BuildContext ctx, Order order) {
  final currencyFmt = NumberFormat.currency(locale: 'fr', symbol: 'FCFA ', decimalDigits: 0);
  showDialog(
    context: ctx,
    builder: (c) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Annuler la vente'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Annuler ${order.orderNumber} ?'),
          const SizedBox(height: 8),
          Text('Les articles seront remis en stock.', style: TextStyle(fontSize: 12, color: Theme.of(c).colorScheme.onSurface.withValues(alpha: 0.6))),
          if (order.amountDue > 0)
            Text('La dette de ${currencyFmt.format(order.amountDue)} sera annulée.', style: TextStyle(fontSize: 12, color: AppColors.warning)),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Non')),
        ElevatedButton(
          onPressed: () async {
            Navigator.pop(c);
            final orderProv = ctx.read<OrderProvider>();
            final clientProv = ctx.read<ClientProvider>();
            final stockProv = ctx.read<StockProvider>();
            await orderProv.cancelOrder(order, stockProvider: stockProv, clientProvider: clientProv);
            if (ctx.mounted) Navigator.pop(ctx);
          },
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
          child: const Text('Oui, annuler'),
        ),
      ],
    ),
  );
}

void showEditPayment(BuildContext ctx, Order order) {
  final currencyFmt = NumberFormat.currency(locale: 'fr', symbol: 'FCFA ', decimalDigits: 0);
  final amountCtrl = TextEditingController(text: order.amountPaid.toStringAsFixed(0));
  final previousPaid = order.amountPaid;

  showDialog(
    context: ctx,
    builder: (c) => StatefulBuilder(
      builder: (c, setDialogState) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Ajuster le paiement'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${order.orderNumber} — Total: ${currencyFmt.format(order.total)}', style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 8),
            Text('Restant dû: ${currencyFmt.format(order.amountDue)}', style: TextStyle(fontSize: 12, color: AppColors.warning)),
            const SizedBox(height: 12),
            TextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Nouveau montant payé',
                prefixText: 'FCFA ',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Annuler')),
          ElevatedButton(
            onPressed: () async {
              try {
                final text = amountCtrl.text.trim();
                final newAmount = text.isEmpty ? 0.0 : (int.tryParse(text) ?? 0).toDouble();
                final clamped = newAmount.clamp(0.0, order.total);
                final PaymentStatus status;
                if (clamped >= order.total) {
                  status = PaymentStatus.paid;
                } else if (clamped > 0) {
                  status = PaymentStatus.partial;
                } else {
                  status = PaymentStatus.unpaid;
                }
                Navigator.pop(c);
                if (!ctx.mounted) return;
                final orderProv = ctx.read<OrderProvider>();
                final clientProv = ctx.read<ClientProvider>();
                await orderProv.updatePayment(order, status, clamped, clientProvider: clientProv);
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                final paidDelta = clamped - previousPaid;
                if (paidDelta > 0 && ctx.mounted) {
                  _showReceiptChoice(ctx, order, previousPaid, paidDelta, clamped);
                }
              } catch (e) {
                if (c.mounted) Navigator.pop(c);
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('Erreur: $e'), backgroundColor: AppColors.error),
                  );
                }
              }
            },
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    ),
  );
}

void _showReceiptChoice(
  BuildContext context,
  Order order,
  double previousPaid,
  double paidDelta,
  double newTotalPaid,
) {
  final settings = context.read<SettingsProvider>();
  final clientProv = context.read<ClientProvider>();
  final client = order.customerId != null
      ? clientProv.clients.where((c) => c.id == order.customerId).firstOrNull
      : null;
  final receiptClient = client ?? (Client()..name = order.customerName ?? 'Client');
  final remaining = client?.balance ?? (order.total - newTotalPaid);

  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Paiement enregistré'),
      content: const Text('Voulez-vous générer un reçu pour ce paiement ?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Non'),
        ),
        TextButton.icon(
          icon: const Icon(Icons.print_rounded, size: 16),
          onPressed: () async {
            Navigator.pop(ctx);
            await printPaymentReceipt(
              receiptClient,
              paidDelta,
              remaining,
              [
                {
                  'orderNumber': order.orderNumber,
                  'total': order.total,
                  'previousPaid': previousPaid,
                  'paidHere': paidDelta,
                },
              ],
              settings.companyName,
              logoBase64: settings.logoBase64,
              comment: settings.ticketComment,
            );
          },
          label: const Text('Imprimer'),
        ),
        ElevatedButton.icon(
          icon: const Icon(Icons.download_rounded, size: 16),
          onPressed: () async {
            Navigator.pop(ctx);
            await shareReceipt(
              receiptClient,
              paidDelta,
              remaining,
              [
                {
                  'orderNumber': order.orderNumber,
                  'total': order.total,
                  'previousPaid': previousPaid,
                  'paidHere': paidDelta,
                },
              ],
              settings.companyName,
              logoBase64: settings.logoBase64,
              comment: settings.ticketComment,
            );
          },
          label: const Text('Télécharger'),
        ),
      ],
    ),
  );
}

String paymentLabel(PaymentStatus status) {
  switch (status) {
    case PaymentStatus.paid:
      return 'Payée';
    case PaymentStatus.partial:
      return 'Partielle';
    case PaymentStatus.unpaid:
      return 'Non payée';
    case PaymentStatus.deposit:
      return 'Avance';
  }
}

bool isOrderDelivered(Order order, List<StockMovement> movements) {
  return movements.any((m) => m.reason?.contains('Livraison - ${order.orderNumber}') ?? false);
}

Future<void> deliverOrder(BuildContext ctx, Order order) async {
  final stockProv = ctx.read<StockProvider>();
  final settings = ctx.read<SettingsProvider>();
  if (isOrderDelivered(order, stockProv.movements)) {
    if (ctx.mounted) {
      ScaffoldMessenger.of(ctx).showSnackBar(
        const SnackBar(
          content: Text('Cette facture a déjà été livrée'),
          backgroundColor: AppColors.warning,
        ),
      );
    }
    return;
  }
  for (final item in order.items) {
    final movement = StockMovement()
      ..productId = item.productId
      ..type = item.sellByPackage ? StockMoveType.exit : StockMoveType.detailExit
      ..quantity = item.quantity
      ..reason = 'Livraison - ${order.orderNumber}';
    await stockProv.addMovement(movement);
  }
  if (ctx.mounted) {
    final logoBase64 = settings.logoBase64;
    await printDeliveryNote(order, settings.companyName, logoBase64: logoBase64, comment: settings.ticketComment);
    if (ctx.mounted) {
      ScaffoldMessenger.of(ctx).showSnackBar(
        const SnackBar(
          content: Text('Produit livré, stock mis à jour'),
          backgroundColor: AppColors.success,
        ),
      );
    }
  }
}

void confirmDeliver(BuildContext ctx, Order order) {
  showDialog(
    context: ctx,
    builder: (c) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Livrer cette facture ?'),
      content: Text(
        'Le bon de livraison sera généré et les articles de ${order.orderNumber} seront déduits du stock.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Non')),
        ElevatedButton(
          onPressed: () async {
            Navigator.pop(c);
            await deliverOrder(ctx, order);
          },
          child: const Text('Oui, livrer'),
        ),
      ],
    ),
  );
}

void payRemaining(BuildContext ctx, Order order, {BuildContext? pageContext}) {
  final currencyFmt = NumberFormat.currency(locale: 'fr', symbol: 'FCFA ', decimalDigits: 0);
  final remaining = order.amountDue;
  if (remaining <= 0) return;
  showDialog(
    context: ctx,
    builder: (c) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Payer le reste'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Reste à payer : ${currencyFmt.format(remaining)}'),
          const SizedBox(height: 8),
          Text(
            'Encaisser ce montant et solder la facture ${order.orderNumber} ?',
            style: TextStyle(fontSize: 12, color: Theme.of(c).colorScheme.onSurface.withValues(alpha: 0.6)),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Annuler')),
        ElevatedButton(
          onPressed: () async {
            final previousPaid = order.amountPaid;
            Navigator.pop(c);
            if (!ctx.mounted) return;
            final orderProv = ctx.read<OrderProvider>();
            final clientProv = ctx.read<ClientProvider>();
            try {
              await orderProv.updatePayment(
                order,
                PaymentStatus.paid,
                order.total,
                clientProvider: clientProv,
              );
              if (!ctx.mounted) return;
              ScaffoldMessenger.of(ctx).showSnackBar(
                SnackBar(
                  content: Text('${currencyFmt.format(remaining)} encaissé — facture soldée'),
                  backgroundColor: AppColors.success,
                ),
              );
            } catch (e) {
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(content: Text('Erreur: $e'), backgroundColor: AppColors.error),
                );
              }
              return;
            }
            if (pageContext != null && pageContext.mounted) {
              if (ctx.mounted) Navigator.pop(ctx);
            }
            final receiptCtx = pageContext ?? ctx;
            final paidDelta = order.total - previousPaid;
            if (paidDelta > 0 && receiptCtx.mounted) {
              _showReceiptChoice(receiptCtx, order, previousPaid, paidDelta, order.total);
            }
          },
          child: const Text('Confirmer'),
        ),
      ],
    ),
  );
}

Widget _buildPrintButtons(BuildContext context, Order order, String companyName) {
  final settings = context.read<SettingsProvider>();
  final isThermal = settings.invoiceType == InvoiceType.ticket58 || settings.invoiceType == InvoiceType.ticket80;

  return Column(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      if (isThermal) ...[
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              'Ticket caisse',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton.icon(
              icon: const Icon(Icons.bluetooth_rounded, size: 16),
              onPressed: () async {
                try {
                  final success = await ThermalTicketUtils.printThermalTicket(
                    order,
                    companyName,
                    width: settings.ticketWidth,
                    comment: settings.ticketComment,
                    macAddress: settings.printerMacAddress,
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(success ? 'Ticket envoyé' : 'Connexion imprimante échouée'),
                        backgroundColor: success ? AppColors.success : AppColors.error,
                      ),
                    );
                  }
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Erreur d\'impression'), backgroundColor: AppColors.error),
                    );
                  }
                }
              },
              label: const Text('Ticket BT'),
            ),
            const SizedBox(width: 4),
            TextButton.icon(
              icon: const Icon(Icons.receipt_rounded, size: 16),
              onPressed: () async {
                try {
                  await ThermalTicketUtils.printTicketPdf(
                    order,
                    companyName,
                    width: settings.ticketWidth,
                    comment: settings.ticketComment,
                  );
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Erreur d\'impression'), backgroundColor: AppColors.error),
                    );
                  }
                }
              },
              label: const Text('Ticket PDF'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              'Bon de livraison',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton.icon(
              icon: const Icon(Icons.bluetooth_rounded, size: 16),
              onPressed: () async {
                try {
                  final success = await ThermalTicketUtils.printThermalDeliveryNote(
                    order,
                    companyName,
                    width: settings.ticketWidth,
                    comment: settings.ticketComment,
                    macAddress: settings.printerMacAddress,
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(success ? 'Bon de livraison envoyé' : 'Connexion imprimante échouée'),
                        backgroundColor: success ? AppColors.success : AppColors.error,
                      ),
                    );
                  }
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Erreur d\'impression'), backgroundColor: AppColors.error),
                    );
                  }
                }
              },
              label: const Text('Livraison BT'),
            ),
            const SizedBox(width: 4),
            TextButton.icon(
              icon: const Icon(Icons.local_shipping_rounded, size: 16),
              onPressed: () => ThermalTicketUtils.printDeliveryNotePdf(
                order, companyName, width: settings.ticketWidth,
                comment: settings.ticketComment,
              ),
              label: const Text('Livraison PDF'),
            ),
          ],
        ),
      ],
      if (settings.invoiceType == InvoiceType.factureA4) ...[
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              'Facture A5',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton.icon(
              icon: const Icon(Icons.print_rounded, size: 16),
              onPressed: () async {
                final logoBase64 = settings.logoBase64;
                try {
                  await printInvoice(order, companyName, logoBase64: logoBase64, comment: settings.ticketComment);
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Erreur impression: $e'), backgroundColor: AppColors.error),
                    );
                  }
                }
              },
              label: const Text('Facture A5'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              'Bon de livraison',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton.icon(
              icon: const Icon(Icons.local_shipping_rounded, size: 16),
              onPressed: () async {
                final logoBase64 = settings.logoBase64;
                try {
                  await printDeliveryNote(
                    order,
                    companyName,
                    logoBase64: logoBase64,
                    comment: settings.ticketComment,
                  );
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Erreur impression: $e'), backgroundColor: AppColors.error),
                    );
                  }
                }
              },
              label: const Text('Bon de livraison'),
            ),
          ],
        ),
      ],
    ],
  );
}
