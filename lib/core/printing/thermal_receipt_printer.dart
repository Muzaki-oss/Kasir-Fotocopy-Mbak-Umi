import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../app/theme/app_theme.dart';

enum ThermalPaperSize {
  mm58('58 mm', 'Printer mini / portable', PdfPageFormat.roll57),
  mm80('80 mm', 'Printer kasir standar', PdfPageFormat.roll80);

  const ThermalPaperSize(this.label, this.description, this.format);

  final String label;
  final String description;
  final PdfPageFormat format;
}

class ThermalReceiptItem {
  const ThermalReceiptItem({
    required this.name,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
  });

  final String name;
  final int quantity;
  final int unitPrice;
  final int lineTotal;
}

class ThermalReceiptData {
  const ThermalReceiptData({
    required this.number,
    required this.createdAt,
    required this.cashierName,
    required this.paymentMethod,
    required this.subtotal,
    required this.total,
    required this.paid,
    required this.change,
    required this.items,
  });

  final String number;
  final DateTime createdAt;
  final String cashierName;
  final String paymentMethod;
  final int subtotal;
  final int total;
  final int paid;
  final int change;
  final List<ThermalReceiptItem> items;
}

class ThermalReceiptPrinter {
  ThermalReceiptPrinter._();

  static Future<Uint8List> buildPdf(
    ThermalReceiptData data, {
    ThermalPaperSize paperSize = ThermalPaperSize.mm58,
  }) async {
    final doc = pw.Document();
    final money = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );
    final dateText = DateFormat(
      'dd/MM/yyyy HH:mm',
      'id_ID',
    ).format(data.createdAt);

    final is58 = paperSize == ThermalPaperSize.mm58;
    final titleSize = is58 ? 11.0 : 13.0;
    final bodySize = is58 ? 8.0 : 9.5;
    final smallSize = is58 ? 7.0 : 8.5;

    final pageFormat = paperSize.format.copyWith(
      marginLeft: 4 * PdfPageFormat.mm,
      marginRight: 4 * PdfPageFormat.mm,
      marginTop: 4 * PdfPageFormat.mm,
      marginBottom: 6 * PdfPageFormat.mm,
    );

    pw.Widget dashedDivider() => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Text(
        '-' * (is58 ? 32 : 44),
        maxLines: 1,
        style: pw.TextStyle(fontSize: smallSize, color: PdfColors.grey700),
      ),
    );

    pw.Widget rowLine(String left, String right, {bool bold = false}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Expanded(
                child: pw.Text(
                  left,
                  style: pw.TextStyle(
                    fontSize: bodySize,
                    fontWeight: bold
                        ? pw.FontWeight.bold
                        : pw.FontWeight.normal,
                  ),
                ),
              ),
              pw.SizedBox(width: 6),
              pw.Text(
                right,
                style: pw.TextStyle(
                  fontSize: bodySize,
                  fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
                ),
              ),
            ],
          ),
        );

    doc.addPage(
      pw.Page(
        pageFormat: pageFormat,
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Text(
              'FOTOCOPY MBAK UMI',
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                fontSize: titleSize,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 2),
            pw.Text(
              'Fotocopy, Print & Alat Tulis Kantor',
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(fontSize: smallSize),
            ),
            dashedDivider(),
            rowLine('No', data.number),
            rowLine('Tanggal', dateText),
            rowLine('Kasir', data.cashierName),
            dashedDivider(),
            for (final item in data.items) ...[
              pw.Text(
                item.name,
                style: pw.TextStyle(
                  fontSize: bodySize,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              rowLine(
                '${item.quantity} x ${money.format(item.unitPrice)}',
                money.format(item.lineTotal),
              ),
              pw.SizedBox(height: 2),
            ],
            dashedDivider(),
            rowLine('TOTAL', money.format(data.total), bold: true),
            rowLine('Bayar (${data.paymentMethod})', money.format(data.paid)),
            rowLine('Kembalian', money.format(data.change), bold: true),
            dashedDivider(),
            pw.SizedBox(height: 3),
            pw.Text(
              'Terima kasih atas kunjungan Anda!',
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                fontSize: smallSize,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.Text(
              'Barang yang sudah dibeli tidak dapat ditukar.',
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(fontSize: smallSize - 0.5),
            ),
          ],
        ),
      ),
    );

    return doc.save();
  }

  static Future<void> printReceipt(
    ThermalReceiptData data, {
    ThermalPaperSize paperSize = ThermalPaperSize.mm58,
  }) async {
    await Printing.layoutPdf(
      name: 'Struk-${data.number}',
      format: paperSize.format,
      onLayout: (_) => buildPdf(data, paperSize: paperSize),
    );
  }

  static Future<void> shareReceipt(
    ThermalReceiptData data, {
    ThermalPaperSize paperSize = ThermalPaperSize.mm58,
  }) async {
    final bytes = await buildPdf(data, paperSize: paperSize);
    await Printing.sharePdf(bytes: bytes, filename: 'Struk-${data.number}.pdf');
  }

  static Future<void> showPrintDialog(
    BuildContext context,
    ThermalReceiptData data,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => _ThermalPrintSheet(data: data),
    );
  }
}

class _ThermalPrintSheet extends StatefulWidget {
  const _ThermalPrintSheet({required this.data});

  final ThermalReceiptData data;

  @override
  State<_ThermalPrintSheet> createState() => _ThermalPrintSheetState();
}

class _ThermalPrintSheetState extends State<_ThermalPrintSheet> {
  ThermalPaperSize _paperSize = ThermalPaperSize.mm58;
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal mencetak struk: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE6F0FA),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.print_rounded,
                    color: AppTheme.brandBlue,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Cetak Struk Thermal',
                        style: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.ink,
                        ),
                      ),
                      Text(
                        widget.data.number,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Pilih Ukuran Kertas Thermal',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: AppTheme.ink,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                for (final size in ThermalPaperSize.values) ...[
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => setState(() => _paperSize = size),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _paperSize == size
                              ? const Color(0xFFE6F0FA)
                              : AppTheme.softFill,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _paperSize == size
                                ? AppTheme.brandBlue
                                : AppTheme.cardBorder,
                            width: _paperSize == size ? 1.8 : 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              size.label,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                                color: _paperSize == size
                                    ? AppTheme.brandBlue
                                    : AppTheme.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              size.description,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppTheme.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (size == ThermalPaperSize.mm58) const SizedBox(width: 10),
                ],
              ],
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => _run(
                      () => ThermalReceiptPrinter.printReceipt(
                        widget.data,
                        paperSize: _paperSize,
                      ),
                    ),
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.print_rounded, size: 19),
              label: Text(
                _busy ? 'Menyiapkan struk...' : 'Cetak Struk Thermal',
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => _run(
                      () => ThermalReceiptPrinter.shareReceipt(
                        widget.data,
                        paperSize: _paperSize,
                      ),
                    ),
              icon: const Icon(Icons.share_outlined, size: 18),
              label: const Text('Bagikan PDF / Kirim ke Aplikasi Printer'),
            ),
          ],
        ),
      ),
    );
  }
}
