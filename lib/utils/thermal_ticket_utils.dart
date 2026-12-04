import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import '../models/order.dart';
import 'thermal_platform.dart';

enum TicketWidth { mm58, mm80 }

enum InvoiceType {
  ticket58,
  ticket80,
  factureA4,
}

extension InvoiceTypeLabel on InvoiceType {
  String get label {
    switch (this) {
      case InvoiceType.ticket58:
        return 'Ticket 58mm';
      case InvoiceType.ticket80:
        return 'Ticket 80mm';
      case InvoiceType.factureA4:
        return 'Facture A5';
    }
  }

  String get icon {
    switch (this) {
      case InvoiceType.ticket58:
        return 'receipt';
      case InvoiceType.ticket80:
        return 'receipt';
      case InvoiceType.factureA4:
        return 'description';
    }
  }
}

class ThermalTicketUtils {
  static const String defaultComment = 'Merci pour votre confiance';

  static Future<bool> isBluetoothEnabled() => thermalBtIsEnabled();
  static Future<bool> requestPermission() => thermalBtRequestPermission();
  static Future<List<ThermalBtDevice>> getPairedDevices() => thermalBtGetPairedDevices();
  static Future<bool> connect(String macAddress) => thermalBtConnect(macAddress);
  static Future<bool> disconnect() => thermalBtDisconnect();
  static Future<bool> get isConnected => thermalBtGetConnectionStatus();

  static Future<bool> _sendBytesWithReconnect(
    List<int> bytes, {
    String? macAddress,
  }) async {
    var connected = await thermalBtGetConnectionStatus();
    if (!connected &&
        ((macAddress != null && macAddress.isNotEmpty) || kIsWeb)) {
      connected = await thermalBtConnect(macAddress ?? '');
      if (connected) {
        await Future.delayed(const Duration(milliseconds: 300));
      }
    }
    if (!connected) return false;

    final sent = await thermalBtWriteBytes(bytes);
    if (sent) return true;

    if ((macAddress != null && macAddress.isNotEmpty) || kIsWeb) {
      await thermalBtDisconnect();
      await Future.delayed(const Duration(milliseconds: 300));
      final reconnected = await thermalBtConnect(macAddress ?? '');
      if (reconnected) {
        await Future.delayed(const Duration(milliseconds: 300));
        return await thermalBtWriteBytes(bytes);
      }
    }
    return false;
  }

  static Future<bool> printThermalTicket(
    Order order,
    String companyName, {
    TicketWidth width = TicketWidth.mm80,
    String? comment,
    String? macAddress,
  }) async {
    try {
      final bytes = _buildEscPosTicket(
        order,
        companyName,
        width: width,
        comment: comment,
      );
      return await _sendBytesWithReconnect(bytes, macAddress: macAddress);
    } catch (_) {
      return false;
    }
  }

  static String _formatQty(double q) {
    return q == q.roundToDouble() ? q.toStringAsFixed(0) : q.toStringAsFixed(2);
  }

  static String _resolveComment(String? comment) {
    final trimmed = comment?.trim() ?? '';
    return trimmed.isEmpty ? defaultComment : trimmed;
  }

  static List<int> _buildEscPosTicket(
    Order order,
    String companyName, {
    TicketWidth width = TicketWidth.mm80,
    String? comment,
  }) {
    final bytes = <int>[];
    final int paperWidth = width == TicketWidth.mm80 ? 48 : 32;
    final currencyFmt = NumberFormat.currency(locale: 'fr', symbol: 'FCFA', decimalDigits: 0);
    final dateFmt = DateFormat('dd/MM/yyyy HH:mm');
    final footerComment = _resolveComment(comment);

    // Initialisation imprimante + sélection code page CP850 (Europe de l'Ouest)
    bytes.addAll([0x1B, 0x40]); // ESC @ - reset
    bytes.addAll([0x1B, 0x74, 0x05]); // ESC t 5 - code page CP850
    bytes.addAll([0x1B, 0x61, 0x01]); // Center
    bytes.addAll(_textToBytes(companyName, bold: true, width: 2, height: 2));
    bytes.addAll(_textToBytes('--- FACTURE ---'));
    bytes.addAll([0x0D, 0x0A]);
    bytes.addAll([0x1B, 0x61, 0x00]); // Left

    bytes.addAll(_textToBytes('No: ${order.orderNumber}'));
    bytes.addAll(_textToBytes('Date: ${dateFmt.format(order.createdAt ?? DateTime.now())}'));
    if (order.customerName != null && order.customerName!.isNotEmpty) {
      bytes.addAll(_textToBytes('Client: ${order.customerName}'));
    }
    if (order.sellerName != null && order.sellerName!.isNotEmpty) {
      bytes.addAll(_textToBytes('Vendeur: ${order.sellerName}'));
    }
    bytes.addAll(_textToBytes(_separatorLine(paperWidth)));

    for (final item in order.items) {
      final qtyStr = 'x${_formatQty(item.quantity)}';
      final modeSuffix = item.sellByPackage ? ' (Balle)' : '';
      final rawName = '${item.productName}$modeSuffix';
      final unitStr = _stripAccents(currencyFmt.format(item.unitPrice));
      final totalStr = _stripAccents(currencyFmt.format(item.totalPrice));
      bytes.addAll(_textToBytes(_twoColumns(rawName, qtyStr, paperWidth)));
      bytes.addAll(_textToBytes(_twoColumns('  P.U.: $unitStr', totalStr, paperWidth)));
    }

    bytes.addAll(_textToBytes(_separatorLine(paperWidth)));
    final totalQty = order.items.fold(0.0, (s, i) => s + i.quantity);
    bytes.addAll(_textToBytes(_twoColumns('Total articles:', _formatQty(totalQty), paperWidth)));
    if (order.discount > 0) {
      bytes.addAll(_textToBytes(_twoColumns('Sous-total:', _stripAccents(currencyFmt.format(order.subtotal)), paperWidth)));
      bytes.addAll(_textToBytes(_twoColumns('Remise:', '-${_stripAccents(currencyFmt.format(order.discount))}', paperWidth)));
    }
    bytes.addAll(_textToBytes(_twoColumns('TOTAL:', _stripAccents(currencyFmt.format(order.total)), paperWidth), bold: true));
    bytes.addAll(_textToBytes(_twoColumns('Paye:', _stripAccents(currencyFmt.format(order.amountPaid)), paperWidth)));
    if (order.amountDue > 0) {
      bytes.addAll(_textToBytes(_twoColumns('Reste a payer:', _stripAccents(currencyFmt.format(order.amountDue)), paperWidth), bold: true));
    }
    bytes.addAll([0x0D, 0x0A]);

    bytes.addAll([0x1B, 0x61, 0x01]);
    for (final line in footerComment.split('\n')) {
      if (line.trim().isNotEmpty) {
        bytes.addAll(_textToBytes(line.trim()));
      }
    }
    bytes.addAll([0x0D, 0x0A, 0x0D, 0x0A, 0x0D, 0x0A, 0x0D, 0x0A]);
    bytes.addAll([0x1B, 0x61, 0x00]);

    return bytes;
  }

  static String _twoColumns(String left, String right, int width) {
    final l = _stripAccents(left);
    final r = _stripAccents(right);
    if (r.length >= width) return r.substring(0, width);
    final maxLeft = width - r.length - 1;
    final cleanLeft = l.length > maxLeft ? l.substring(0, maxLeft) : l;
    final spaces = width - cleanLeft.length - r.length;
    return '$cleanLeft${' ' * spaces}$r';
  }

  static String _separatorLine(int width) => '-' * width;

  static List<int> _textToBytes(String text, {bool bold = false, int width = 1, int height = 1}) {
    final bytes = <int>[];
    if (bold) bytes.addAll([0x1B, 0x45, 0x01]);
    if (width > 1 || height > 1) {
      bytes.addAll([0x1D, 0x21, ((height - 1) << 4) | (width - 1)]);
    }
    final safe = _stripAccents(text);
    bytes.addAll(latin1.encode(safe));
    bytes.addAll([0x0D, 0x0A]); // CR LF (compatible avec la plupart des imprimantes)
    if (bold) bytes.addAll([0x1B, 0x45, 0x00]);
    if (width > 1 || height > 1) {
      bytes.addAll([0x1D, 0x21, 0x00]);
    }
    return bytes;
  }

  /// Remplace les caractères accentués, espaces insécables (U+202F, U+00A0)
  /// et caractères spéciaux par leur équivalent ASCII 7 bits (0x20..0x7E)
  /// afin que `latin1.encode` n'échoue jamais et que l'imprimante thermique
  /// n'affiche aucun caractère illisible.
  static String _stripAccents(String input) {
    const from = 'àáâãäåèéêëìíîïòóôõöùúûüýÿçñÀÁÂÃÄÅÈÉÊËÌÍÎÏÒÓÔÕÖÙÚÛÜÝŸÇÑ';
    const to =   'aaaaaaeeeeiiiiooooouuuuyycnAAAAAAEEEEIIIIOOOOOUUUUYYCN';
    final buf = StringBuffer();
    for (final rune in input.runes) {
      if (rune == 0x00A0 ||
          rune == 0x202F ||
          rune == 0x2007 ||
          rune == 0x2009 ||
          rune == 0x200A ||
          rune == 0x09) {
        buf.write(' ');
        continue;
      }
      if (rune == 0x0153) {
        buf.write('oe');
        continue;
      }
      if (rune == 0x0152) {
        buf.write('OE');
        continue;
      }
      if (rune == 0x00E6) {
        buf.write('ae');
        continue;
      }
      if (rune == 0x00C6) {
        buf.write('AE');
        continue;
      }
      if (rune == 0x2018 || rune == 0x2019 || rune == 0x2039 || rune == 0x203A) {
        buf.write("'");
        continue;
      }
      if (rune == 0x201C || rune == 0x201D || rune == 0x00AB || rune == 0x00BB) {
        buf.write('"');
        continue;
      }
      if (rune == 0x2013 || rune == 0x2014 || rune == 0x2212) {
        buf.write('-');
        continue;
      }
      if (rune == 0x2026) {
        buf.write('...');
        continue;
      }
      if (rune == 0x20AC) {
        buf.write('EUR');
        continue;
      }
      if (rune == 0x00B0 || rune == 0x00BA) {
        buf.write('o');
        continue;
      }
      final ch = String.fromCharCode(rune);
      final idx = from.indexOf(ch);
      if (idx >= 0 && idx < to.length) {
        buf.write(to[idx]);
      } else if (rune >= 0x20 && rune <= 0x7E) {
        buf.write(ch);
      } else {
        buf.write(' ');
      }
    }
    return buf.toString();
  }

  static Future<Uint8List> generateTicketPdf(
    Order order,
    String companyName, {
    TicketWidth width = TicketWidth.mm80,
    String? comment,
  }) async {
    final currencyFmt = NumberFormat.currency(locale: 'fr', symbol: 'FCFA', decimalDigits: 0);
    final dateFmt = DateFormat('dd/MM/yyyy HH:mm');
    final footerComment = _resolveComment(comment);
    final totalQty = order.items.fold(0.0, (s, i) => s + i.quantity);
    final doc = pw.Document();

    final pdfWidth = width == TicketWidth.mm80
        ? PdfPageFormat(80 * PdfPageFormat.mm, 297 * PdfPageFormat.mm, marginTop: 0, marginBottom: 0, marginLeft: 0, marginRight: 0)
        : PdfPageFormat(58 * PdfPageFormat.mm, 297 * PdfPageFormat.mm, marginTop: 0, marginBottom: 0, marginLeft: 0, marginRight: 0);

    doc.addPage(
      pw.MultiPage(
        pageFormat: pdfWidth,
        margin: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        build: (ctx) => [
          pw.Center(
            child: pw.Text(
              companyName,
              style: pw.TextStyle(
                fontSize: width == TicketWidth.mm80 ? 14 : 11,
                fontWeight: pw.FontWeight.bold,
              ),
              textAlign: pw.TextAlign.center,
            ),
          ),
          pw.Center(
            child: pw.Text(
              '--- FACTURE ---',
              style: pw.TextStyle(
                fontSize: width == TicketWidth.mm80 ? 10 : 8,
                color: PdfColors.grey600,
              ),
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Divider(height: 1),
          pw.SizedBox(height: 4),
          _ticketRow('N°', order.orderNumber, width),
          _ticketRow('Date', dateFmt.format(order.createdAt ?? DateTime.now()), width),
          if (order.customerName != null && order.customerName!.isNotEmpty)
            _ticketRow('Client', order.customerName!, width),
          if (order.sellerName != null && order.sellerName!.isNotEmpty)
            _ticketRow('Vendeur', order.sellerName!, width),
          pw.SizedBox(height: 4),
          pw.Divider(height: 1),
          pw.SizedBox(height: 4),
          ...order.items.map((item) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                '${item.productName}${item.sellByPackage ? ' (Balle)' : ''} x${_formatQty(item.quantity)}',
                style: pw.TextStyle(fontSize: width == TicketWidth.mm80 ? 9 : 7),
                maxLines: 2,
              ),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.end,
                children: [
                  pw.Text(
                    'P.U.: ${currencyFmt.format(item.unitPrice)}',
                    style: pw.TextStyle(fontSize: width == TicketWidth.mm80 ? 8 : 6, color: PdfColors.grey600),
                  ),
                  pw.SizedBox(width: 8),
                  pw.Text(
                    currencyFmt.format(item.totalPrice),
                    style: pw.TextStyle(
                      fontSize: width == TicketWidth.mm80 ? 9 : 7,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 3),
            ],
          )),
          pw.Divider(height: 1),
          pw.SizedBox(height: 4),
          _ticketRow('Total articles', _formatQty(totalQty), width),
          if (order.discount > 0) ...[
            _ticketRow('Sous-total', currencyFmt.format(order.subtotal), width),
            _ticketRow('Remise', '-${currencyFmt.format(order.discount)}', width),
          ],
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'TOTAL',
                style: pw.TextStyle(
                  fontSize: width == TicketWidth.mm80 ? 12 : 10,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                currencyFmt.format(order.total),
                style: pw.TextStyle(
                  fontSize: width == TicketWidth.mm80 ? 12 : 10,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 4),
          _ticketRow('Payé', currencyFmt.format(order.amountPaid), width),
          if (order.amountDue > 0)
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'Reste à payer',
                  style: pw.TextStyle(
                    fontSize: width == TicketWidth.mm80 ? 9 : 7,
                    color: PdfColors.red,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  currencyFmt.format(order.amountDue),
                  style: pw.TextStyle(
                    fontSize: width == TicketWidth.mm80 ? 9 : 7,
                    color: PdfColors.red,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          pw.SizedBox(height: 8),
          pw.Divider(height: 1),
          pw.SizedBox(height: 6),
          pw.Center(
            child: pw.Text(
              footerComment,
              style: pw.TextStyle(
                fontSize: width == TicketWidth.mm80 ? 9 : 7,
                color: PdfColors.grey700,
              ),
              textAlign: pw.TextAlign.center,
            ),
          ),
          pw.SizedBox(height: 10),
        ],
      ),
    );

    return doc.save();
  }

  static pw.Widget _ticketRow(String label, String value, TicketWidth width) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(
            fontSize: width == TicketWidth.mm80 ? 9 : 7,
            color: PdfColors.grey600,
          ),
        ),
        pw.Text(
          value,
          style: pw.TextStyle(
            fontSize: width == TicketWidth.mm80 ? 9 : 7,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
      ],
    );
  }

  static Future<void> printTicketPdf(
    Order order,
    String companyName, {
    TicketWidth width = TicketWidth.mm80,
    String? comment,
  }) async {
    final bytes = await generateTicketPdf(order, companyName, width: width, comment: comment);
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => bytes,
    );
  }

  static Future<void> shareTicket(
    Order order,
    String companyName, {
    TicketWidth width = TicketWidth.mm80,
    String? comment,
  }) async {
    final bytes = await generateTicketPdf(order, companyName, width: width, comment: comment);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'application/pdf', name: 'ticket_${order.orderNumber}.pdf')],
        subject: 'Ticket ${order.orderNumber}',
      ),
    );
  }

  static Future<bool> printThermalDeliveryNote(
    Order order,
    String companyName, {
    TicketWidth width = TicketWidth.mm80,
    String? comment,
    String? macAddress,
  }) async {
    try {
      final bytes = _buildEscPosDeliveryNote(
        order,
        companyName,
        width: width,
        comment: comment,
      );
      return await _sendBytesWithReconnect(bytes, macAddress: macAddress);
    } catch (_) {
      return false;
    }
  }

  static List<int> _buildEscPosDeliveryNote(
    Order order,
    String companyName, {
    TicketWidth width = TicketWidth.mm80,
    String? comment,
  }) {
    final bytes = <int>[];
    final int paperWidth = width == TicketWidth.mm80 ? 48 : 32;
    final dateFmt = DateFormat('dd/MM/yyyy HH:mm');
    final footerComment = _resolveComment(comment);

    bytes.addAll([0x1B, 0x40]); // ESC @ reset
    bytes.addAll([0x1B, 0x74, 0x05]); // ESC t 5 - CP850
    bytes.addAll([0x1B, 0x61, 0x01]); // Center
    bytes.addAll(_textToBytes(companyName, bold: true, width: 2, height: 2));
    bytes.addAll(_textToBytes('--- BON DE LIVRAISON ---'));
    bytes.addAll([0x0D, 0x0A]);
    bytes.addAll([0x1B, 0x61, 0x00]); // Left

    bytes.addAll(_textToBytes('No: ${order.orderNumber}'));
    bytes.addAll(_textToBytes('Date: ${dateFmt.format(order.createdAt ?? DateTime.now())}'));
    if (order.customerName != null && order.customerName!.isNotEmpty) {
      bytes.addAll(_textToBytes('Client: ${order.customerName}'));
    }
    if (order.sellerName != null && order.sellerName!.isNotEmpty) {
      bytes.addAll(_textToBytes('Vendeur: ${order.sellerName}'));
    }
    bytes.addAll(_textToBytes(_separatorLine(paperWidth)));

    for (final item in order.items) {
      final qtyStr = 'x${_formatQty(item.quantity)}';
      final modeSuffix = item.sellByPackage ? ' (Balle)' : '';
      final rawName = '${item.productName}$modeSuffix';
      bytes.addAll(_textToBytes(_twoColumns(rawName, qtyStr, paperWidth)));
    }

    bytes.addAll(_textToBytes(_separatorLine(paperWidth)));
    final totalQty = order.items.fold(0.0, (s, i) => s + i.quantity);
    bytes.addAll(_textToBytes(_twoColumns('Total articles:', _formatQty(totalQty), paperWidth), bold: true));
    bytes.addAll([0x0D, 0x0A]);

    bytes.addAll([0x1B, 0x61, 0x01]);
    for (final line in footerComment.split('\n')) {
      if (line.trim().isNotEmpty) {
        bytes.addAll(_textToBytes(line.trim()));
      }
    }
    bytes.addAll([0x0D, 0x0A, 0x0D, 0x0A, 0x0D, 0x0A, 0x0D, 0x0A]);
    bytes.addAll([0x1B, 0x61, 0x00]);

    return bytes;
  }

  static Future<Uint8List> generateDeliveryNotePdf(
    Order order,
    String companyName, {
    TicketWidth width = TicketWidth.mm80,
    String? comment,
  }) async {
    final dateFmt = DateFormat('dd/MM/yyyy HH:mm');
    final footerComment = _resolveComment(comment);
    final totalQty = order.items.fold(0.0, (s, i) => s + i.quantity);
    final doc = pw.Document();

    final pdfWidth = width == TicketWidth.mm80
        ? PdfPageFormat(80 * PdfPageFormat.mm, 297 * PdfPageFormat.mm, marginTop: 0, marginBottom: 0, marginLeft: 0, marginRight: 0)
        : PdfPageFormat(58 * PdfPageFormat.mm, 297 * PdfPageFormat.mm, marginTop: 0, marginBottom: 0, marginLeft: 0, marginRight: 0);

    doc.addPage(
      pw.MultiPage(
        pageFormat: pdfWidth,
        margin: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        build: (ctx) => [
          pw.Center(
            child: pw.Text(
              companyName,
              style: pw.TextStyle(
                fontSize: width == TicketWidth.mm80 ? 14 : 11,
                fontWeight: pw.FontWeight.bold,
              ),
              textAlign: pw.TextAlign.center,
            ),
          ),
          pw.Center(
            child: pw.Text(
              'BON DE LIVRAISON',
              style: pw.TextStyle(
                fontSize: width == TicketWidth.mm80 ? 10 : 8,
                color: PdfColors.grey600,
              ),
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Divider(height: 1),
          pw.SizedBox(height: 4),
          _ticketRow('N°', order.orderNumber, width),
          _ticketRow('Date', dateFmt.format(order.createdAt ?? DateTime.now()), width),
          if (order.customerName != null && order.customerName!.isNotEmpty)
            _ticketRow('Client', order.customerName!, width),
          if (order.sellerName != null && order.sellerName!.isNotEmpty)
            _ticketRow('Vendeur', order.sellerName!, width),
          pw.SizedBox(height: 4),
          pw.Divider(height: 1),
          pw.SizedBox(height: 4),
          ...order.items.map((item) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                '${item.productName}${item.sellByPackage ? ' (Balle)' : ''} x${_formatQty(item.quantity)}',
                style: pw.TextStyle(fontSize: width == TicketWidth.mm80 ? 9 : 7),
                maxLines: 2,
              ),
              pw.SizedBox(height: 3),
            ],
          )),
          pw.Divider(height: 1),
          pw.SizedBox(height: 4),
          _ticketRow('Total articles', _formatQty(totalQty), width),
          pw.SizedBox(height: 4),
          pw.SizedBox(height: 10),
          pw.Divider(height: 1),
          pw.SizedBox(height: 6),
          pw.Center(
            child: pw.Text(
              footerComment,
              style: pw.TextStyle(
                fontSize: width == TicketWidth.mm80 ? 9 : 7,
                color: PdfColors.grey700,
              ),
              textAlign: pw.TextAlign.center,
            ),
          ),
          pw.SizedBox(height: 10),
        ],
      ),
    );

    return doc.save();
  }

  static Future<void> printDeliveryNotePdf(
    Order order,
    String companyName, {
    TicketWidth width = TicketWidth.mm80,
    String? comment,
  }) async {
    final bytes = await generateDeliveryNotePdf(order, companyName, width: width, comment: comment);
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => bytes,
    );
  }

  static Future<void> shareDeliveryNote(
    Order order,
    String companyName, {
    TicketWidth width = TicketWidth.mm80,
    String? comment,
  }) async {
    final bytes = await generateDeliveryNotePdf(order, companyName, width: width, comment: comment);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'application/pdf', name: 'bon_livraison_${order.orderNumber}.pdf')],
        subject: 'Bon de livraison ${order.orderNumber}',
      ),
    );
  }
}
