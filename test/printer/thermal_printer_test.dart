import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mba_umi_pos/app/theme/app_theme.dart';
import 'package:mba_umi_pos/core/database/app_database.dart';
import 'package:mba_umi_pos/features/printer/data/esc_pos_receipt_builder.dart';
import 'package:mba_umi_pos/features/printer/data/thermal_printer_service.dart';
import 'package:mba_umi_pos/features/printer/domain/thermal_printer_models.dart';
import 'package:mba_umi_pos/features/printer/presentation/printer_providers.dart';
import 'package:mba_umi_pos/features/printer/presentation/printer_settings_page.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
  });

  final sampleReceipt = ThermalReceiptData(
    number: 'MU-261229-0042',
    createdAt: DateTime(2026, 12, 29, 12, 45),
    cashierName: 'Mbak Umi',
    paymentMethod: 'Tunai',
    subtotal: 26000,
    total: 26000,
    paid: 50000,
    change: 24000,
    items: const [
      ThermalReceiptItem(
        name: 'Fotocopy Kertas A4 Bolak-Balik Hitam Putih',
        quantity: 40,
        unitPrice: 500,
        lineTotal: 20000,
      ),
      ThermalReceiptItem(
        name: 'Jilid Lakban',
        quantity: 1,
        unitPrice: 6000,
        lineTotal: 6000,
      ),
    ],
  );

  test(
    'EscPosReceiptBuilder formats 58mm and 80mm commands and respects widths',
    () {
      const settings58 = ThermalPrinterSettings(
        paperSize: ThermalPaperSize.mm58,
        autoCut: true,
        openCashDrawer: true,
      );
      final bytes58 = EscPosReceiptBuilder.buildReceiptBytes(
        sampleReceipt,
        settings: settings58,
      );

      // ESC @ init at start
      expect(bytes58.take(2).toList(), [0x1B, 0x40]);
      // Drawer kick command ESC p 0 25 250 present
      expect(
        bytes58.any(
          (b) => b == 0x1B,
        ), // ESC present; also verify exact sequence
        isTrue,
      );
      final hexStr = bytes58
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      expect(hexStr, contains('1b700019fa')); // ESC p 0 25 250
      expect(hexStr, contains('1d564200')); // GS V B 0 auto-cut

      final ascii58 = ascii.decode(
        bytes58.where((b) => b == 0x0A || (b >= 0x20 && b <= 0x7E)).toList(),
      );
      expect(ascii58, contains('FOTOCOPY MBAK UMI'));
      expect(ascii58, contains('MU-261229-0042'));
      expect(ascii58, contains('Rp 26.000'));
      expect(ascii58, contains('Rp 24.000'));

      final preview58 = EscPosReceiptBuilder.buildTextPreview(
        sampleReceipt,
        settings: settings58,
      );
      for (final line in preview58.split('\n')) {
        expect(line.length, lessThanOrEqualTo(32));
      }

      const settings80 = ThermalPrinterSettings(
        paperSize: ThermalPaperSize.mm80,
      );
      final preview80 = EscPosReceiptBuilder.buildTextPreview(
        sampleReceipt,
        settings: settings80,
      );
      for (final line in preview80.split('\n')) {
        expect(line.length, lessThanOrEqualTo(48));
      }
      expect(preview80, contains('-' * 48));
    },
  );

  test(
    'ThermalPrinterService persists settings in SQLite and prints via TCP socket',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final service = ThermalPrinterService(db);

      // Default before saving
      final initial = await service.loadSettings();
      expect(initial.isConfigured, isFalse);
      expect(initial.paperSize, ThermalPaperSize.mm58);

      // Start local mock network thermal printer on loopback ephemeral port
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final receivedBytes = <int>[];
      final serverDone = server.first.then((socket) async {
        await for (final chunk in socket) {
          receivedBytes.addAll(chunk);
        }
        await socket.close();
      });

      final saved = ThermalPrinterSettings(
        connectionType: ThermalConnectionType.network,
        paperSize: ThermalPaperSize.mm80,
        printerName: 'Kasir LAN',
        networkHost: server.address.address,
        networkPort: server.port,
        autoPrintAfterSale: true,
        autoCut: true,
        storeName: 'MBAK UMI TEST',
      );
      await service.saveSettings(saved);

      final reloaded = await service.loadSettings();
      expect(reloaded.isConfigured, isTrue);
      expect(reloaded.connectionType, ThermalConnectionType.network);
      expect(reloaded.paperSize, ThermalPaperSize.mm80);
      expect(reloaded.autoPrintAfterSale, isTrue);
      expect(reloaded.storeName, 'MBAK UMI TEST');

      await service.printDirect(sampleReceipt);
      await serverDone;

      expect(receivedBytes, isNotEmpty);
      expect(receivedBytes.take(2).toList(), [0x1B, 0x40]);
    },
  );

  testWidgets('PrinterSettingsPage renders cleanly on narrow mobile phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final service = ThermalPrinterService(db);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [thermalPrinterServiceProvider.overrideWithValue(service)],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const PrinterSettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Printer Thermal'), findsOneWidget);
    expect(find.text('Printer Belum Dipilih'), findsOneWidget);

    // Switch to Wi-Fi / LAN tab and fill IP address
    await tester.tap(find.text('Wi-Fi / LAN'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Alamat IP Printer'),
      '192.168.1.55',
    );
    await tester.pumpAndSettle();

    expect(find.text('192.168.1.55'), findsWidgets);

    // Scroll down to live receipt preview section
    await tester.scrollUntilVisible(
      find.text('Pratinjau Struk Thermal'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Pratinjau Struk Thermal'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test(
    'ThermalPrinterService sends List<int> (not Uint8List) to Bluetooth and recovers stale socket',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final transport = _FakeBluetoothPrinterTransport();
      final service = ThermalPrinterService(db, bluetoothTransport: transport);

      const settings = ThermalPrinterSettings(
        connectionType: ThermalConnectionType.bluetooth,
        paperSize: ThermalPaperSize.mm58,
        printerName: 'RPP02N',
        bluetoothMac: 'AA:BB:CC:DD:EE:01',
      );
      await service.saveSettings(settings);

      // 1. Normal print: connects once, sends single List<int> payload (not Uint8List)
      await service.printDirect(sampleReceipt);
      expect(transport.connectCalls, ['AA:BB:CC:DD:EE:01']);
      expect(transport.disconnectCount, 0);
      expect(transport.writtenPayloads, hasLength(1));
      final firstPayload = transport.writtenPayloads.single;
      expect(firstPayload, isNot(isA<Uint8List>()));
      expect(firstPayload.take(2).toList(), [0x1B, 0x40]);

      // 2. Second print to same MAC reuses connection
      await service.printDirect(sampleReceipt);
      expect(transport.connectCalls, ['AA:BB:CC:DD:EE:01']);
      expect(transport.writtenPayloads, hasLength(2));

      // 3. Stale socket: first write returns false -> disconnects, reconnects, retries once
      transport.writeResults = [false, true];
      await service.printDirect(sampleReceipt);
      expect(transport.disconnectCount, 1);
      expect(transport.connectCalls, [
        'AA:BB:CC:DD:EE:01',
        'AA:BB:CC:DD:EE:01',
      ]);
      expect(transport.writtenPayloads, hasLength(4));

      // 4. Switching MAC disconnects previous printer before connecting new MAC
      await service.printDirect(
        sampleReceipt,
        overrideSettings: settings.copyWith(bluetoothMac: '11:22:33:44:55:66'),
      );
      expect(transport.disconnectCount, 2);
      expect(transport.connectCalls.last, '11:22:33:44:55:66');

      // 5. Double failure throws FormatException and resets cached MAC
      transport.writeResults = [false, false];
      await expectLater(
        service.printDirect(
          sampleReceipt,
          overrideSettings: settings.copyWith(
            bluetoothMac: '11:22:33:44:55:66',
          ),
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('Gagal mengirim data cetak ke printer Bluetooth'),
          ),
        ),
      );
      expect(transport.disconnectCount, 3);
    },
  );
}

class _FakeBluetoothPrinterTransport implements BluetoothPrinterTransport {
  bool permissionGranted = true;
  bool bluetoothEnabled = true;
  bool connectResult = true;
  List<bool> writeResults = [];
  final List<String> connectCalls = [];
  int disconnectCount = 0;
  final List<List<int>> writtenPayloads = [];

  @override
  Future<bool> get isPermissionGranted async => permissionGranted;

  @override
  Future<bool> get isBluetoothEnabled async => bluetoothEnabled;

  @override
  Future<List<DiscoveredBluetoothPrinter>> pairedPrinters() async => const [
    DiscoveredBluetoothPrinter(name: 'RPP02N', mac: 'AA:BB:CC:DD:EE:01'),
  ];

  @override
  Future<bool> get connectionStatus async => connectCalls.isNotEmpty;

  @override
  Future<bool> connect(String macAddress) async {
    connectCalls.add(macAddress);
    return connectResult;
  }

  @override
  Future<bool> writeBytes(List<int> bytes) async {
    writtenPayloads.add(bytes);
    if (writeResults.isNotEmpty) {
      return writeResults.removeAt(0);
    }
    return true;
  }

  @override
  Future<bool> disconnect() async {
    disconnectCount += 1;
    return true;
  }
}
