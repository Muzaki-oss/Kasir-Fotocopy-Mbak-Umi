import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../domain/financial_report.dart';

class FinancialReportPdfGenerator {
  FinancialReportPdfGenerator._();

  static const _navy = PdfColor.fromInt(0xFF0B2545);
  static const _brandBlue = PdfColor.fromInt(0xFF00529C);
  static const _softBlue = PdfColor.fromInt(0xFFE6F0FA);
  static const _zebraBg = PdfColor.fromInt(0xFFF8FAFC);
  static const _border = PdfColor.fromInt(0xFFCBD5E1);
  static const _muted = PdfColor.fromInt(0xFF64748B);
  static const _green = PdfColor.fromInt(0xFF047857);
  static const _red = PdfColor.fromInt(0xFFB91C1C);

  static Future<Uint8List> generate(FinancialReportData report) async {
    final doc = pw.Document(
      title: 'Laporan Keuangan Fotocopy Mbak Umi',
      author: 'Mba Umi POS',
    );
    final money = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );
    final dateTimeFmt = DateFormat('dd/MM/yyyy HH:mm', 'id_ID');
    final generatedText = DateFormat(
      'dd MMM yyyy, HH:mm',
      'id_ID',
    ).format(report.generatedAt);

    pw.Widget sectionTitle(String title) => pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: const pw.BoxDecoration(
        color: _softBlue,
        border: pw.Border(left: pw.BorderSide(color: _brandBlue, width: 3)),
      ),
      child: pw.Text(
        title,
        style: pw.TextStyle(
          fontSize: 10.5,
          fontWeight: pw.FontWeight.bold,
          color: _navy,
        ),
      ),
    );

    pw.Widget kpiBox(
      String label,
      String value,
      String sub,
      PdfColor accent,
    ) => pw.Container(
      padding: const pw.EdgeInsets.all(9),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _border, width: 0.7),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(label, style: const pw.TextStyle(fontSize: 8, color: _muted)),
          pw.SizedBox(height: 3),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 12,
              fontWeight: pw.FontWeight.bold,
              color: accent,
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Text(sub, style: const pw.TextStyle(fontSize: 7.5, color: _muted)),
        ],
      ),
    );

    pw.Widget cellText(
      String text, {
      pw.TextAlign align = pw.TextAlign.left,
      bool bold = false,
      PdfColor? color,
      double fontSize = 8.2,
    }) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(
          fontSize: fontSize,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: color ?? _navy,
        ),
      ),
    );

    final paymentRows = ['Tunai', 'Transfer', 'QRIS'].map((method) {
      final summary =
          report.paymentBreakdown[method] ??
          PaymentMethodSummary(method: method, count: 0, total: 0);
      final pct = report.totalRevenue > 0
          ? (summary.total / report.totalRevenue) * 100
          : 0.0;
      return (method, summary.count, summary.total, pct);
    }).toList();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(26, 26, 26, 28),
        header: (context) => context.pageNumber == 1
            ? pw.SizedBox.shrink()
            : pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 10),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'FOTOCOPY MBAK UMI | LAPORAN KEUANGAN',
                      style: pw.TextStyle(
                        fontSize: 8.5,
                        fontWeight: pw.FontWeight.bold,
                        color: _muted,
                      ),
                    ),
                    pw.Text(
                      report.periodLabel,
                      style: const pw.TextStyle(fontSize: 8.5, color: _muted),
                    ),
                  ],
                ),
              ),
        footer: (context) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 8),
          padding: const pw.EdgeInsets.only(top: 6),
          decoration: const pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: _border, width: 0.6)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Dicetak dari Mbak Umi POS | $generatedText',
                style: const pw.TextStyle(fontSize: 7.5, color: _muted),
              ),
              pw.Text(
                'Halaman ${context.pageNumber} dari ${context.pagesCount}',
                style: const pw.TextStyle(fontSize: 7.5, color: _muted),
              ),
            ],
          ),
        ),
        build: (context) => [
          // Executive Header
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: const pw.BoxDecoration(
              color: _brandBlue,
              borderRadius: pw.BorderRadius.all(pw.Radius.circular(8)),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'FOTOCOPY MBAK UMI',
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 15,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'LAPORAN KEUANGAN & RINCIAN TRANSAKSI',
                        style: const pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'Periode: ${report.periodLabel}',
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      'Status: ${report.statusFilter}  |  Metode: ${report.paymentMethodFilter}',
                      style: const pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 8,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      'Dibuat: $generatedText',
                      style: const pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 7.5,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),

          // Summary KPI Grid
          sectionTitle('RINGKASAN KEUANGAN'),
          pw.SizedBox(height: 8),
          pw.Row(
            children: [
              pw.Expanded(
                child: kpiBox(
                  'TOTAL OMZET',
                  money.format(report.totalRevenue),
                  '${report.completedCount} transaksi selesai',
                  _brandBlue,
                ),
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(
                child: kpiBox(
                  'TOTAL HPP / MODAL',
                  money.format(report.totalCost),
                  '${report.totalItemsSold} item terjual',
                  _navy,
                ),
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(
                child: kpiBox(
                  'LABA BERSIH',
                  money.format(report.totalProfit),
                  'Margin ${report.profitMarginPercent.toStringAsFixed(1)}%',
                  _green,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Row(
            children: [
              pw.Expanded(
                child: kpiBox(
                  'RATA-RATA STRUK',
                  money.format(report.averageSale),
                  'per transaksi selesai',
                  _brandBlue,
                ),
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(
                child: kpiBox(
                  'OMZET JASA',
                  money.format(report.servicesRevenue),
                  'Laba ${money.format(report.servicesProfit)} (${report.servicesItemsSold} qty)',
                  const PdfColor.fromInt(0xFFB45309),
                ),
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(
                child: kpiBox(
                  'OMZET BARANG',
                  money.format(report.goodsRevenue),
                  'Laba ${money.format(report.goodsProfit)} (${report.goodsItemsSold} qty)',
                  _navy,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 14),

          // Breakdown Tables Row
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    sectionTitle('METODE PEMBAYARAN'),
                    pw.SizedBox(height: 6),
                    pw.Table(
                      border: pw.TableBorder.all(color: _border, width: 0.6),
                      columnWidths: const {
                        0: pw.FlexColumnWidth(2.2),
                        1: pw.FlexColumnWidth(1.2),
                        2: pw.FlexColumnWidth(2.4),
                        3: pw.FlexColumnWidth(1.3),
                      },
                      children: [
                        pw.TableRow(
                          decoration: const pw.BoxDecoration(color: _brandBlue),
                          children: [
                            cellText(
                              'Metode',
                              bold: true,
                              color: PdfColors.white,
                            ),
                            cellText(
                              'Trx',
                              align: pw.TextAlign.center,
                              bold: true,
                              color: PdfColors.white,
                            ),
                            cellText(
                              'Nominal',
                              align: pw.TextAlign.right,
                              bold: true,
                              color: PdfColors.white,
                            ),
                            cellText(
                              'Porsi',
                              align: pw.TextAlign.right,
                              bold: true,
                              color: PdfColors.white,
                            ),
                          ],
                        ),
                        for (var i = 0; i < paymentRows.length; i++)
                          pw.TableRow(
                            decoration: pw.BoxDecoration(
                              color: i.isOdd ? _zebraBg : PdfColors.white,
                            ),
                            children: [
                              cellText(paymentRows[i].$1, bold: true),
                              cellText(
                                '${paymentRows[i].$2}',
                                align: pw.TextAlign.center,
                              ),
                              cellText(
                                money.format(paymentRows[i].$3),
                                align: pw.TextAlign.right,
                              ),
                              cellText(
                                '${paymentRows[i].$4.toStringAsFixed(1)}%',
                                align: pw.TextAlign.right,
                              ),
                            ],
                          ),
                        pw.TableRow(
                          decoration: const pw.BoxDecoration(color: _softBlue),
                          children: [
                            cellText('TOTAL', bold: true),
                            cellText(
                              '${report.completedCount}',
                              align: pw.TextAlign.center,
                              bold: true,
                            ),
                            cellText(
                              money.format(report.totalRevenue),
                              align: pw.TextAlign.right,
                              bold: true,
                            ),
                            cellText(
                              report.totalRevenue > 0 ? '100.0%' : '0.0%',
                              align: pw.TextAlign.right,
                              bold: true,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              pw.SizedBox(width: 12),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    sectionTitle('KATEGORI BARANG VS JASA'),
                    pw.SizedBox(height: 6),
                    pw.Table(
                      border: pw.TableBorder.all(color: _border, width: 0.6),
                      columnWidths: const {
                        0: pw.FlexColumnWidth(1.6),
                        1: pw.FlexColumnWidth(1.1),
                        2: pw.FlexColumnWidth(2.2),
                        3: pw.FlexColumnWidth(2.2),
                      },
                      children: [
                        pw.TableRow(
                          decoration: const pw.BoxDecoration(color: _brandBlue),
                          children: [
                            cellText(
                              'Tipe',
                              bold: true,
                              color: PdfColors.white,
                            ),
                            cellText(
                              'Qty',
                              align: pw.TextAlign.center,
                              bold: true,
                              color: PdfColors.white,
                            ),
                            cellText(
                              'Omzet',
                              align: pw.TextAlign.right,
                              bold: true,
                              color: PdfColors.white,
                            ),
                            cellText(
                              'Laba',
                              align: pw.TextAlign.right,
                              bold: true,
                              color: PdfColors.white,
                            ),
                          ],
                        ),
                        pw.TableRow(
                          decoration: const pw.BoxDecoration(
                            color: PdfColors.white,
                          ),
                          children: [
                            cellText('Jasa', bold: true),
                            cellText(
                              '${report.servicesItemsSold}',
                              align: pw.TextAlign.center,
                            ),
                            cellText(
                              money.format(report.servicesRevenue),
                              align: pw.TextAlign.right,
                            ),
                            cellText(
                              money.format(report.servicesProfit),
                              align: pw.TextAlign.right,
                              color: _green,
                            ),
                          ],
                        ),
                        pw.TableRow(
                          decoration: const pw.BoxDecoration(color: _zebraBg),
                          children: [
                            cellText('Barang', bold: true),
                            cellText(
                              '${report.goodsItemsSold}',
                              align: pw.TextAlign.center,
                            ),
                            cellText(
                              money.format(report.goodsRevenue),
                              align: pw.TextAlign.right,
                            ),
                            cellText(
                              money.format(report.goodsProfit),
                              align: pw.TextAlign.right,
                              color: _green,
                            ),
                          ],
                        ),
                        pw.TableRow(
                          decoration: const pw.BoxDecoration(color: _softBlue),
                          children: [
                            cellText('TOTAL', bold: true),
                            cellText(
                              '${report.totalItemsSold}',
                              align: pw.TextAlign.center,
                              bold: true,
                            ),
                            cellText(
                              money.format(report.totalRevenue),
                              align: pw.TextAlign.right,
                              bold: true,
                            ),
                            cellText(
                              money.format(report.totalProfit),
                              align: pw.TextAlign.right,
                              bold: true,
                              color: _green,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 16),

          // Transactions Ledger Table
          sectionTitle(
            'DAFTAR TRANSAKSI (${report.transactions.length} RECORD)',
          ),
          pw.SizedBox(height: 6),
          if (report.transactions.isEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.all(16),
              child: pw.Text(
                'Tidak ada transaksi pada periode/filter ini.',
                style: const pw.TextStyle(fontSize: 9, color: _muted),
              ),
            )
          else
            pw.Table(
              border: pw.TableBorder.all(color: _border, width: 0.55),
              columnWidths: const {
                0: pw.FixedColumnWidth(24),
                1: pw.FlexColumnWidth(2.3),
                2: pw.FlexColumnWidth(1.9),
                3: pw.FlexColumnWidth(1.2),
                4: pw.FlexColumnWidth(1.3),
                5: pw.FixedColumnWidth(28),
                6: pw.FlexColumnWidth(1.7),
                7: pw.FlexColumnWidth(1.5),
                8: pw.FlexColumnWidth(1.5),
              },
              children: [
                pw.TableRow(
                  repeat: true,
                  decoration: const pw.BoxDecoration(color: _brandBlue),
                  children: [
                    cellText(
                      'No',
                      align: pw.TextAlign.center,
                      bold: true,
                      color: PdfColors.white,
                    ),
                    cellText(
                      'No. Transaksi',
                      bold: true,
                      color: PdfColors.white,
                    ),
                    cellText('Tanggal', bold: true, color: PdfColors.white),
                    cellText('Metode', bold: true, color: PdfColors.white),
                    cellText(
                      'Status',
                      align: pw.TextAlign.center,
                      bold: true,
                      color: PdfColors.white,
                    ),
                    cellText(
                      'Qty',
                      align: pw.TextAlign.center,
                      bold: true,
                      color: PdfColors.white,
                    ),
                    cellText(
                      'Omzet',
                      align: pw.TextAlign.right,
                      bold: true,
                      color: PdfColors.white,
                    ),
                    cellText(
                      'HPP',
                      align: pw.TextAlign.right,
                      bold: true,
                      color: PdfColors.white,
                    ),
                    cellText(
                      'Laba',
                      align: pw.TextAlign.right,
                      bold: true,
                      color: PdfColors.white,
                    ),
                  ],
                ),
                for (var i = 0; i < report.transactions.length; i++)
                  pw.TableRow(
                    decoration: pw.BoxDecoration(
                      color: i.isOdd ? _zebraBg : PdfColors.white,
                    ),
                    children: [
                      cellText(
                        '${i + 1}',
                        align: pw.TextAlign.center,
                        fontSize: 7.8,
                      ),
                      cellText(
                        report.transactions[i].sale.number,
                        bold: true,
                        fontSize: 7.6,
                      ),
                      cellText(
                        dateTimeFmt.format(
                          report.transactions[i].sale.createdAt,
                        ),
                        fontSize: 7.6,
                      ),
                      cellText(
                        report.transactions[i].sale.paymentMethod,
                        fontSize: 7.8,
                      ),
                      cellText(
                        report.transactions[i].isCompleted
                            ? 'Selesai'
                            : 'Batal',
                        align: pw.TextAlign.center,
                        bold: true,
                        color: report.transactions[i].isCompleted
                            ? _green
                            : _red,
                        fontSize: 7.6,
                      ),
                      cellText(
                        '${report.transactions[i].itemCount}',
                        align: pw.TextAlign.center,
                        fontSize: 7.8,
                      ),
                      cellText(
                        money.format(report.transactions[i].sale.total),
                        align: pw.TextAlign.right,
                        color: report.transactions[i].isCompleted
                            ? _navy
                            : _muted,
                        fontSize: 7.8,
                      ),
                      cellText(
                        money.format(report.transactions[i].totalCost),
                        align: pw.TextAlign.right,
                        color: report.transactions[i].isCompleted
                            ? _navy
                            : _muted,
                        fontSize: 7.8,
                      ),
                      cellText(
                        money.format(report.transactions[i].profit),
                        align: pw.TextAlign.right,
                        bold: report.transactions[i].isCompleted,
                        color: !report.transactions[i].isCompleted
                            ? _muted
                            : report.transactions[i].profit >= 0
                            ? _green
                            : _red,
                        fontSize: 7.8,
                      ),
                    ],
                  ),
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: _softBlue),
                  children: [
                    cellText('', fontSize: 7.8),
                    cellText(
                      'TOTAL (Selesai: ${report.completedCount})',
                      bold: true,
                      fontSize: 7.8,
                    ),
                    cellText('', fontSize: 7.8),
                    cellText('', fontSize: 7.8),
                    cellText('', fontSize: 7.8),
                    cellText(
                      '${report.totalItemsSold}',
                      align: pw.TextAlign.center,
                      bold: true,
                      fontSize: 7.8,
                    ),
                    cellText(
                      money.format(report.totalRevenue),
                      align: pw.TextAlign.right,
                      bold: true,
                      fontSize: 7.8,
                    ),
                    cellText(
                      money.format(report.totalCost),
                      align: pw.TextAlign.right,
                      bold: true,
                      fontSize: 7.8,
                    ),
                    cellText(
                      money.format(report.totalProfit),
                      align: pw.TextAlign.right,
                      bold: true,
                      color: _green,
                      fontSize: 7.8,
                    ),
                  ],
                ),
              ],
            ),

          if (report.itemBreakdown.isNotEmpty) ...[
            pw.SizedBox(height: 16),
            sectionTitle(
              'RINGKASAN PENJUALAN PER ITEM (${report.itemBreakdown.length} PRODUK/JASA)',
            ),
            pw.SizedBox(height: 6),
            pw.Table(
              border: pw.TableBorder.all(color: _border, width: 0.55),
              columnWidths: const {
                0: pw.FixedColumnWidth(24),
                1: pw.FlexColumnWidth(1.4),
                2: pw.FlexColumnWidth(2.8),
                3: pw.FlexColumnWidth(1.1),
                4: pw.FixedColumnWidth(38),
                5: pw.FlexColumnWidth(1.7),
                6: pw.FlexColumnWidth(1.6),
                7: pw.FlexColumnWidth(1.6),
              },
              children: [
                pw.TableRow(
                  repeat: true,
                  decoration: const pw.BoxDecoration(color: _brandBlue),
                  children: [
                    cellText(
                      'No',
                      align: pw.TextAlign.center,
                      bold: true,
                      color: PdfColors.white,
                    ),
                    cellText('SKU', bold: true, color: PdfColors.white),
                    cellText(
                      'Nama Barang / Jasa',
                      bold: true,
                      color: PdfColors.white,
                    ),
                    cellText(
                      'Tipe',
                      align: pw.TextAlign.center,
                      bold: true,
                      color: PdfColors.white,
                    ),
                    cellText(
                      'Qty',
                      align: pw.TextAlign.center,
                      bold: true,
                      color: PdfColors.white,
                    ),
                    cellText(
                      'Omzet',
                      align: pw.TextAlign.right,
                      bold: true,
                      color: PdfColors.white,
                    ),
                    cellText(
                      'HPP',
                      align: pw.TextAlign.right,
                      bold: true,
                      color: PdfColors.white,
                    ),
                    cellText(
                      'Laba',
                      align: pw.TextAlign.right,
                      bold: true,
                      color: PdfColors.white,
                    ),
                  ],
                ),
                for (var i = 0; i < report.itemBreakdown.length; i++)
                  pw.TableRow(
                    decoration: pw.BoxDecoration(
                      color: i.isOdd ? _zebraBg : PdfColors.white,
                    ),
                    children: [
                      cellText(
                        '${i + 1}',
                        align: pw.TextAlign.center,
                        fontSize: 7.8,
                      ),
                      cellText(report.itemBreakdown[i].sku, fontSize: 7.6),
                      cellText(
                        report.itemBreakdown[i].productName,
                        bold: true,
                        fontSize: 7.8,
                      ),
                      cellText(
                        report.itemBreakdown[i].itemType == 'jasa'
                            ? 'Jasa'
                            : 'Barang',
                        align: pw.TextAlign.center,
                        fontSize: 7.6,
                      ),
                      cellText(
                        '${report.itemBreakdown[i].quantity}',
                        align: pw.TextAlign.center,
                        fontSize: 7.8,
                      ),
                      cellText(
                        money.format(report.itemBreakdown[i].revenue),
                        align: pw.TextAlign.right,
                        fontSize: 7.8,
                      ),
                      cellText(
                        money.format(report.itemBreakdown[i].cost),
                        align: pw.TextAlign.right,
                        fontSize: 7.8,
                      ),
                      cellText(
                        money.format(report.itemBreakdown[i].profit),
                        align: pw.TextAlign.right,
                        bold: true,
                        color: report.itemBreakdown[i].profit >= 0
                            ? _green
                            : _red,
                        fontSize: 7.8,
                      ),
                    ],
                  ),
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: _softBlue),
                  children: [
                    cellText('', fontSize: 7.8),
                    cellText('', fontSize: 7.8),
                    cellText('TOTAL PENJUALAN ITEM', bold: true, fontSize: 7.8),
                    cellText('', fontSize: 7.8),
                    cellText(
                      '${report.totalItemsSold}',
                      align: pw.TextAlign.center,
                      bold: true,
                      fontSize: 7.8,
                    ),
                    cellText(
                      money.format(report.totalRevenue),
                      align: pw.TextAlign.right,
                      bold: true,
                      fontSize: 7.8,
                    ),
                    cellText(
                      money.format(report.totalCost),
                      align: pw.TextAlign.right,
                      bold: true,
                      fontSize: 7.8,
                    ),
                    cellText(
                      money.format(report.totalProfit),
                      align: pw.TextAlign.right,
                      bold: true,
                      color: _green,
                      fontSize: 7.8,
                    ),
                  ],
                ),
              ],
            ),
          ],
          if (report.cancelledCount > 0) ...[
            pw.SizedBox(height: 10),
            pw.Text(
              'Catatan: ${report.cancelledCount} transaksi berstatus Batal ditampilkan pada tabel daftar transaksi sebagai jejak audit dan tidak dihitung ke dalam total omzet, HPP, dan laba.',
              style: const pw.TextStyle(fontSize: 7.8, color: _muted),
            ),
          ],
        ],
      ),
    );

    return doc.save();
  }
}
