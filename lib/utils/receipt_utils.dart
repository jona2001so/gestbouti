import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import '../models/client.dart';

Future<void> printPaymentReceipt(
  Client client,
  double amountPaid,
  double remainingBalance,
  List<Map<String, dynamic>> paidItems,
  String companyName, {
  String? logoBase64,
  String? comment,
}) async {
  final bytes = await generateReceiptPdfBytes(
    client,
    amountPaid,
    remainingBalance,
    paidItems,
    companyName,
    logoBase64: logoBase64,
    comment: comment,
  );
  await Printing.layoutPdf(
    onLayout: (PdfPageFormat format) async => bytes,
  );
}

Future<Uint8List> generateReceiptPdfBytes(
  Client client,
  double amountPaid,
  double remainingBalance,
  List<Map<String, dynamic>> paidItems,
  String companyName, {
  String? logoBase64,
  String? comment,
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
  final footerComment = (comment != null && comment.trim().isNotEmpty)
      ? comment.trim()
      : 'Merci pour votre confiance';

  pw.ImageProvider? logoImage;
  if (logoBase64 != null && logoBase64.isNotEmpty) {
    try {
      final bytes = base64Decode(logoBase64);
      logoImage = pw.MemoryImage(Uint8List.fromList(bytes));
    } catch (_) {}
  }

  final header = _buildHeader(companyName, logoImage, dateFmt, timeFmt, now);
  final clientBox = _buildClientBox(client, amountPaid, currencyFmt);
  final table = _buildTable(paidItems, currencyFmt);
  final statusBox = _buildStatusBox(remainingBalance, currencyFmt);
  final signatures = _buildSignatures();

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.all(24),
      build: (ctx) => [
        header,
        pw.SizedBox(height: 12),
        clientBox,
        pw.SizedBox(height: 16),
        pw.Text(
          'Détails des paiements',
          style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 8),
        table,
        pw.SizedBox(height: 16),
        statusBox,
        pw.SizedBox(height: 30),
        signatures,
        pw.SizedBox(height: 16),
        pw.Text(
          footerComment,
          style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
        ),
      ],
    ),
  );

  return doc.save();
}

Future<void> shareReceipt(
  Client client,
  double amountPaid,
  double remainingBalance,
  List<Map<String, dynamic>> paidItems,
  String companyName, {
  String? logoBase64,
  String? comment,
}) async {
  final bytes = await generateReceiptPdfBytes(
    client, amountPaid, remainingBalance, paidItems, companyName,
    logoBase64: logoBase64,
    comment: comment,
  );
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(bytes, mimeType: 'application/pdf', name: 'recu_paiement.pdf')],
      subject: 'Reçu de paiement',
    ),
  );
}

pw.Widget _buildHeader(
  String companyName,
  pw.ImageProvider? logoImage,
  DateFormat dateFmt,
  DateFormat timeFmt,
  DateTime now,
) {
  return pw.Header(
    level: 0,
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Row(
          children: [
            if (logoImage != null)
              pw.Container(
                width: 40,
                height: 40,
                child: pw.Image(logoImage),
              ),
            if (logoImage != null) pw.SizedBox(width: 8),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  companyName,
                  style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
                ),
                pw.Text(
                  'Reçu de paiement',
                  style: pw.TextStyle(
                    fontSize: 11,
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
            pw.Text(dateFmt.format(now), style: const pw.TextStyle(fontSize: 10)),
            pw.Text(
              timeFmt.format(now),
              style: pw.TextStyle(fontSize: 9, color: PdfColors.grey),
            ),
          ],
        ),
      ],
    ),
  );
}

pw.Widget _buildClientBox(
  Client client,
  double amountPaid,
  NumberFormat currencyFmt,
) {
  return pw.Container(
    padding: const pw.EdgeInsets.all(12),
    decoration: pw.BoxDecoration(
      color: PdfColors.grey100,
      borderRadius: pw.BorderRadius.circular(8),
    ),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('Client', style: pw.TextStyle(fontSize: 9, color: PdfColors.grey)),
            pw.Text(
              client.name,
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
            ),
            if (client.phone != null && client.phone!.isNotEmpty)
              pw.Text(client.phone!, style: const pw.TextStyle(fontSize: 9)),
          ],
        ),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text('Montant reçu', style: pw.TextStyle(fontSize: 9, color: PdfColors.grey)),
            pw.Text(
              currencyFmt.format(amountPaid),
              style: pw.TextStyle(
                fontSize: 16,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.teal,
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

pw.Widget _buildTable(List<Map<String, dynamic>> paidItems, NumberFormat currencyFmt) {
  return pw.TableHelper.fromTextArray(
    headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
    headerDecoration: const pw.BoxDecoration(color: PdfColors.teal),
    headerPadding: const pw.EdgeInsets.all(6),
    cellPadding: const pw.EdgeInsets.all(6),
    cellStyle: const pw.TextStyle(fontSize: 9),
    headers: ['Facture', 'Total', 'Déjà payé', 'Payé ici'],
    data: paidItems.map((item) => [
      (item['orderNumber'] ?? '').toString(),
      currencyFmt.format((item['total'] as num?)?.toDouble() ?? 0),
      currencyFmt.format((item['previousPaid'] as num?)?.toDouble() ?? 0),
      currencyFmt.format((item['paidHere'] as num?)?.toDouble() ?? 0),
    ]).toList(),
  );
}

pw.Widget _buildStatusBox(double remainingBalance, NumberFormat currencyFmt) {
  final isPaid = remainingBalance <= 0;
  return pw.Container(
    padding: const pw.EdgeInsets.all(12),
    decoration: pw.BoxDecoration(
      color: isPaid ? PdfColors.green50 : PdfColors.orange50,
      borderRadius: pw.BorderRadius.circular(8),
      border: pw.Border.all(color: isPaid ? PdfColors.green : PdfColors.orange, width: 0.5),
    ),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('Solde restant', style: pw.TextStyle(fontSize: 9, color: PdfColors.grey)),
            pw.Text(
              currencyFmt.format(remainingBalance),
              style: pw.TextStyle(
                fontSize: 13,
                fontWeight: pw.FontWeight.bold,
                color: isPaid ? PdfColors.green : PdfColors.orange,
              ),
            ),
          ],
        ),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: pw.BoxDecoration(
            color: isPaid ? PdfColors.green : PdfColors.orange,
            borderRadius: pw.BorderRadius.circular(12),
          ),
          child: pw.Text(
            isPaid ? 'TOUT PAYÉ' : 'SOLDE PARTIEL',
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
          ),
        ),
      ],
    ),
  );
}

pw.Widget _buildSignatures() {
  return pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [
      pw.Column(
        children: [
          pw.Container(width: 120, height: 1, color: PdfColors.grey),
          pw.SizedBox(height: 4),
          pw.Text('Signature du client', style: pw.TextStyle(fontSize: 8, color: PdfColors.grey)),
        ],
      ),
      pw.Column(
        children: [
          pw.Container(width: 120, height: 1, color: PdfColors.grey),
          pw.SizedBox(height: 4),
          pw.Text('Cachet de la boutique', style: pw.TextStyle(fontSize: 8, color: PdfColors.grey)),
        ],
      ),
    ],
  );
}
