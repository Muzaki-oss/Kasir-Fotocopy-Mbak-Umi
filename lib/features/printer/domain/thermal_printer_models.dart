import 'dart:convert';

import 'package:pdf/pdf.dart';

enum ThermalPaperSize {
  mm58('58 mm', 'Printer mini / portable (32 kol)', PdfPageFormat.roll57, 32),
  mm80('80 mm', 'Printer kasir standar (48 kol)', PdfPageFormat.roll80, 48);

  const ThermalPaperSize(
    this.label,
    this.description,
    this.format,
    this.columns,
  );

  final String label;
  final String description;
  final PdfPageFormat format;
  final int columns;

  static ThermalPaperSize fromName(String? value) {
    return ThermalPaperSize.values.firstWhere(
      (e) => e.name == value,
      orElse: () => ThermalPaperSize.mm58,
    );
  }
}

enum ThermalConnectionType {
  bluetooth('Bluetooth', 'Printer thermal portable/HP'),
  network('Wi-Fi / LAN', 'Printer jaringan TCP port 9100'),
  system('Printer Sistem', 'Printer USB/Driver Windows');

  const ThermalConnectionType(this.label, this.description);

  final String label;
  final String description;

  static ThermalConnectionType fromName(String? value) {
    return ThermalConnectionType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => ThermalConnectionType.bluetooth,
    );
  }
}

class ThermalPrinterSettings {
  const ThermalPrinterSettings({
    this.connectionType = ThermalConnectionType.bluetooth,
    this.paperSize = ThermalPaperSize.mm58,
    this.printerName = '',
    this.bluetoothMac = '',
    this.networkHost = '',
    this.networkPort = 9100,
    this.systemPrinterUrl = '',
    this.autoPrintAfterSale = false,
    this.autoCut = false,
    this.openCashDrawer = false,
    this.storeName = 'FOTOCOPY MBAK UMI',
    this.storeSubtitle = 'Fotocopy, Print & Alat Tulis Kantor',
    this.storeAddress = '',
    this.footerNote = 'Terima kasih atas kunjungan Anda!',
  });

  final ThermalConnectionType connectionType;
  final ThermalPaperSize paperSize;
  final String printerName;
  final String bluetoothMac;
  final String networkHost;
  final int networkPort;
  final String systemPrinterUrl;
  final bool autoPrintAfterSale;
  final bool autoCut;
  final bool openCashDrawer;
  final String storeName;
  final String storeSubtitle;
  final String storeAddress;
  final String footerNote;

  bool get isConfigured {
    return switch (connectionType) {
      ThermalConnectionType.bluetooth => bluetoothMac.trim().isNotEmpty,
      ThermalConnectionType.network => networkHost.trim().isNotEmpty,
      ThermalConnectionType.system => systemPrinterUrl.trim().isNotEmpty,
    };
  }

  String get targetLabel {
    if (!isConfigured) return 'Belum dipilih';
    if (printerName.trim().isNotEmpty) return printerName.trim();
    return switch (connectionType) {
      ThermalConnectionType.bluetooth => bluetoothMac.trim(),
      ThermalConnectionType.network => '${networkHost.trim()}:$networkPort',
      ThermalConnectionType.system => systemPrinterUrl.trim(),
    };
  }

  ThermalPrinterSettings copyWith({
    ThermalConnectionType? connectionType,
    ThermalPaperSize? paperSize,
    String? printerName,
    String? bluetoothMac,
    String? networkHost,
    int? networkPort,
    String? systemPrinterUrl,
    bool? autoPrintAfterSale,
    bool? autoCut,
    bool? openCashDrawer,
    String? storeName,
    String? storeSubtitle,
    String? storeAddress,
    String? footerNote,
  }) {
    return ThermalPrinterSettings(
      connectionType: connectionType ?? this.connectionType,
      paperSize: paperSize ?? this.paperSize,
      printerName: printerName ?? this.printerName,
      bluetoothMac: bluetoothMac ?? this.bluetoothMac,
      networkHost: networkHost ?? this.networkHost,
      networkPort: networkPort ?? this.networkPort,
      systemPrinterUrl: systemPrinterUrl ?? this.systemPrinterUrl,
      autoPrintAfterSale: autoPrintAfterSale ?? this.autoPrintAfterSale,
      autoCut: autoCut ?? this.autoCut,
      openCashDrawer: openCashDrawer ?? this.openCashDrawer,
      storeName: storeName ?? this.storeName,
      storeSubtitle: storeSubtitle ?? this.storeSubtitle,
      storeAddress: storeAddress ?? this.storeAddress,
      footerNote: footerNote ?? this.footerNote,
    );
  }

  Map<String, dynamic> toJson() => {
    'connectionType': connectionType.name,
    'paperSize': paperSize.name,
    'printerName': printerName,
    'bluetoothMac': bluetoothMac,
    'networkHost': networkHost,
    'networkPort': networkPort,
    'systemPrinterUrl': systemPrinterUrl,
    'autoPrintAfterSale': autoPrintAfterSale,
    'autoCut': autoCut,
    'openCashDrawer': openCashDrawer,
    'storeName': storeName,
    'storeSubtitle': storeSubtitle,
    'storeAddress': storeAddress,
    'footerNote': footerNote,
  };

  String encode() => jsonEncode(toJson());

  factory ThermalPrinterSettings.decode(String raw) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return ThermalPrinterSettings(
      connectionType: ThermalConnectionType.fromName(
        map['connectionType'] as String?,
      ),
      paperSize: ThermalPaperSize.fromName(map['paperSize'] as String?),
      printerName: (map['printerName'] as String?) ?? '',
      bluetoothMac: (map['bluetoothMac'] as String?) ?? '',
      networkHost: (map['networkHost'] as String?) ?? '',
      networkPort: (map['networkPort'] as num?)?.toInt() ?? 9100,
      systemPrinterUrl: (map['systemPrinterUrl'] as String?) ?? '',
      autoPrintAfterSale: (map['autoPrintAfterSale'] as bool?) ?? false,
      autoCut: (map['autoCut'] as bool?) ?? false,
      openCashDrawer: (map['openCashDrawer'] as bool?) ?? false,
      storeName: (map['storeName'] as String?) ?? 'FOTOCOPY MBAK UMI',
      storeSubtitle:
          (map['storeSubtitle'] as String?) ??
          'Fotocopy, Print & Alat Tulis Kantor',
      storeAddress: (map['storeAddress'] as String?) ?? '',
      footerNote:
          (map['footerNote'] as String?) ?? 'Terima kasih atas kunjungan Anda!',
    );
  }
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
