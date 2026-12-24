import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../domain/financial_report.dart';
import 'financial_report_excel_generator.dart';
import 'financial_report_pdf_generator.dart';

enum ReportExportFormat {
  pdf('PDF (.pdf)', 'Tabel laporan siap cetak A4', 'pdf', 'application/pdf'),
  excel(
    'Excel (.xlsx)',
    '3 sheet (Ringkasan, Transaksi, Item)',
    'xlsx',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  );

  const ReportExportFormat(
    this.label,
    this.description,
    this.extension,
    this.mimeType,
  );

  final String label;
  final String description;
  final String extension;
  final String mimeType;
}

class FinancialReportExporter {
  FinancialReportExporter._();

  static String buildFileName(
    FinancialReportData report,
    ReportExportFormat format,
  ) {
    final stamp = DateFormat('yyyyMMdd_HHmm').format(report.generatedAt);
    return 'Laporan_Keuangan_MbakUmi_$stamp.${format.extension}';
  }

  static Future<Uint8List> buildBytes(
    FinancialReportData report,
    ReportExportFormat format,
  ) {
    return switch (format) {
      ReportExportFormat.pdf => FinancialReportPdfGenerator.generate(report),
      ReportExportFormat.excel => Future.value(
        FinancialReportExcelGenerator.generate(report),
      ),
    };
  }

  /// Opens the platform save-file dialog (Android SAF / Windows Explorer)
  /// and writes the report directly. Returns the saved location string or null if cancelled.
  static Future<String?> saveToDevice(
    FinancialReportData report,
    ReportExportFormat format,
  ) async {
    final bytes = await buildBytes(report, format);
    final fileName = buildFileName(report, format);

    final uri = await FilePicker.saveFile(
      dialogTitle: 'Simpan Laporan Keuangan (${format.label})',
      fileName: fileName,
      bytes: bytes,
      mimeType: format.mimeType,
      windowsOptions: WindowsOptions(
        saveExtensions: [format.extension],
        enforceSaveExtension: true,
      ),
    );
    return uri?.toString();
  }

  /// Writes the report to temporary storage and opens the native share sheet
  /// (WhatsApp, Email, Google Drive, Excel/PDF viewer, etc.).
  static Future<void> shareReport(
    FinancialReportData report,
    ReportExportFormat format,
  ) async {
    final bytes = await buildBytes(report, format);
    final fileName = buildFileName(report, format);
    final tempDir = await getTemporaryDirectory();
    final file = File('${tempDir.path}${Platform.pathSeparator}$fileName');
    await file.writeAsBytes(bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: format.mimeType, name: fileName)],
        title: 'Laporan Keuangan Fotocopy Mbak Umi',
        text:
            'Laporan Keuangan Fotocopy Mbak Umi (${report.periodLabel}) - format ${format.label}.',
      ),
    );
  }

  /// Opens the PDF print/preview sheet for PDF reports.
  static Future<void> printPdf(FinancialReportData report) async {
    final bytes = await FinancialReportPdfGenerator.generate(report);
    await Printing.layoutPdf(
      name: buildFileName(report, ReportExportFormat.pdf),
      onLayout: (_) async => bytes,
    );
  }
}
