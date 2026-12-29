import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mba_umi_pos/app/theme/app_theme.dart';
import 'package:mba_umi_pos/core/database/app_database.dart';
import 'package:mba_umi_pos/features/auth/presentation/auth_controller.dart';
import 'package:mba_umi_pos/features/cashier/domain/sale_repository.dart';
import 'package:mba_umi_pos/features/cashier/domain/sale_request.dart';
import 'package:mba_umi_pos/features/cashier/presentation/cashier_page.dart';
import 'package:mba_umi_pos/features/cashier/presentation/cashier_providers.dart';
import 'package:mba_umi_pos/features/printer/data/thermal_printer_service.dart';
import 'package:mba_umi_pos/features/printer/domain/thermal_printer_models.dart';
import 'package:mba_umi_pos/features/printer/presentation/printer_providers.dart';
import 'package:mba_umi_pos/features/products/domain/product_draft.dart';
import 'package:mba_umi_pos/features/products/domain/product_repository.dart';
import 'package:mba_umi_pos/features/products/presentation/product_providers.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
  });

  testWidgets('cashier adds a product and updates the mobile cart summary', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final now = DateTime(2026, 12, 23);
    final record = ProductRecord(
      product: Product(
        id: 'product-1',
        sku: 'ATK-001',
        name: 'Kertas A4',
        itemType: 'barang',
        categoryId: 'category-1',
        unitId: 'unit-1',
        costPrice: 45000,
        salePrice: 55000,
        stock: 5,
        minimumStock: 1,
        active: true,
        createdAt: now,
        updatedAt: now,
      ),
      categoryName: 'ATK',
      unitName: 'lembar',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          productRepositoryProvider.overrideWithValue(
            _FakeProductRepository(record),
          ),
          authProvider.overrideWith(() => _FakeAuthController()),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const CashierPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Keranjang (0 item)'), findsOneWidget);
    await tester.tap(find.text('Kertas A4').first);
    await tester.pumpAndSettle();

    expect(find.text('Keranjang (1 item)'), findsOneWidget);
    expect(find.text('Rp 55.000'), findsWidgets);

    // Search box has no embedded scan icon; only the side Scan button remains
    final searchField = tester.widget<TextField>(
      find.widgetWithText(
        TextField,
        'Cari jasa fotocopy, barang, SKU, atau barcode...',
      ),
    );
    expect(searchField.decoration?.suffixIcon, isNull);

    // Scan menu adds another item to cart
    await tester.tap(find.text('Scan'));
    await tester.pumpAndSettle();
    expect(find.text('Scan Pesanan Kasir'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Kode Barcode / SKU'),
      'ATK-001',
    );
    await tester.tap(find.text('Gunakan Kode'));
    await tester.pumpAndSettle();

    expect(find.text('Keranjang (2 item)'), findsOneWidget);

    // Open mobile cart and tap Hapus to clear cart
    await tester.tap(find.text('Lihat Keranjang'));
    await tester.pumpAndSettle();
    expect(find.text('Hapus'), findsOneWidget);

    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(find.text('Keranjang masih kosong'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
    'checkout shows Transaksi Berhasil without auto-printing and waits for Print, PDF, or Transaksi Baru',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = AppDatabase(NativeDatabase.memory());
      final transport = _RecordingBluetoothTransport();
      final printerService = ThermalPrinterService(
        db,
        bluetoothTransport: transport,
      );
      await printerService.saveSettings(
        const ThermalPrinterSettings(
          connectionType: ThermalConnectionType.bluetooth,
          paperSize: ThermalPaperSize.mm58,
          printerName: 'RPP02N',
          bluetoothMac: 'AA:BB:CC:DD:EE:01',
          autoPrintAfterSale: true,
        ),
      );

      final now = DateTime(2026, 12, 29, 14, 30);
      final record = ProductRecord(
        product: Product(
          id: 'product-1',
          sku: 'JASA-FC',
          name: 'Fotocopy A4',
          itemType: 'jasa',
          categoryId: 'category-1',
          unitId: 'unit-1',
          costPrice: 150,
          salePrice: 300,
          stock: 0,
          minimumStock: 0,
          active: true,
          createdAt: now,
          updatedAt: now,
        ),
        categoryName: 'Fotocopy',
        unitName: 'lembar',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            productRepositoryProvider.overrideWithValue(
              _FakeProductRepository(record),
            ),
            saleRepositoryProvider.overrideWithValue(_FakeSaleRepository(now)),
            thermalPrinterServiceProvider.overrideWithValue(printerService),
            authProvider.overrideWith(() => _FakeAuthController()),
          ],
          child: MaterialApp(theme: AppTheme.light, home: const CashierPage()),
        ),
      );
      await tester.pumpAndSettle();

      // Add item, open mobile cart, open payment dialog, complete sale
      await tester.tap(find.text('Fotocopy A4').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lihat Keranjang'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bayar  •  F4'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Selesaikan Transaksi'));
      await tester.pumpAndSettle();

      // 1. Transaksi Berhasil appears immediately WITHOUT automatic printing
      expect(find.text('Transaksi Berhasil'), findsOneWidget);
      expect(transport.writtenPayloads, isEmpty);
      expect(find.text('Cetak Print (RPP02N)'), findsOneWidget);
      expect(find.text('Cetak PDF'), findsOneWidget);
      expect(find.text('Bagikan PDF'), findsOneWidget);
      expect(find.text('Transaksi Baru'), findsOneWidget);

      // 2. Tapping barrier outside does not dismiss while waiting for cashier
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('Transaksi Berhasil'), findsOneWidget);

      // 3. Cashier chooses Cetak Print manually -> sends 1 job and stays open
      await tester.tap(find.text('Cetak Print (RPP02N)'));
      await tester.pumpAndSettle();
      expect(transport.writtenPayloads, hasLength(1));
      expect(find.text('Transaksi Berhasil'), findsOneWidget);
      expect(find.text('Transaksi Baru'), findsOneWidget);

      // 4. Cashier taps Transaksi Baru -> closes dialog cleanly
      await tester.tap(find.text('Transaksi Baru'));
      await tester.pumpAndSettle();
      expect(find.text('Transaksi Berhasil'), findsNothing);
      expect(find.text('Keranjang (0 item)'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
      await db.close();
    },
  );
}

class _FakeAuthController extends AuthController {
  @override
  AuthState build() => const AuthState();

  @override
  Future<User> ensureActiveUser() async {
    final now = DateTime(2026, 12, 29);
    return User(
      id: 'owner-local',
      username: 'owner',
      displayName: 'Pemilik',
      passwordSalt: '',
      passwordHash: '',
      role: 'owner',
      active: true,
      createdAt: now,
      updatedAt: now,
    );
  }
}

class _FakeSaleRepository implements SaleRepository {
  _FakeSaleRepository(this.now);

  final DateTime now;

  @override
  Future<SaleReceipt> completeSale(SaleRequest request) async {
    return SaleReceipt(
      number: 'MU-261229-0099',
      subtotal: 300,
      total: 300,
      paid: request.amountTendered,
      change: request.amountTendered - 300,
      paymentMethod: request.paymentMethod,
      createdAt: now,
    );
  }
}

class _RecordingBluetoothTransport implements BluetoothPrinterTransport {
  final List<List<int>> writtenPayloads = [];

  @override
  Future<bool> get isPermissionGranted async => true;

  @override
  Future<bool> get isBluetoothEnabled async => true;

  @override
  Future<List<DiscoveredBluetoothPrinter>> pairedPrinters() async => const [
    DiscoveredBluetoothPrinter(name: 'RPP02N', mac: 'AA:BB:CC:DD:EE:01'),
  ];

  @override
  Future<bool> get connectionStatus async => true;

  @override
  Future<bool> connect(String macAddress) async => true;

  @override
  Future<bool> writeBytes(List<int> bytes) async {
    writtenPayloads.add(bytes);
    return true;
  }

  @override
  Future<bool> disconnect() async => true;
}

class _FakeProductRepository implements ProductRepository {
  _FakeProductRepository(this.record);

  final ProductRecord record;

  @override
  Future<void> createCategory(String name) async {}

  @override
  Future<ProductRecord?> findActiveProductByCode(String code) async => record;

  @override
  Future<List<Category>> getCategories() async => [];

  @override
  Future<List<Unit>> getUnits() async => [];

  @override
  Future<void> ensureDefaults() async {}

  @override
  Future<void> save(ProductDraft draft) async {}

  @override
  Future<void> setActive(String id, bool active) async {}

  @override
  Future<void> adjustStock({
    required String productId,
    required int quantityChange,
    required String reason,
    required String actorId,
  }) async {}

  @override
  Stream<List<ProductRecord>> watchProducts({
    required String search,
    required bool includeInactive,
  }) {
    final matches =
        search.isEmpty ||
        record.product.name.toLowerCase().contains(search.toLowerCase()) ||
        record.product.sku.toLowerCase().contains(search.toLowerCase());
    return Stream.value(matches ? [record] : []);
  }
}
