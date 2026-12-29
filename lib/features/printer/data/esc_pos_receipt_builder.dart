import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';

import '../domain/thermal_printer_models.dart';

/// Pure-Dart ESC/POS thermal receipt command generator for 58mm (32 cols)
/// and 80mm (48 cols) printers.
class EscPosReceiptBuilder {
  EscPosReceiptBuilder._();

  static const _esc = 0x1B;
  static const _gs = 0x1D;

  // Standard ESC/POS command sequences
  static const List<int> _cmdInit = [_esc, 0x40]; // ESC @
  static const List<int> _cmdAlignLeft = [_esc, 0x61, 0x00]; // ESC a 0
  static const List<int> _cmdAlignCenter = [_esc, 0x61, 0x01]; // ESC a 1
  static const List<int> _cmdBoldOn = [_esc, 0x45, 0x01]; // ESC E 1
  static const List<int> _cmdBoldOff = [_esc, 0x45, 0x00]; // ESC E 0
  static const List<int> _cmdTextNormal = [_gs, 0x21, 0x00]; // GS ! 0
  static const List<int> _cmdTextTall = [_gs, 0x21, 0x01]; // GS ! 1 (2x height)
  static const List<int> _cmdCutPartial = [_gs, 0x56, 0x42, 0x00]; // GS V B 0
  static const List<int> _cmdDrawerPulse = [
    _esc,
    0x70,
    0x00,
    0x19,
    0xFA,
  ]; // ESC p 0 25 250

  static Uint8List buildReceiptBytes(
    ThermalReceiptData data, {
    required ThermalPrinterSettings settings,
  }) {
    final cols = settings.paperSize.columns;
    final money = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );
    final dateText = DateFormat(
      'dd/MM/yyyy HH:mm',
      'id_ID',
    ).format(data.createdAt);

    final buf = BytesBuilder();

    void writeLine(String text) {
      buf.add(_encodeAsciiSafe(text));
      buf.addByte(0x0A);
    }

    void writeWrapped(String text) {
      for (final line in _wrapText(text, cols)) {
        writeLine(line);
      }
    }

    void writeLeftRight(String left, String right) {
      writeLine(formatLeftRight(left, right, cols));
    }

    buf.add(_cmdInit);

    // Optional cash drawer kick before/at receipt start
    if (settings.openCashDrawer) {
      buf.add(_cmdDrawerPulse);
    }

    // Store Header
    buf.add(_cmdAlignCenter);
    buf.add(_cmdBoldOn);
    buf.add(_cmdTextTall);
    writeWrapped(
      settings.storeName.trim().isEmpty
          ? 'FOTOCOPY MBAK UMI'
          : settings.storeName.trim(),
    );
    buf.add(_cmdTextNormal);
    buf.add(_cmdBoldOff);

    if (settings.storeSubtitle.trim().isNotEmpty) {
      writeWrapped(settings.storeSubtitle.trim());
    }
    if (settings.storeAddress.trim().isNotEmpty) {
      writeWrapped(settings.storeAddress.trim());
    }

    buf.add(_cmdAlignLeft);
    writeLine('-' * cols);
    writeLeftRight('No', data.number);
    writeLeftRight('Tanggal', dateText);
    writeLeftRight('Kasir', data.cashierName);
    writeLine('-' * cols);

    // Items
    for (final item in data.items) {
      buf.add(_cmdBoldOn);
      writeWrapped(item.name);
      buf.add(_cmdBoldOff);
      writeLeftRight(
        '${item.quantity} x ${money.format(item.unitPrice)}',
        money.format(item.lineTotal),
      );
    }

    writeLine('-' * cols);

    // Totals
    buf.add(_cmdBoldOn);
    writeLeftRight('TOTAL', money.format(data.total));
    buf.add(_cmdBoldOff);
    writeLeftRight('Bayar (${data.paymentMethod})', money.format(data.paid));
    buf.add(_cmdBoldOn);
    writeLeftRight('Kembalian', money.format(data.change));
    buf.add(_cmdBoldOff);

    writeLine('-' * cols);

    // Footer
    buf.add(_cmdAlignCenter);
    if (settings.footerNote.trim().isNotEmpty) {
      writeWrapped(settings.footerNote.trim());
    }
    writeWrapped('Barang yang sudah dibeli tidak dapat ditukar.');

    // Feed lines so receipt clears tear bar
    buf.add(const [0x0A, 0x0A, 0x0A]);
    if (settings.autoCut) {
      buf.add(_cmdCutPartial);
    }
    buf.add(_cmdAlignLeft);

    return buf.toBytes();
  }

  static Uint8List buildTestPrintBytes(ThermalPrinterSettings settings) {
    final sample = ThermalReceiptData(
      number: 'TEST-PRINT-001',
      createdAt: DateTime.now(),
      cashierName: 'Pemilik',
      paymentMethod: 'Tunai',
      subtotal: 15000,
      total: 15000,
      paid: 20000,
      change: 5000,
      items: const [
        ThermalReceiptItem(
          name: 'Fotocopy A4 B/W',
          quantity: 30,
          unitPrice: 300,
          lineTotal: 9000,
        ),
        ThermalReceiptItem(
          name: 'Jilid Lakban',
          quantity: 1,
          unitPrice: 6000,
          lineTotal: 6000,
        ),
      ],
    );
    return buildReceiptBytes(sample, settings: settings);
  }

  /// Formats a human-readable plain text preview matching the exact thermal
  /// column width (32 or 48 chars).
  static String buildTextPreview(
    ThermalReceiptData data, {
    required ThermalPrinterSettings settings,
  }) {
    final cols = settings.paperSize.columns;
    final money = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );
    final dateText = DateFormat(
      'dd/MM/yyyy HH:mm',
      'id_ID',
    ).format(data.createdAt);
    final lines = <String>[
      for (final l in _wrapText(
        settings.storeName.trim().isEmpty
            ? 'FOTOCOPY MBAK UMI'
            : settings.storeName.trim(),
        cols,
      ))
        _centerText(l, cols),
      if (settings.storeSubtitle.trim().isNotEmpty)
        for (final l in _wrapText(settings.storeSubtitle.trim(), cols))
          _centerText(l, cols),
      if (settings.storeAddress.trim().isNotEmpty)
        for (final l in _wrapText(settings.storeAddress.trim(), cols))
          _centerText(l, cols),
      '-' * cols,
      formatLeftRight('No', data.number, cols),
      formatLeftRight('Tanggal', dateText, cols),
      formatLeftRight('Kasir', data.cashierName, cols),
      '-' * cols,
      for (final item in data.items) ...[
        ..._wrapText(item.name, cols),
        formatLeftRight(
          '${item.quantity} x ${money.format(item.unitPrice)}',
          money.format(item.lineTotal),
          cols,
        ),
      ],
      '-' * cols,
      formatLeftRight('TOTAL', money.format(data.total), cols),
      formatLeftRight(
        'Bayar (${data.paymentMethod})',
        money.format(data.paid),
        cols,
      ),
      formatLeftRight('Kembalian', money.format(data.change), cols),
      '-' * cols,
      if (settings.footerNote.trim().isNotEmpty)
        for (final l in _wrapText(settings.footerNote.trim(), cols))
          _centerText(l, cols),
      for (final l in _wrapText(
        'Barang yang sudah dibeli tidak dapat ditukar.',
        cols,
      ))
        _centerText(l, cols),
    ];
    return lines.join('\n');
  }

  static String formatLeftRight(String left, String right, int width) {
    final l = _sanitize(left);
    final r = _sanitize(right);
    if (l.length + r.length + 1 <= width) {
      final spaces = width - l.length - r.length;
      return '$l${' ' * spaces}$r';
    }
    final maxLeft = width - r.length - 1;
    if (maxLeft <= 0) {
      return r.length > width ? r.substring(0, width) : r;
    }
    return '${l.substring(0, maxLeft)} $r';
  }

  static List<String> _wrapText(String text, int width) {
    final clean = _sanitize(text).trim();
    if (clean.isEmpty) return const [''];
    final words = clean.split(RegExp(r'\s+'));
    final lines = <String>[];
    var current = '';
    for (final word in words) {
      if (word.length > width) {
        if (current.isNotEmpty) {
          lines.add(current);
          current = '';
        }
        for (var i = 0; i < word.length; i += width) {
          final end = (i + width < word.length) ? i + width : word.length;
          lines.add(word.substring(i, end));
        }
      } else if (current.isEmpty) {
        current = word;
      } else if (current.length + 1 + word.length <= width) {
        current = '$current $word';
      } else {
        lines.add(current);
        current = word;
      }
    }
    if (current.isNotEmpty) lines.add(current);
    return lines;
  }

  static String _centerText(String text, int width) {
    if (text.length >= width) return text;
    final pad = (width - text.length) ~/ 2;
    return '${' ' * pad}$text';
  }

  static String _sanitize(String input) {
    return input
        .replaceAll('×', 'x')
        .replaceAll('•', '-')
        .replaceAll('—', '-')
        .replaceAll('–', '-')
        .replaceAll(RegExp(r'[^\x20-\x7E]'), ' ');
  }

  static List<int> _encodeAsciiSafe(String input) {
    return ascii.encode(_sanitize(input));
  }
}
