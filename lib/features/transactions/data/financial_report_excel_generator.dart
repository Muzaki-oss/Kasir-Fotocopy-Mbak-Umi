import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:intl/intl.dart';
import 'package:xml/xml.dart';

import '../domain/financial_report.dart';

/// Generates a genuine OpenXML (.xlsx) workbook with styled tables, borders,
/// currency/percentage formats, column widths, and 3 structured worksheets.
class FinancialReportExcelGenerator {
  FinancialReportExcelGenerator._();

  static const _nsSpreadsheet =
      'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  static const _nsRelDoc =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  static const _nsRelPkg =
      'http://schemas.openxmlformats.org/package/2006/relationships';

  // Style indices defined in _buildStylesXml():
  static const _sTitle = 1;
  static const _sSubtitle = 2;
  static const _sSection = 3;
  static const _sHeader = 4;
  static const _sText = 5;
  static const _sTextZebra = 6;
  static const _sCurrency = 7;
  static const _sCurrencyZebra = 8;
  static const _sInt = 9;
  static const _sPercent = 11;
  static const _sTotalLabel = 12;
  static const _sTotalCurrency = 13;
  static const _sTotalInt = 14;
  static const _sStatusOk = 15;
  static const _sStatusVoid = 16;
  static const _sCenterInt = 17;
  static const _sCenterIntZebra = 18;
  static const _sPercentZebra = 19;
  static const _sTotalPercent = 20;

  static Uint8List generate(FinancialReportData report) {
    final archive = Archive();

    void addXml(String path, XmlDocument doc) {
      final bytes = utf8.encode(doc.toXmlString(pretty: false));
      archive.addFile(ArchiveFile(path, bytes.length, bytes));
    }

    addXml('[Content_Types].xml', _buildContentTypesXml());
    addXml('_rels/.rels', _buildRootRelsXml());
    addXml('xl/workbook.xml', _buildWorkbookXml());
    addXml('xl/_rels/workbook.xml.rels', _buildWorkbookRelsXml());
    addXml('xl/styles.xml', _buildStylesXml());
    addXml('xl/worksheets/sheet1.xml', _buildSummarySheet(report));
    addXml('xl/worksheets/sheet2.xml', _buildTransactionsSheet(report));
    addXml('xl/worksheets/sheet3.xml', _buildItemsSheet(report));

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  static XmlDocument _buildContentTypesXml() {
    final b = XmlBuilder();
    b.processing('xml', 'version="1.0" encoding="UTF-8" standalone="yes"');
    b.element(
      'Types',
      namespaceUri:
          'http://schemas.openxmlformats.org/package/2006/content-types',
      namespaceUris: {
        null: 'http://schemas.openxmlformats.org/package/2006/content-types',
      },
      nest: () {
        b.element(
          'Default',
          attributes: {
            'Extension': 'rels',
            'ContentType':
                'application/vnd.openxmlformats-package.relationships+xml',
          },
        );
        b.element(
          'Default',
          attributes: {'Extension': 'xml', 'ContentType': 'application/xml'},
        );
        b.element(
          'Override',
          attributes: {
            'PartName': '/xl/workbook.xml',
            'ContentType':
                'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml',
          },
        );
        b.element(
          'Override',
          attributes: {
            'PartName': '/xl/styles.xml',
            'ContentType':
                'application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml',
          },
        );
        for (var i = 1; i <= 3; i++) {
          b.element(
            'Override',
            attributes: {
              'PartName': '/xl/worksheets/sheet$i.xml',
              'ContentType':
                  'application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml',
            },
          );
        }
      },
    );
    return b.buildDocument();
  }

  static XmlDocument _buildRootRelsXml() {
    final b = XmlBuilder();
    b.processing('xml', 'version="1.0" encoding="UTF-8" standalone="yes"');
    b.element(
      'Relationships',
      namespaceUri: _nsRelPkg,
      namespaceUris: {null: _nsRelPkg},
      nest: () {
        b.element(
          'Relationship',
          attributes: {
            'Id': 'rId1',
            'Type':
                'http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument',
            'Target': 'xl/workbook.xml',
          },
        );
      },
    );
    return b.buildDocument();
  }

  static XmlDocument _buildWorkbookXml() {
    final b = XmlBuilder();
    b.processing('xml', 'version="1.0" encoding="UTF-8" standalone="yes"');
    b.element(
      'workbook',
      namespaceUri: _nsSpreadsheet,
      namespaceUris: {null: _nsSpreadsheet, 'r': _nsRelDoc},
      nest: () {
        b.element(
          'sheets',
          nest: () {
            for (final (id, name) in const [
              ('1', 'Ringkasan Keuangan'),
              ('2', 'Riwayat Transaksi'),
              ('3', 'Rincian Item Terjual'),
            ]) {
              b.element(
                'sheet',
                attributes: {'name': name, 'sheetId': id},
                nest: () =>
                    b.attribute('id', 'rId$id', namespaceUri: _nsRelDoc),
              );
            }
          },
        );
      },
    );
    return b.buildDocument();
  }

  static XmlDocument _buildWorkbookRelsXml() {
    final b = XmlBuilder();
    b.processing('xml', 'version="1.0" encoding="UTF-8" standalone="yes"');
    b.element(
      'Relationships',
      namespaceUri: _nsRelPkg,
      namespaceUris: {null: _nsRelPkg},
      nest: () {
        for (var i = 1; i <= 3; i++) {
          b.element(
            'Relationship',
            attributes: {
              'Id': 'rId$i',
              'Type':
                  'http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet',
              'Target': 'worksheets/sheet$i.xml',
            },
          );
        }
        b.element(
          'Relationship',
          attributes: {
            'Id': 'rId4',
            'Type':
                'http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles',
            'Target': 'styles.xml',
          },
        );
      },
    );
    return b.buildDocument();
  }

  static XmlDocument _buildStylesXml() {
    final b = XmlBuilder();
    b.processing('xml', 'version="1.0" encoding="UTF-8" standalone="yes"');
    b.element(
      'styleSheet',
      namespaceUri: _nsSpreadsheet,
      namespaceUris: {null: _nsSpreadsheet},
      nest: () {
        // Custom number formats
        b.element(
          'numFmts',
          attributes: {'count': '2'},
          nest: () {
            b.element(
              'numFmt',
              attributes: {'numFmtId': '164', 'formatCode': '"Rp "#,##0'},
            );
            b.element(
              'numFmt',
              attributes: {'numFmtId': '165', 'formatCode': '#,##0'},
            );
          },
        );

        // Fonts:
        // 0: normal 10pt #0F172A
        // 1: title 14pt bold #00529C
        // 2: subtitle 10pt #475569
        // 3: section/total bold 10pt #0B2545
        // 4: table header bold 10pt white
        // 5: status ok bold 10pt #047857
        // 6: status void bold 10pt #B91C1C
        b.element(
          'fonts',
          attributes: {'count': '7'},
          nest: () {
            _addFont(b, size: 10, color: 'FF0F172A');
            _addFont(b, size: 14, bold: true, color: 'FF00529C');
            _addFont(b, size: 10, color: 'FF475569');
            _addFont(b, size: 10, bold: true, color: 'FF0B2545');
            _addFont(b, size: 10, bold: true, color: 'FFFFFFFF');
            _addFont(b, size: 10, bold: true, color: 'FF047857');
            _addFont(b, size: 10, bold: true, color: 'FFB91C1C');
          },
        );

        // Fills (0=none, 1=gray125 mandatory by OOXML):
        // 2: #00529C (brandBlue header)
        // 3: #E6F0FA (softBlue section/total)
        // 4: #F8FAFC (zebra)
        // 5: #ECFDF5 (ok green)
        // 6: #FEF2F2 (void red)
        b.element(
          'fills',
          attributes: {'count': '7'},
          nest: () {
            b.element(
              'fill',
              nest: () =>
                  b.element('patternFill', attributes: {'patternType': 'none'}),
            );
            b.element(
              'fill',
              nest: () => b.element(
                'patternFill',
                attributes: {'patternType': 'gray125'},
              ),
            );
            _addSolidFill(b, 'FF00529C');
            _addSolidFill(b, 'FFE6F0FA');
            _addSolidFill(b, 'FFF8FAFC');
            _addSolidFill(b, 'FFECFDF5');
            _addSolidFill(b, 'FFFEF2F2');
          },
        );

        // Borders:
        // 0: none
        // 1: thin #CBD5E1 all sides
        // 2: bottom medium #00529C (section)
        // 3: top thin #00529C, bottom medium #00529C, left/right thin #CBD5E1 (total)
        b.element(
          'borders',
          attributes: {'count': '4'},
          nest: () {
            b.element('border');
            b.element(
              'border',
              nest: () {
                for (final side in const ['left', 'right', 'top', 'bottom']) {
                  b.element(
                    side,
                    attributes: {'style': 'thin'},
                    nest: () =>
                        b.element('color', attributes: {'rgb': 'FFCBD5E1'}),
                  );
                }
              },
            );
            b.element(
              'border',
              nest: () {
                b.element(
                  'bottom',
                  attributes: {'style': 'medium'},
                  nest: () =>
                      b.element('color', attributes: {'rgb': 'FF00529C'}),
                );
              },
            );
            b.element(
              'border',
              nest: () {
                b.element(
                  'left',
                  attributes: {'style': 'thin'},
                  nest: () =>
                      b.element('color', attributes: {'rgb': 'FFCBD5E1'}),
                );
                b.element(
                  'right',
                  attributes: {'style': 'thin'},
                  nest: () =>
                      b.element('color', attributes: {'rgb': 'FFCBD5E1'}),
                );
                b.element(
                  'top',
                  attributes: {'style': 'thin'},
                  nest: () =>
                      b.element('color', attributes: {'rgb': 'FF00529C'}),
                );
                b.element(
                  'bottom',
                  attributes: {'style': 'medium'},
                  nest: () =>
                      b.element('color', attributes: {'rgb': 'FF00529C'}),
                );
              },
            );
          },
        );

        b.element(
          'cellStyleXfs',
          attributes: {'count': '1'},
          nest: () {
            b.element(
              'xf',
              attributes: {
                'numFmtId': '0',
                'fontId': '0',
                'fillId': '0',
                'borderId': '0',
              },
            );
          },
        );

        // Cell formats (0..20)
        b.element(
          'cellXfs',
          attributes: {'count': '21'},
          nest: () {
            // 0: default
            _addXf(b);
            // 1: title
            _addXf(b, fontId: 1, vertical: 'center');
            // 2: subtitle
            _addXf(b, fontId: 2, vertical: 'center');
            // 3: section header
            _addXf(b, fontId: 3, fillId: 3, borderId: 2, vertical: 'center');
            // 4: table header
            _addXf(
              b,
              fontId: 4,
              fillId: 2,
              borderId: 1,
              horizontal: 'center',
              vertical: 'center',
              wrapText: true,
            );
            // 5: text cell
            _addXf(b, fontId: 0, fillId: 0, borderId: 1, vertical: 'center');
            // 6: text zebra
            _addXf(b, fontId: 0, fillId: 4, borderId: 1, vertical: 'center');
            // 7: currency
            _addXf(
              b,
              numFmtId: 164,
              fontId: 0,
              fillId: 0,
              borderId: 1,
              horizontal: 'right',
              vertical: 'center',
            );
            // 8: currency zebra
            _addXf(
              b,
              numFmtId: 164,
              fontId: 0,
              fillId: 4,
              borderId: 1,
              horizontal: 'right',
              vertical: 'center',
            );
            // 9: int right
            _addXf(
              b,
              numFmtId: 165,
              fontId: 0,
              fillId: 0,
              borderId: 1,
              horizontal: 'right',
              vertical: 'center',
            );
            // 10: int right zebra
            _addXf(
              b,
              numFmtId: 165,
              fontId: 0,
              fillId: 4,
              borderId: 1,
              horizontal: 'right',
              vertical: 'center',
            );
            // 11: percent (built-in numFmtId=10 -> 0.00%)
            _addXf(
              b,
              numFmtId: 10,
              fontId: 0,
              fillId: 0,
              borderId: 1,
              horizontal: 'right',
              vertical: 'center',
            );
            // 12: total label
            _addXf(b, fontId: 3, fillId: 3, borderId: 3, vertical: 'center');
            // 13: total currency
            _addXf(
              b,
              numFmtId: 164,
              fontId: 3,
              fillId: 3,
              borderId: 3,
              horizontal: 'right',
              vertical: 'center',
            );
            // 14: total int
            _addXf(
              b,
              numFmtId: 165,
              fontId: 3,
              fillId: 3,
              borderId: 3,
              horizontal: 'center',
              vertical: 'center',
            );
            // 15: status ok
            _addXf(
              b,
              fontId: 5,
              fillId: 5,
              borderId: 1,
              horizontal: 'center',
              vertical: 'center',
            );
            // 16: status void
            _addXf(
              b,
              fontId: 6,
              fillId: 6,
              borderId: 1,
              horizontal: 'center',
              vertical: 'center',
            );
            // 17: center int
            _addXf(
              b,
              numFmtId: 165,
              fontId: 0,
              fillId: 0,
              borderId: 1,
              horizontal: 'center',
              vertical: 'center',
            );
            // 18: center int zebra
            _addXf(
              b,
              numFmtId: 165,
              fontId: 0,
              fillId: 4,
              borderId: 1,
              horizontal: 'center',
              vertical: 'center',
            );
            // 19: percent zebra
            _addXf(
              b,
              numFmtId: 10,
              fontId: 0,
              fillId: 4,
              borderId: 1,
              horizontal: 'right',
              vertical: 'center',
            );
            // 20: total percent
            _addXf(
              b,
              numFmtId: 10,
              fontId: 3,
              fillId: 3,
              borderId: 3,
              horizontal: 'right',
              vertical: 'center',
            );
          },
        );
      },
    );
    return b.buildDocument();
  }

  static void _addFont(
    XmlBuilder b, {
    required int size,
    bool bold = false,
    required String color,
  }) {
    b.element(
      'font',
      nest: () {
        if (bold) b.element('b');
        b.element('sz', attributes: {'val': '$size'});
        b.element('color', attributes: {'rgb': color});
        b.element('name', attributes: {'val': 'Calibri'});
      },
    );
  }

  static void _addSolidFill(XmlBuilder b, String argb) {
    b.element(
      'fill',
      nest: () {
        b.element(
          'patternFill',
          attributes: {'patternType': 'solid'},
          nest: () => b.element('fgColor', attributes: {'rgb': argb}),
        );
      },
    );
  }

  static void _addXf(
    XmlBuilder b, {
    int numFmtId = 0,
    int fontId = 0,
    int fillId = 0,
    int borderId = 0,
    String? horizontal,
    String? vertical,
    bool wrapText = false,
  }) {
    final attrs = <String, String>{
      'numFmtId': '$numFmtId',
      'fontId': '$fontId',
      'fillId': '$fillId',
      'borderId': '$borderId',
      'xfId': '0',
    };
    if (numFmtId > 0) attrs['applyNumberFormat'] = '1';
    if (fontId > 0) attrs['applyFont'] = '1';
    if (fillId > 0) attrs['applyFill'] = '1';
    if (borderId > 0) attrs['applyBorder'] = '1';
    final hasAlign = horizontal != null || vertical != null || wrapText;
    if (hasAlign) attrs['applyAlignment'] = '1';

    b.element(
      'xf',
      attributes: attrs,
      nest: hasAlign
          ? () => b.element(
              'alignment',
              attributes: {
                'horizontal': ?horizontal,
                'vertical': ?vertical,
                if (wrapText) 'wrapText': '1',
              },
            )
          : null,
    );
  }

  static XmlDocument _buildSummarySheet(FinancialReportData report) {
    final generatedText = DateFormat(
      'dd/MM/yyyy HH:mm',
      'id_ID',
    ).format(report.generatedAt);
    final rows = <_ExcelRow>[
      _ExcelRow(
        height: 26,
        cells: [
          _str('FOTOCOPY MBAK UMI — LAPORAN KEUANGAN', style: _sTitle),
          _str('', style: _sTitle),
          _str('', style: _sTitle),
          _str('', style: _sTitle),
          _str('', style: _sTitle),
        ],
      ),
      _ExcelRow(
        height: 19,
        cells: [
          _str(
            'Periode: ${report.periodLabel}  |  Status: ${report.statusFilter}  |  Metode: ${report.paymentMethodFilter}',
            style: _sSubtitle,
          ),
        ],
      ),
      _ExcelRow(
        height: 18,
        cells: [_str('Dibuat pada: $generatedText', style: _sSubtitle)],
      ),
      _ExcelRow(cells: const []),
      _ExcelRow(
        height: 22,
        cells: [
          _str('RINGKASAN KINERJA KEUANGAN', style: _sSection),
          _str('', style: _sSection),
        ],
      ),
      _ExcelRow(
        height: 22,
        cells: [
          _str('Indikator Keuangan', style: _sHeader),
          _str('Nilai', style: _sHeader),
          _str('Keterangan', style: _sHeader),
        ],
      ),
      _ExcelRow(
        cells: [
          _str('Total Omzet Penjualan', style: _sText),
          _num(report.totalRevenue, style: _sCurrency),
          _str('${report.completedCount} transaksi selesai', style: _sText),
        ],
      ),
      _ExcelRow(
        cells: [
          _str('Total HPP / Modal', style: _sTextZebra),
          _num(report.totalCost, style: _sCurrencyZebra),
          _str('${report.totalItemsSold} item terjual', style: _sTextZebra),
        ],
      ),
      _ExcelRow(
        cells: [
          _str('Laba Bersih (Kotor)', style: _sTotalLabel),
          _num(report.totalProfit, style: _sTotalCurrency),
          _str('Omzet dikurangi HPP/Modal', style: _sTotalLabel),
        ],
      ),
      _ExcelRow(
        cells: [
          _str('Margin Keuntungan (%)', style: _sText),
          _num(report.profitMarginPercent / 100.0, style: _sPercent),
          _str('Rasio laba terhadap omzet', style: _sText),
        ],
      ),
      _ExcelRow(
        cells: [
          _str('Rata-rata Nilai Struk', style: _sTextZebra),
          _num(report.averageSale, style: _sCurrencyZebra),
          _str('Rata-rata per transaksi selesai', style: _sTextZebra),
        ],
      ),
      _ExcelRow(
        cells: [
          _str('Transaksi Dibatalkan', style: _sText),
          _num(report.cancelledCount, style: _sInt),
          _str('Tidak masuk hitungan omzet aktif', style: _sText),
        ],
      ),
      _ExcelRow(cells: const []),
      _ExcelRow(
        height: 22,
        cells: [
          _str('RINCIAN METODE PEMBAYARAN', style: _sSection),
          _str('', style: _sSection),
          _str('', style: _sSection),
          _str('', style: _sSection),
        ],
      ),
      _ExcelRow(
        height: 22,
        cells: [
          _str('Metode Pembayaran', style: _sHeader),
          _str('Jumlah Transaksi', style: _sHeader),
          _str('Total Nominal', style: _sHeader),
          _str('Porsi (%)', style: _sHeader),
        ],
      ),
    ];

    const methods = ['Tunai', 'Transfer', 'QRIS'];
    for (var i = 0; i < methods.length; i++) {
      final m = methods[i];
      final info =
          report.paymentBreakdown[m] ??
          PaymentMethodSummary(method: m, count: 0, total: 0);
      final ratio = report.totalRevenue > 0
          ? info.total / report.totalRevenue
          : 0.0;
      final z = i.isOdd;
      rows.add(
        _ExcelRow(
          cells: [
            _str(m, style: z ? _sTextZebra : _sText),
            _num(info.count, style: z ? _sCenterIntZebra : _sCenterInt),
            _num(info.total, style: z ? _sCurrencyZebra : _sCurrency),
            _num(ratio, style: z ? _sPercentZebra : _sPercent),
          ],
        ),
      );
    }
    rows.add(
      _ExcelRow(
        cells: [
          _str('TOTAL PEMBAYARAN', style: _sTotalLabel),
          _num(report.completedCount, style: _sTotalInt),
          _num(report.totalRevenue, style: _sTotalCurrency),
          _num(report.totalRevenue > 0 ? 1.0 : 0.0, style: _sTotalPercent),
        ],
      ),
    );

    rows.add(_ExcelRow(cells: const []));
    rows.add(
      _ExcelRow(
        height: 22,
        cells: [
          _str('KONTRIBUSI BARANG VS JASA', style: _sSection),
          _str('', style: _sSection),
          _str('', style: _sSection),
          _str('', style: _sSection),
          _str('', style: _sSection),
        ],
      ),
    );
    rows.add(
      _ExcelRow(
        height: 22,
        cells: [
          _str('Kategori Tipe', style: _sHeader),
          _str('Qty Terjual', style: _sHeader),
          _str('Omzet', style: _sHeader),
          _str('HPP / Modal', style: _sHeader),
          _str('Laba', style: _sHeader),
        ],
      ),
    );
    rows.add(
      _ExcelRow(
        cells: [
          _str('Jasa (Fotocopy / Print / Lainnya)', style: _sText),
          _num(report.servicesItemsSold, style: _sCenterInt),
          _num(report.servicesRevenue, style: _sCurrency),
          _num(report.servicesCost, style: _sCurrency),
          _num(report.servicesProfit, style: _sCurrency),
        ],
      ),
    );
    rows.add(
      _ExcelRow(
        cells: [
          _str('Barang (ATK / Kertas / Fisik)', style: _sTextZebra),
          _num(report.goodsItemsSold, style: _sCenterIntZebra),
          _num(report.goodsRevenue, style: _sCurrencyZebra),
          _num(report.goodsCost, style: _sCurrencyZebra),
          _num(report.goodsProfit, style: _sCurrencyZebra),
        ],
      ),
    );
    rows.add(
      _ExcelRow(
        cells: [
          _str('TOTAL KESELURUHAN', style: _sTotalLabel),
          _num(report.totalItemsSold, style: _sTotalInt),
          _num(report.totalRevenue, style: _sTotalCurrency),
          _num(report.totalCost, style: _sTotalCurrency),
          _num(report.totalProfit, style: _sTotalCurrency),
        ],
      ),
    );

    return _buildWorksheetDocument(
      rows: rows,
      colWidths: const [34, 22, 24, 22, 22],
      merges: const ['A1:E1', 'A2:E2', 'A3:E3', 'A5:C5', 'A14:D14', 'A20:E20'],
    );
  }

  static XmlDocument _buildTransactionsSheet(FinancialReportData report) {
    final dateTimeFmt = DateFormat('dd/MM/yyyy HH:mm', 'id_ID');
    final rows = <_ExcelRow>[
      _ExcelRow(
        height: 24,
        cells: [
          _str('FOTOCOPY MBAK UMI — DAFTAR RIWAYAT TRANSAKSI', style: _sTitle),
        ],
      ),
      _ExcelRow(
        height: 18,
        cells: [_str('Periode: ${report.periodLabel}', style: _sSubtitle)],
      ),
      _ExcelRow(cells: const []),
      _ExcelRow(
        height: 24,
        cells: [
          _str('No', style: _sHeader),
          _str('No. Transaksi', style: _sHeader),
          _str('Tanggal & Waktu', style: _sHeader),
          _str('Kasir', style: _sHeader),
          _str('Metode Bayar', style: _sHeader),
          _str('Status', style: _sHeader),
          _str('Qty Item', style: _sHeader),
          _str('Omzet', style: _sHeader),
          _str('HPP / Modal', style: _sHeader),
          _str('Laba', style: _sHeader),
          _str('Margin %', style: _sHeader),
          _str('Dibayar', style: _sHeader),
          _str('Kembalian', style: _sHeader),
          _str('Catatan / Alasan Batal', style: _sHeader),
        ],
      ),
    ];

    for (var i = 0; i < report.transactions.length; i++) {
      final row = report.transactions[i];
      final sale = row.sale;
      final z = i.isOdd;
      final textStyle = z ? _sTextZebra : _sText;
      final intStyle = z ? _sCenterIntZebra : _sCenterInt;
      final curStyle = z ? _sCurrencyZebra : _sCurrency;
      final pctStyle = z ? _sPercentZebra : _sPercent;
      final marginRatio = sale.total > 0 ? row.profit / sale.total : 0.0;

      rows.add(
        _ExcelRow(
          cells: [
            _num(i + 1, style: intStyle),
            _str(sale.number, style: textStyle),
            _str(dateTimeFmt.format(sale.createdAt), style: textStyle),
            _str(row.cashierName, style: textStyle),
            _str(sale.paymentMethod, style: textStyle),
            _str(
              row.isCompleted ? 'Selesai' : 'Dibatalkan',
              style: row.isCompleted ? _sStatusOk : _sStatusVoid,
            ),
            _num(row.itemCount, style: intStyle),
            _num(sale.total, style: curStyle),
            _num(row.totalCost, style: curStyle),
            _num(row.profit, style: curStyle),
            _num(marginRatio, style: pctStyle),
            _num(sale.paid, style: curStyle),
            _num(sale.change, style: curStyle),
            _str(
              row.isCompleted ? '-' : (sale.cancellationReason ?? '-'),
              style: textStyle,
            ),
          ],
        ),
      );
    }

    rows.add(
      _ExcelRow(
        height: 22,
        cells: [
          _str('', style: _sTotalLabel),
          _str(
            'TOTAL (Selesai: ${report.completedCount})',
            style: _sTotalLabel,
          ),
          _str('', style: _sTotalLabel),
          _str('', style: _sTotalLabel),
          _str('', style: _sTotalLabel),
          _str('', style: _sTotalLabel),
          _num(report.totalItemsSold, style: _sTotalInt),
          _num(report.totalRevenue, style: _sTotalCurrency),
          _num(report.totalCost, style: _sTotalCurrency),
          _num(report.totalProfit, style: _sTotalCurrency),
          _num(report.profitMarginPercent / 100.0, style: _sTotalPercent),
          _str('', style: _sTotalLabel),
          _str('', style: _sTotalLabel),
          _str(
            report.cancelledCount > 0
                ? '${report.cancelledCount} transaksi batal tidak dihitung'
                : '',
            style: _sTotalLabel,
          ),
        ],
      ),
    );

    return _buildWorksheetDocument(
      rows: rows,
      colWidths: const [6, 24, 19, 15, 14, 13, 10, 16, 16, 16, 12, 16, 15, 28],
      merges: const ['A1:N1', 'A2:N2'],
      freezeRowCount: 4,
    );
  }

  static XmlDocument _buildItemsSheet(FinancialReportData report) {
    final rows = <_ExcelRow>[
      _ExcelRow(
        height: 24,
        cells: [
          _str(
            'FOTOCOPY MBAK UMI — RINCIAN PENJUALAN BARANG & JASA',
            style: _sTitle,
          ),
        ],
      ),
      _ExcelRow(
        height: 18,
        cells: [_str('Periode: ${report.periodLabel}', style: _sSubtitle)],
      ),
      _ExcelRow(cells: const []),
      _ExcelRow(
        height: 24,
        cells: [
          _str('No', style: _sHeader),
          _str('SKU', style: _sHeader),
          _str('Nama Produk / Jasa', style: _sHeader),
          _str('Tipe', style: _sHeader),
          _str('Qty Terjual', style: _sHeader),
          _str('Omzet', style: _sHeader),
          _str('HPP / Modal', style: _sHeader),
          _str('Laba', style: _sHeader),
          _str('Margin %', style: _sHeader),
        ],
      ),
    ];

    for (var i = 0; i < report.itemBreakdown.length; i++) {
      final item = report.itemBreakdown[i];
      final z = i.isOdd;
      final textStyle = z ? _sTextZebra : _sText;
      final intStyle = z ? _sCenterIntZebra : _sCenterInt;
      final curStyle = z ? _sCurrencyZebra : _sCurrency;
      final pctStyle = z ? _sPercentZebra : _sPercent;
      final marginRatio = item.revenue > 0 ? item.profit / item.revenue : 0.0;

      rows.add(
        _ExcelRow(
          cells: [
            _num(i + 1, style: intStyle),
            _str(item.sku, style: textStyle),
            _str(item.productName, style: textStyle),
            _str(item.itemType == 'jasa' ? 'Jasa' : 'Barang', style: textStyle),
            _num(item.quantity, style: intStyle),
            _num(item.revenue, style: curStyle),
            _num(item.cost, style: curStyle),
            _num(item.profit, style: curStyle),
            _num(marginRatio, style: pctStyle),
          ],
        ),
      );
    }

    rows.add(
      _ExcelRow(
        height: 22,
        cells: [
          _str('', style: _sTotalLabel),
          _str('', style: _sTotalLabel),
          _str('TOTAL PENJUALAN ITEM', style: _sTotalLabel),
          _str('', style: _sTotalLabel),
          _num(report.totalItemsSold, style: _sTotalInt),
          _num(report.totalRevenue, style: _sTotalCurrency),
          _num(report.totalCost, style: _sTotalCurrency),
          _num(report.totalProfit, style: _sTotalCurrency),
          _num(report.profitMarginPercent / 100.0, style: _sTotalPercent),
        ],
      ),
    );

    return _buildWorksheetDocument(
      rows: rows,
      colWidths: const [6, 16, 32, 12, 13, 17, 17, 17, 12],
      merges: const ['A1:I1', 'A2:I2'],
      freezeRowCount: 4,
    );
  }

  static XmlDocument _buildWorksheetDocument({
    required List<_ExcelRow> rows,
    required List<double> colWidths,
    List<String> merges = const [],
    int freezeRowCount = 0,
  }) {
    final b = XmlBuilder();
    b.processing('xml', 'version="1.0" encoding="UTF-8" standalone="yes"');
    b.element(
      'worksheet',
      namespaceUri: _nsSpreadsheet,
      namespaceUris: {null: _nsSpreadsheet},
      nest: () {
        if (freezeRowCount > 0) {
          b.element(
            'sheetViews',
            nest: () {
              b.element(
                'sheetView',
                attributes: {'workbookViewId': '0'},
                nest: () {
                  b.element(
                    'pane',
                    attributes: {
                      'ySplit': '$freezeRowCount',
                      'topLeftCell': 'A${freezeRowCount + 1}',
                      'activePane': 'bottomLeft',
                      'state': 'frozen',
                    },
                  );
                },
              );
            },
          );
        }

        b.element(
          'cols',
          nest: () {
            for (var i = 0; i < colWidths.length; i++) {
              b.element(
                'col',
                attributes: {
                  'min': '${i + 1}',
                  'max': '${i + 1}',
                  'width': '${colWidths[i]}',
                  'customWidth': '1',
                },
              );
            }
          },
        );

        b.element(
          'sheetData',
          nest: () {
            for (var rIdx = 0; rIdx < rows.length; rIdx++) {
              final row = rows[rIdx];
              final rowNumber = rIdx + 1;
              b.element(
                'row',
                attributes: {
                  'r': '$rowNumber',
                  if (row.height != null) 'ht': '${row.height}',
                  if (row.height != null) 'customHeight': '1',
                },
                nest: () {
                  for (var cIdx = 0; cIdx < row.cells.length; cIdx++) {
                    final cell = row.cells[cIdx];
                    final ref = '${_columnLetters(cIdx)}$rowNumber';
                    if (cell.isNumeric) {
                      b.element(
                        'c',
                        attributes: {'r': ref, 's': '${cell.style}'},
                        nest: () => b.element('v', nest: '${cell.number}'),
                      );
                    } else {
                      b.element(
                        'c',
                        attributes: {
                          'r': ref,
                          't': 'inlineStr',
                          's': '${cell.style}',
                        },
                        nest: () => b.element(
                          'is',
                          nest: () => b.element('t', nest: cell.text ?? ''),
                        ),
                      );
                    }
                  }
                },
              );
            }
          },
        );

        if (merges.isNotEmpty) {
          b.element(
            'mergeCells',
            attributes: {'count': '${merges.length}'},
            nest: () {
              for (final ref in merges) {
                b.element('mergeCell', attributes: {'ref': ref});
              }
            },
          );
        }
      },
    );
    return b.buildDocument();
  }

  static String _columnLetters(int zeroBasedIndex) {
    var index = zeroBasedIndex;
    var result = '';
    while (index >= 0) {
      result = String.fromCharCode(65 + (index % 26)) + result;
      index = (index ~/ 26) - 1;
    }
    return result;
  }

  static _ExcelCell _str(String text, {int style = 0}) =>
      _ExcelCell(text: text, style: style);

  static _ExcelCell _num(num value, {int style = 0}) =>
      _ExcelCell(number: value, style: style);
}

class _ExcelRow {
  const _ExcelRow({required this.cells, this.height});

  final List<_ExcelCell> cells;
  final double? height;
}

class _ExcelCell {
  const _ExcelCell({this.text, this.number, required this.style});

  final String? text;
  final num? number;
  final int style;

  bool get isNumeric => number != null;
}
