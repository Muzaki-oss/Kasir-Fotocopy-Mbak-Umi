import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:printing/printing.dart';

import '../../../core/database/app_database.dart';
import '../domain/thermal_printer_models.dart';
import 'esc_pos_receipt_builder.dart';

class DiscoveredBluetoothPrinter {
  const DiscoveredBluetoothPrinter({required this.name, required this.mac});

  final String name;
  final String mac;
}

class DiscoveredSystemPrinter {
  const DiscoveredSystemPrinter({
    required this.name,
    required this.url,
    required this.isDefault,
    required this.isAvailable,
  });

  final String name;
  final String url;
  final bool isDefault;
  final bool isAvailable;
}

abstract class BluetoothPrinterTransport {
  Future<bool> get isPermissionGranted;
  Future<bool> get isBluetoothEnabled;
  Future<List<DiscoveredBluetoothPrinter>> pairedPrinters();
  Future<bool> get connectionStatus;
  Future<bool> connect(String macAddress);
  Future<bool> writeBytes(List<int> bytes);
  Future<bool> disconnect();
}

class _PrintBluetoothThermalTransport implements BluetoothPrinterTransport {
  const _PrintBluetoothThermalTransport();

  @override
  Future<bool> get isPermissionGranted =>
      PrintBluetoothThermal.isPermissionBluetoothGranted;

  @override
  Future<bool> get isBluetoothEnabled => PrintBluetoothThermal.bluetoothEnabled;

  @override
  Future<List<DiscoveredBluetoothPrinter>> pairedPrinters() async {
    final list = await PrintBluetoothThermal.pairedBluetooths;
    return list
        .map(
          (info) => DiscoveredBluetoothPrinter(
            name: info.name.trim().isEmpty ? info.macAdress : info.name,
            mac: info.macAdress,
          ),
        )
        .toList();
  }

  @override
  Future<bool> get connectionStatus => PrintBluetoothThermal.connectionStatus;

  @override
  Future<bool> connect(String macAddress) =>
      PrintBluetoothThermal.connect(macPrinterAddress: macAddress);

  @override
  Future<bool> writeBytes(List<int> bytes) =>
      PrintBluetoothThermal.writeBytes(bytes);

  @override
  Future<bool> disconnect() => PrintBluetoothThermal.disconnect;
}

class ThermalPrinterService {
  ThermalPrinterService(
    this._database, {
    BluetoothPrinterTransport? bluetoothTransport,
  }) : _bluetooth =
           bluetoothTransport ?? const _PrintBluetoothThermalTransport();

  final AppDatabase _database;
  final BluetoothPrinterTransport _bluetooth;
  String? _connectedBluetoothMac;

  static const _settingsKey = 'thermal_printer_settings';

  Future<ThermalPrinterSettings> loadSettings() async {
    final row = await (_database.select(
      _database.appSettings,
    )..where((s) => s.key.equals(_settingsKey))).getSingleOrNull();
    if (row == null || row.value.trim().isEmpty) {
      return const ThermalPrinterSettings();
    }
    try {
      return ThermalPrinterSettings.decode(row.value);
    } catch (_) {
      return const ThermalPrinterSettings();
    }
  }

  Stream<ThermalPrinterSettings> watchSettings() {
    return (_database.select(
      _database.appSettings,
    )..where((s) => s.key.equals(_settingsKey))).watchSingleOrNull().map((row) {
      if (row == null || row.value.trim().isEmpty) {
        return const ThermalPrinterSettings();
      }
      try {
        return ThermalPrinterSettings.decode(row.value);
      } catch (_) {
        return const ThermalPrinterSettings();
      }
    });
  }

  Future<void> saveSettings(ThermalPrinterSettings settings) async {
    await _database
        .into(_database.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            key: _settingsKey,
            value: settings.encode(),
            updatedAt: DateTime.now(),
          ),
        );
  }

  Future<List<DiscoveredBluetoothPrinter>> scanPairedBluetoothPrinters() async {
    final granted = await _bluetooth.isPermissionGranted;
    if (!granted) {
      throw const FormatException(
        'Izin Bluetooth belum diberikan. Aktifkan izin Perangkat Terdekat / Bluetooth di pengaturan.',
      );
    }
    final enabled = await _bluetooth.isBluetoothEnabled;
    if (!enabled) {
      throw const FormatException(
        'Bluetooth perangkat belum aktif. Nyalakan Bluetooth terlebih dahulu.',
      );
    }
    return _bluetooth.pairedPrinters();
  }

  Future<bool> isBluetoothConnected() async {
    try {
      return await _bluetooth.connectionStatus;
    } catch (_) {
      return false;
    }
  }

  Future<void> disconnectBluetooth() async {
    _connectedBluetoothMac = null;
    try {
      await _bluetooth.disconnect();
    } catch (_) {}
  }

  Future<List<DiscoveredSystemPrinter>> listSystemPrinters() async {
    final info = await Printing.info();
    if (!info.canListPrinters) return const [];
    final printers = await Printing.listPrinters();
    return printers
        .map(
          (p) => DiscoveredSystemPrinter(
            name: p.name,
            url: p.url,
            isDefault: p.isDefault,
            isAvailable: p.isAvailable,
          ),
        )
        .toList();
  }

  /// Directly prints [data] to the configured thermal printer without
  /// showing a system dialog (uses ESC/POS over Bluetooth/TCP, or directPrintPdf
  /// for system Windows/USB drivers).
  Future<void> printDirect(
    ThermalReceiptData data, {
    ThermalPrinterSettings? overrideSettings,
  }) async {
    final settings = overrideSettings ?? await loadSettings();
    if (!settings.isConfigured) {
      throw const FormatException(
        'Printer thermal belum dipilih. Silakan atur printer terlebih dahulu.',
      );
    }

    switch (settings.connectionType) {
      case ThermalConnectionType.bluetooth:
        final bytes = EscPosReceiptBuilder.buildReceiptBytes(
          data,
          settings: settings,
        );
        await _writeBluetoothBytes(settings.bluetoothMac, bytes);
      case ThermalConnectionType.network:
        final bytes = EscPosReceiptBuilder.buildReceiptBytes(
          data,
          settings: settings,
        );
        await _writeNetworkBytes(
          settings.networkHost,
          settings.networkPort,
          bytes,
        );
      case ThermalConnectionType.system:
        await _printSystemDirect(data, settings);
    }
  }

  Future<void> printTestPage({ThermalPrinterSettings? overrideSettings}) async {
    final settings = overrideSettings ?? await loadSettings();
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
    await printDirect(sample, overrideSettings: settings);
  }

  Future<void> _writeBluetoothBytes(String mac, Uint8List bytes) async {
    final normalizedMac = mac.trim();
    if (normalizedMac.isEmpty) {
      throw const FormatException('Alamat MAC printer Bluetooth kosong.');
    }

    final granted = await _bluetooth.isPermissionGranted;
    if (!granted) {
      throw const FormatException(
        'Izin Bluetooth ditolak. Berikan izin Perangkat Terdekat untuk mencetak.',
      );
    }
    final enabled = await _bluetooth.isBluetoothEnabled;
    if (!enabled) {
      throw const FormatException(
        'Bluetooth tidak aktif. Nyalakan Bluetooth di HP terlebih dahulu.',
      );
    }

    if (_connectedBluetoothMac != normalizedMac) {
      if (_connectedBluetoothMac != null) {
        await disconnectBluetooth();
      }
      final connected = await _bluetooth.connect(normalizedMac);
      if (!connected) {
        throw const FormatException(
          'Gagal terhubung ke printer Bluetooth. Pastikan printer menyala & berada dalam jangkauan.',
        );
      }
      _connectedBluetoothMac = normalizedMac;
    }

    // IMPORTANT: Pass a regular List<int> (ArrayList<Integer>), NOT Uint8List
    // (byte[]), because PrintBluetoothThermalPlugin.kt checks `as? List<Int>`
    // and prepends a newline on every writeBytes call.
    final payload = List<int>.from(bytes, growable: false);
    var ok = await _bluetooth.writeBytes(payload);
    if (!ok) {
      // Stale RFCOMM socket recovery: reconnect once and retry
      await disconnectBluetooth();
      final reconnected = await _bluetooth.connect(normalizedMac);
      if (reconnected) {
        _connectedBluetoothMac = normalizedMac;
        ok = await _bluetooth.writeBytes(payload);
      }
    }
    if (!ok) {
      _connectedBluetoothMac = null;
      throw const FormatException(
        'Gagal mengirim data cetak ke printer Bluetooth. Pastikan printer aktif & tidak terhubung ke perangkat lain.',
      );
    }
  }

  Future<void> _writeNetworkBytes(
    String host,
    int port,
    Uint8List bytes,
  ) async {
    final cleanHost = host.trim();
    if (cleanHost.isEmpty) {
      throw const FormatException('Alamat IP printer Wi-Fi/LAN wajib diisi.');
    }
    if (port <= 0 || port > 65535) {
      throw const FormatException('Port printer tidak valid (default: 9100).');
    }

    Socket? socket;
    try {
      socket = await Socket.connect(
        cleanHost,
        port,
        timeout: const Duration(seconds: 4),
      );
      socket.add(bytes);
      await socket.flush();
    } on SocketException catch (e) {
      throw FormatException(
        'Tidak dapat terhubung ke printer $cleanHost:$port (${e.message}).',
      );
    } finally {
      await socket?.close();
    }
  }

  Future<void> _printSystemDirect(
    ThermalReceiptData data,
    ThermalPrinterSettings settings,
  ) async {
    final printers = await Printing.listPrinters();
    final target = printers
        .where(
          (p) =>
              p.url == settings.systemPrinterUrl ||
              p.name == settings.printerName,
        )
        .firstOrNull;
    if (target == null) {
      throw const FormatException(
        'Printer sistem tidak ditemukan. Periksa koneksi kabel USB atau pilih ulang printer.',
      );
    }
    final ok = await Printing.directPrintPdf(
      printer: target,
      name: 'Struk-${data.number}',
      format: settings.paperSize.format,
      usePrinterSettings: true,
      onLayout: (_) => buildPdf(data, settings: settings),
    );
    if (!ok) {
      throw const FormatException('Pencetakan dibatalkan atau gagal.');
    }
  }

  static Future<Uint8List> buildPdf(
    ThermalReceiptData data, {
    ThermalPrinterSettings settings = const ThermalPrinterSettings(),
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

    final is58 = settings.paperSize == ThermalPaperSize.mm58;
    final titleSize = is58 ? 11.0 : 13.0;
    final bodySize = is58 ? 8.0 : 9.5;
    final smallSize = is58 ? 7.0 : 8.5;

    final pageFormat = settings.paperSize.format.copyWith(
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

    final storeName = settings.storeName.trim().isEmpty
        ? 'FOTOCOPY MBAK UMI'
        : settings.storeName.trim();

    doc.addPage(
      pw.Page(
        pageFormat: pageFormat,
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Text(
              storeName,
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                fontSize: titleSize,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            if (settings.storeSubtitle.trim().isNotEmpty) ...[
              pw.SizedBox(height: 2),
              pw.Text(
                settings.storeSubtitle.trim(),
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(fontSize: smallSize),
              ),
            ],
            if (settings.storeAddress.trim().isNotEmpty) ...[
              pw.SizedBox(height: 1),
              pw.Text(
                settings.storeAddress.trim(),
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(fontSize: smallSize),
              ),
            ],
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
            if (settings.footerNote.trim().isNotEmpty)
              pw.Text(
                settings.footerNote.trim(),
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
}
