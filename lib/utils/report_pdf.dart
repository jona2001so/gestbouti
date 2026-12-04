import 'dart:convert';
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import '../models/order.dart';
import '../providers/report_provider.dart';

Future<void> generateReportPdf({
  required ReportData data,
  required ReportPeriod period,
  required String companyName,
  String? logoBase64,
  List<Order>? orders,
  Map<String, double>? topProducts,
  Map<String, double>? topProductsProfit,
  String? fileName,
  DateTime? anchorDate,
}) async {
  final currencyFmt = NumberFormat.currency(
    locale: 'fr',
    symbol: 'FCFA',
    decimalDigits: 0,
  );
  final dateFmt = DateFormat('dd/MM/yyyy');
  final timeFmt = DateFormat('HH:mm');
  final now = DateTime.now();

  final doc = pw.Document();

  pw.ImageProvider? logoImage;
  if (logoBase64 != null && logoBase64.isNotEmpty) {
    try {
      final bytes = base64Decode(logoBase64);
      logoImage = pw.MemoryImage(Uint8List.fromList(bytes));
    } catch (_) {}
  }

  final periodLabels = {
    ReportPeriod.day: 'Jour',
    ReportPeriod.week: 'Semaine',
    ReportPeriod.month: 'Mois',
    ReportPeriod.year: 'Année',
  };

  final profitMargin = data.revenue > 0
      ? ((data.profit / data.revenue) * 100).toStringAsFixed(1)
      : '0.0';

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (ctx) => [
        _buildHeader(companyName, logoImage, now, dateFmt, timeFmt),
        pw.SizedBox(height: 24),
        _buildTitle(periodLabels[period] ?? ''),
        pw.SizedBox(height: 20),
        _buildSummaryCards(data, currencyFmt, profitMargin),
        pw.SizedBox(height: 28),
        _buildEvolutionSection(data, currencyFmt, anchorDate: anchorDate),
        ..._buildSalesDetailSections(orders, currencyFmt, period: period),
        ..._buildTopProductsSections(topProducts, topProductsProfit, currencyFmt),
        pw.SizedBox(height: 24),
        _buildFooter(now, dateFmt, timeFmt),
      ],
    ),
  );

  await Printing.layoutPdf(
    name: fileName ?? 'Rapport_${companyName}_${DateFormat('yyyyMMdd').format(now)}.pdf',
    onLayout: (PdfPageFormat format) async => doc.save(),
  );
}

pw.Widget _buildHeader(
  String companyName,
  pw.ImageProvider? logoImage,
  DateTime now,
  DateFormat dateFmt,
  DateFormat timeFmt,
) {
  return pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [
      pw.Row(
        children: [
          if (logoImage != null)
            pw.Container(
              width: 48,
              height: 48,
              child: pw.Image(logoImage),
            ),
          if (logoImage != null) pw.SizedBox(width: 12),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                companyName,
                style: pw.TextStyle(
                  fontSize: 20,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                'Rapport de ventes',
                style: pw.TextStyle(
                  fontSize: 12,
                  color: PdfColors.teal,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Text(
            dateFmt.format(now),
            style: pw.TextStyle(
              fontSize: 12,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            timeFmt.format(now),
            style: pw.TextStyle(fontSize: 10, color: PdfColors.grey),
          ),
        ],
      ),
    ],
  );
}

pw.Widget _buildTitle(String periodLabel) {
  return pw.Container(
    width: double.infinity,
    padding: const pw.EdgeInsets.symmetric(vertical: 12, horizontal: 16),
    decoration: pw.BoxDecoration(
      color: PdfColors.teal,
      borderRadius: pw.BorderRadius.circular(8),
    ),
    child: pw.Text(
      'RAPPORT DE VENTES - $periodLabel'.toUpperCase(),
      style: pw.TextStyle(
        fontSize: 14,
        fontWeight: pw.FontWeight.bold,
        color: PdfColors.white,
        letterSpacing: 1,
      ),
      textAlign: pw.TextAlign.center,
    ),
  );
}

pw.Widget _buildSummaryCards(
  ReportData data,
  NumberFormat currencyFmt,
  String profitMargin,
) {
  return pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [
      _buildStatCard(
        'Chiffre d\'affaires',
        currencyFmt.format(data.revenue),
        PdfColors.teal,
      ),
      _buildStatCard(
        'Bénéfice',
        currencyFmt.format(data.profit),
        PdfColors.green,
      ),
      _buildStatCard(
        'Commandes',
        '${data.orderCount}',
        PdfColors.blue,
      ),
      _buildStatCard(
        'Marge',
        '$profitMargin%',
        PdfColors.deepPurple,
      ),
    ],
  );
}

pw.Widget _buildStatCard(String label, String value, PdfColor color) {
  return pw.Expanded(
    child: pw.Container(
      margin: const pw.EdgeInsets.symmetric(horizontal: 4),
      padding: const pw.EdgeInsets.all(14),
      decoration: pw.BoxDecoration(
        color: PdfColors.grey100,
        borderRadius: pw.BorderRadius.circular(10),
        border: pw.Border.all(color: color, width: 0.5),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 9,
              color: PdfColors.grey,
              fontWeight: pw.FontWeight.bold,
            ),
            textAlign: pw.TextAlign.center,
          ),
          pw.SizedBox(height: 8),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 13,
              fontWeight: pw.FontWeight.bold,
              color: color,
            ),
            textAlign: pw.TextAlign.center,
          ),
        ],
      ),
    ),
  );
}

pw.Widget _buildEvolutionSection(
  ReportData data,
  NumberFormat currencyFmt, {
  DateTime? anchorDate,
}) {
  if (data.revenueChart.isEmpty) return pw.SizedBox();

  final rows = <List<String>>[];
  for (var i = 0; i < data.revenueChart.length; i++) {
    final orderCount = i < data.orderCountChart.length
        ? data.orderCountChart[i].value
        : null;
    if (orderCount != null && orderCount <= 0) continue;
    final revenue = data.revenueChart[i].value;
    final profit = data.profitChart[i].value;
    if (revenue == 0 && profit == 0 && orderCount == null) continue;
    rows.add([
      _formatEvolutionLabel(data.revenueChart[i].label, anchorDate),
      currencyFmt.format(revenue),
      currencyFmt.format(profit),
    ]);
  }
  if (rows.isEmpty) return pw.SizedBox();

  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text(
        'Évolution',
        style: pw.TextStyle(
          fontSize: 13,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
      pw.SizedBox(height: 8),
      pw.TableHelper.fromTextArray(
        headerStyle: pw.TextStyle(
          fontSize: 10,
          fontWeight: pw.FontWeight.bold,
          color: PdfColors.white,
        ),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.teal),
        headerPadding: const pw.EdgeInsets.all(8),
        cellPadding: const pw.EdgeInsets.all(8),
        cellStyle: const pw.TextStyle(fontSize: 10),
        cellAlignments: {
          0: pw.Alignment.centerLeft,
          1: pw.Alignment.centerRight,
          2: pw.Alignment.centerRight,
        },
        headers: ['Période', 'Chiffre d\'affaires', 'Bénéfice'],
        data: rows,
      ),
    ],
  );
}

String _formatEvolutionLabel(String label, DateTime? anchorDate) {
  final hourMatch = RegExp(r'^(\d{1,2})h(\d{2})?$').firstMatch(label);
  if (hourMatch != null) {
    final hour = int.parse(hourMatch.group(1)!);
    final minute = hourMatch.group(2) != null ? hourMatch.group(2)! : '00';
    final date = anchorDate ?? DateTime.now();
    final dateStr = DateFormat('dd/MM/yyyy').format(date);
    final hh = hour.toString().padLeft(2, '0');
    return '$dateStr ${hh}h$minute';
  }
  return label;
}

pw.Widget _buildFooter(DateTime now, DateFormat dateFmt, DateFormat timeFmt) {
  return pw.Column(
    children: [
      pw.Divider(color: PdfColors.grey300),
      pw.SizedBox(height: 8),
      pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'Document généré par Gest-Boutique',
            style: pw.TextStyle(fontSize: 8, color: PdfColors.grey),
          ),
          pw.Text(
            '${dateFmt.format(now)} ${timeFmt.format(now)}',
            style: pw.TextStyle(fontSize: 8, color: PdfColors.grey),
          ),
        ],
      ),
    ],
  );
}

String _paymentLabel(Order o) {
  if (o.amountPaid >= o.total && o.total > 0) return 'Payé';
  if (o.amountPaid > 0) {
    return o.paymentStatus == PaymentStatus.deposit ? 'Avance' : 'Partiel';
  }
  return 'Impayé';
}

List<pw.Widget> _buildSalesDetailSections(
  List<Order>? orders,
  NumberFormat currencyFmt, {
  ReportPeriod period = ReportPeriod.day,
}) {
  if (orders == null || orders.isEmpty) return const [];

  final totalVentes = orders.fold(0.0, (s, o) => s + o.total);
  final totalBenefice = orders.fold(0.0, (s, o) => s + o.totalProfit);
  final dateFmt = DateFormat('dd/MM/yyyy');
  final timeFmt = DateFormat('HH:mm');
  final isDayReport = period == ReportPeriod.day;

  final sortedOrders = List<Order>.from(orders);
  if (isDayReport) {
    sortedOrders.sort((a, b) => ((a.createdAt ?? DateTime(0)).millisecondsSinceEpoch)
        .compareTo((b.createdAt ?? DateTime(0)).millisecondsSinceEpoch));
  }

  final sections = <pw.Widget>[
    pw.SizedBox(height: 24),
    pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          'Détail des ventes',
          style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
        ),
        pw.Text(
          '${orders.length} facture(s)',
          style: pw.TextStyle(fontSize: 10, color: PdfColors.grey),
        ),
      ],
    ),
    pw.SizedBox(height: 8),
  ];

  const chunkSize = 25;
  for (var i = 0; i < sortedOrders.length; i += chunkSize) {
    final end = (i + chunkSize < sortedOrders.length) ? i + chunkSize : sortedOrders.length;
    final chunk = sortedOrders.sublist(i, end);
    sections.add(
      pw.TableHelper.fromTextArray(
        headerStyle: pw.TextStyle(
          fontSize: 8,
          fontWeight: pw.FontWeight.bold,
          color: PdfColors.white,
        ),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.teal),
        headerPadding: const pw.EdgeInsets.all(4),
        cellPadding: const pw.EdgeInsets.all(4),
        cellStyle: const pw.TextStyle(fontSize: 8),
        cellAlignments: {
          0: pw.Alignment.centerLeft,
          1: pw.Alignment.centerLeft,
          2: pw.Alignment.centerLeft,
          3: pw.Alignment.centerLeft,
          4: pw.Alignment.centerRight,
          5: pw.Alignment.centerRight,
          6: pw.Alignment.centerLeft,
        },
        headers: isDayReport
            ? ['N°', 'Heure', 'Vendeur', 'Client', 'Total', 'Bénéfice', 'Statut']
            : ['N°', 'Date', 'Vendeur', 'Client', 'Total', 'Bénéfice', 'Statut'],
        data: chunk.map((o) {
          final num = o.orderNumber.isNotEmpty ? o.orderNumber : 'F-${o.id}';
          return [
            num,
            isDayReport
                ? timeFmt.format(o.createdAt ?? DateTime(0))
                : dateFmt.format(o.createdAt ?? DateTime(0)),
            o.sellerName ?? '-',
            o.customerName ?? '-',
            currencyFmt.format(o.total),
            currencyFmt.format(o.totalProfit),
            '${_paymentLabel(o)} (${currencyFmt.format(o.amountPaid)})',
          ];
        }).toList(),
      ),
    );
    sections.add(pw.SizedBox(height: 10));
  }

  sections.add(
    pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          'Total des ventes',
          style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
        ),
        pw.Text(
          '${currencyFmt.format(totalVentes)}  /  Bénéfice : ${currencyFmt.format(totalBenefice)}',
          style: pw.TextStyle(
            fontSize: 11,
            fontWeight: pw.FontWeight.bold,
            color: PdfColors.teal,
          ),
        ),
      ],
    ),
  );

  return sections;
}

List<pw.Widget> _buildTopProductsSections(
  Map<String, double>? topProducts,
  Map<String, double>? topProductsProfit,
  NumberFormat currencyFmt,
) {
  if (topProducts == null || topProducts.isEmpty) return const [];

  final sorted = topProducts.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));

  return [
    pw.SizedBox(height: 24),
    pw.Text(
      'Top produits',
      style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
    ),
    pw.SizedBox(height: 8),
    pw.TableHelper.fromTextArray(
      headerStyle: pw.TextStyle(
        fontSize: 9,
        fontWeight: pw.FontWeight.bold,
        color: PdfColors.white,
      ),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.teal),
      headerPadding: const pw.EdgeInsets.all(6),
      cellPadding: const pw.EdgeInsets.all(6),
      cellStyle: const pw.TextStyle(fontSize: 9),
      cellAlignments: {
        0: pw.Alignment.centerLeft,
        1: pw.Alignment.centerRight,
        2: pw.Alignment.centerRight,
      },
      headers: ['Produit', 'Quantité', 'Bénéfice estimé'],
      data: sorted.map((e) {
        return [
          e.key,
          e.value.toStringAsFixed(0),
          currencyFmt.format(topProductsProfit?[e.key] ?? 0),
        ];
      }).toList(),
    ),
  ];
}

Future<Uint8List> generateReportPdfBytes({
  required ReportData data,
  required ReportPeriod period,
  required String companyName,
  String? logoBase64,
  List<Order>? orders,
  Map<String, double>? topProducts,
  Map<String, double>? topProductsProfit,
  DateTime? anchorDate,
}) async {
  final currencyFmt = NumberFormat.currency(
    locale: 'fr',
    symbol: 'FCFA',
    decimalDigits: 0,
  );
  final now = DateTime.now();

  final doc = pw.Document();

  pw.ImageProvider? logoImage;
  if (logoBase64 != null && logoBase64.isNotEmpty) {
    try {
      final bytes = base64Decode(logoBase64);
      logoImage = pw.MemoryImage(Uint8List.fromList(bytes));
    } catch (_) {}
  }

  final periodLabels = {
    ReportPeriod.day: 'Jour',
    ReportPeriod.week: 'Semaine',
    ReportPeriod.month: 'Mois',
    ReportPeriod.year: 'Année',
  };

  final profitMargin = data.revenue > 0
      ? ((data.profit / data.revenue) * 100).toStringAsFixed(1)
      : '0.0';

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (ctx) => [
        _buildHeader(companyName, logoImage, now,
            DateFormat('dd/MM/yyyy'), DateFormat('HH:mm')),
        pw.SizedBox(height: 24),
        _buildTitle(periodLabels[period] ?? ''),
        pw.SizedBox(height: 20),
        _buildSummaryCards(data, currencyFmt, profitMargin),
        pw.SizedBox(height: 28),
        _buildEvolutionSection(data, currencyFmt, anchorDate: anchorDate),
        ..._buildSalesDetailSections(orders, currencyFmt, period: period),
        ..._buildTopProductsSections(topProducts, topProductsProfit, currencyFmt),
        pw.SizedBox(height: 24),
        _buildFooter(now, DateFormat('dd/MM/yyyy'), DateFormat('HH:mm')),
      ],
    ),
  );

  return doc.save();
}
