p = 'lib/utils/thermal_ticket_utils.dart'
lines = open(p, encoding='utf-8').read().split('\n')
# find start and end of _buildEscPosDeliveryNote
start = None
end = None
for i, line in enumerate(lines):
    if 'static List<int> _buildEscPosDeliveryNote(' in line:
        # find the function start (the line with 'static List<int>')
        start = i
        # walk back to find the preceding blank/annotation? keep from 'static'
    if start is not None and end is None and i > start and line.strip() == 'return bytes;' and i > start + 10:
        # ensure it's the delivery note function's return (check previous lines)
        end = i
        break

# Actually, find by scanning for the function boundaries more robustly:
# Find index of 'static List<int> _buildEscPosDeliveryNote('
func_idx = None
for i, line in enumerate(lines):
    if 'static List<int> _buildEscPosDeliveryNote(' in line:
        func_idx = i
        break
# walk back to include preceding blank line
while func_idx > 0 and lines[func_idx-1].strip() != '':
    func_idx -= 1
# func_idx now at blank line before; start replacement at func_idx+1? We'll replace from the 'static' line.
# Find the actual static line
static_idx = None
for i in range(func_idx, len(lines)):
    if lines[i].strip().startswith('static List<int> _buildEscPosDeliveryNote('):
        static_idx = i
        break

# Find end: next 'static Future<Uint8List> generateDeliveryNotePdf' or end of function
end_idx = None
for i in range(static_idx, len(lines)):
    if 'static Future<Uint8List> generateDeliveryNotePdf' in lines[i]:
        end_idx = i
        break
# end_idx points at generateDeliveryNotePdf; we want to replace up to the blank line before it
while end_idx > 0 and lines[end_idx-1].strip() == '':
    end_idx -= 1
# now end_idx is last non-blank line of the function (the closing brace)
# include it
end_idx += 1

new_func = '''  static List<int> _buildEscPosDeliveryNote(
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
    bytes.add(0x0A);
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
    bytes.add(0x0A);

    for (final item in order.items) {
      final qtyStr = 'x${_formatQty(item.quantity)}';
      final modeSuffix = item.sellByPackage ? ' (Balle)' : '';
      final rawName = '${item.productName}$modeSuffix';
      bytes.addAll(_textToBytes(_twoColumns(rawName, qtyStr, paperWidth)));
    }

    bytes.addAll(_textToBytes(_separatorLine(paperWidth)));
    final totalQty = order.items.fold(0.0, (s, i) => s + i.quantity);
    bytes.addAll(_textToBytes(_twoColumns('Total articles:', _formatQty(totalQty), paperWidth), bold: true));
    bytes.add(0x0A);

    bytes.addAll([0x1B, 0x61, 0x01]);
    for (final line in footerComment.split('\\n')) {
      if (line.trim().isNotEmpty) {
        bytes.addAll(_textToBytes(line.trim()));
      }
    }
    bytes.addAll([0x0A, 0x0A, 0x0A]);
    bytes.addAll([0x1D, 0x56, 0x00]); // Coupe papier
    bytes.addAll([0x1B, 0x61, 0x00]);

    return bytes;
  }

'''

new_lines = lines[:static_idx] + new_func.split('\n') + lines[end_idx:]
open(p, 'w', encoding='utf-8').write('\n'.join(new_lines))
print('done; replaced', end_idx - static_idx, 'lines')
"