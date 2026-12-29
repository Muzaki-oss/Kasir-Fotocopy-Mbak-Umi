import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';

import '../../app/theme/app_theme.dart';
import '../../features/printer/data/esc_pos_receipt_builder.dart';
import '../../features/printer/data/thermal_printer_service.dart';
import '../../features/printer/domain/thermal_printer_models.dart';
import '../../features/printer/presentation/printer_providers.dart';

export '../../features/printer/domain/thermal_printer_models.dart'
    show
        ThermalConnectionType,
        ThermalPaperSize,
        ThermalPrinterSettings,
        ThermalReceiptData,
        ThermalReceiptItem;

class ThermalReceiptPrinter {
  ThermalReceiptPrinter._();

  static Future<Uint8List> buildPdf(
    ThermalReceiptData data, {
    ThermalPaperSize paperSize = ThermalPaperSize.mm58,
    ThermalPrinterSettings? settings,
  }) {
    final effective = (settings ?? const ThermalPrinterSettings()).copyWith(
      paperSize: paperSize,
    );
    return ThermalPrinterService.buildPdf(data, settings: effective);
  }

  static Future<void> printReceipt(
    ThermalReceiptData data, {
    ThermalPaperSize paperSize = ThermalPaperSize.mm58,
    ThermalPrinterSettings? settings,
  }) async {
    await Printing.layoutPdf(
      name: 'Struk-${data.number}',
      format: paperSize.format,
      onLayout: (_) => buildPdf(data, paperSize: paperSize, settings: settings),
    );
  }

  static Future<void> shareReceipt(
    ThermalReceiptData data, {
    ThermalPaperSize paperSize = ThermalPaperSize.mm58,
    ThermalPrinterSettings? settings,
  }) async {
    final bytes = await buildPdf(
      data,
      paperSize: paperSize,
      settings: settings,
    );
    await Printing.sharePdf(bytes: bytes, filename: 'Struk-${data.number}.pdf');
  }

  static Future<void> showPrintDialog(
    BuildContext context,
    ThermalReceiptData data,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => _ThermalPrintSheet(data: data),
    );
  }
}

class _ThermalPrintSheet extends ConsumerStatefulWidget {
  const _ThermalPrintSheet({required this.data});

  final ThermalReceiptData data;

  @override
  ConsumerState<_ThermalPrintSheet> createState() => _ThermalPrintSheetState();
}

class _ThermalPrintSheetState extends ConsumerState<_ThermalPrintSheet> {
  ThermalPaperSize? _paperOverride;
  bool _busy = false;
  bool _showTextPreview = false;

  ThermalPrinterSettings _effectiveSettings(ThermalPrinterSettings base) {
    if (_paperOverride == null) return base;
    return base.copyWith(paperSize: _paperOverride);
  }

  Future<void> _printDirect(ThermalPrinterSettings settings) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(thermalPrinterServiceProvider)
          .printDirect(widget.data, overrideSettings: settings);
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Struk ${widget.data.number} berhasil dicetak ke ${settings.targetLabel}.',
            ),
          ),
        );
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              error.toString().replaceFirst('FormatException: ', ''),
            ),
          ),
        );
    }
  }

  Future<void> _runFallback(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Gagal mencetak struk: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(thermalPrinterSettingsProvider);
    final baseSettings =
        settingsAsync.asData?.value ?? const ThermalPrinterSettings();
    final settings = _effectiveSettings(baseSettings);
    final configured = settings.isConfigured;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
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
                TextButton.icon(
                  onPressed: _busy
                      ? null
                      : () {
                          Navigator.pop(context);
                          context.go('/printer');
                        },
                  icon: const Icon(Icons.settings_outlined, size: 17),
                  label: const Text('Atur Printer'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            // Active Printer Card
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: configured
                    ? AppTheme.green.withValues(alpha: 0.08)
                    : const Color(0xFFFEF3C7).withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: configured
                      ? AppTheme.green.withValues(alpha: 0.35)
                      : AppTheme.gold.withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    configured
                        ? switch (settings.connectionType) {
                            ThermalConnectionType.bluetooth =>
                              Icons.bluetooth_connected_rounded,
                            ThermalConnectionType.network => Icons.wifi_rounded,
                            ThermalConnectionType.system => Icons.usb_rounded,
                          }
                        : Icons.print_disabled_outlined,
                    color: configured
                        ? AppTheme.green
                        : const Color(0xFFB45309),
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          configured
                              ? '${settings.connectionType.label} • ${settings.targetLabel}'
                              : 'Printer Thermal Belum Diatur',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                            color: AppTheme.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          configured
                              ? 'Siap cetak langsung format ESC/POS (${settings.paperSize.label})'
                              : 'Pilih printer Bluetooth / Wi-Fi / USB untuk cetak 1 ketuk',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppTheme.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Ukuran Kertas Thermal',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: AppTheme.ink,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () =>
                      setState(() => _showTextPreview = !_showTextPreview),
                  child: Text(
                    _showTextPreview ? 'Tutup Pratinjau' : 'Pratinjau Struk',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                for (final size in ThermalPaperSize.values) ...[
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => setState(() => _paperOverride = size),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: settings.paperSize == size
                              ? const Color(0xFFE6F0FA)
                              : AppTheme.softFill,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: settings.paperSize == size
                                ? AppTheme.brandBlue
                                : AppTheme.cardBorder,
                            width: settings.paperSize == size ? 1.8 : 1,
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
                                color: settings.paperSize == size
                                    ? AppTheme.brandBlue
                                    : AppTheme.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              size.description,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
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
            if (_showTextPreview) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.cardBorder),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Text(
                    EscPosReceiptBuilder.buildTextPreview(
                      widget.data,
                      settings: settings,
                    ),
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11.5,
                      height: 1.35,
                      color: AppTheme.ink,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (configured) ...[
              FilledButton.icon(
                onPressed: _busy ? null : () => _printDirect(settings),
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
                  _busy
                      ? 'Mengirim ke printer...'
                      : 'Cetak Langsung (${settings.targetLabel})',
                ),
              ),
              const SizedBox(height: 10),
            ] else ...[
              FilledButton.icon(
                onPressed: _busy
                    ? null
                    : () {
                        Navigator.pop(context);
                        context.go('/printer');
                      },
                icon: const Icon(Icons.bluetooth_searching_rounded, size: 19),
                label: const Text('Hubungkan Printer Thermal'),
              ),
              const SizedBox(height: 10),
            ],
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _runFallback(
                            () => ThermalReceiptPrinter.printReceipt(
                              widget.data,
                              paperSize: settings.paperSize,
                              settings: settings,
                            ),
                          ),
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                    label: const Text('Cetak PDF'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _runFallback(
                            () => ThermalReceiptPrinter.shareReceipt(
                              widget.data,
                              paperSize: settings.paperSize,
                              settings: settings,
                            ),
                          ),
                    icon: const Icon(Icons.share_outlined, size: 17),
                    label: const Text('Bagikan PDF'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
