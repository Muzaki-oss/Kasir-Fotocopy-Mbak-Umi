import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mba_umi_pos/app/router/app_router.dart';
import 'package:mba_umi_pos/app/theme/app_theme.dart';
import 'package:mba_umi_pos/core/database/app_database.dart';
import 'package:mba_umi_pos/features/auth/presentation/auth_controller.dart';
import 'package:mba_umi_pos/features/dashboard/data/dashboard_providers.dart';
import 'package:mba_umi_pos/features/dashboard/presentation/dashboard_page.dart';
import 'package:mba_umi_pos/core/printing/thermal_receipt_printer.dart';
import 'package:mba_umi_pos/features/transactions/domain/transaction_repository.dart';
import 'package:mba_umi_pos/features/transactions/presentation/transaction_providers.dart';
import 'package:mba_umi_pos/features/transactions/presentation/transactions_page.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
  });

  testWidgets('navigation stays available across routes and breakpoints', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = createAppRouter(initialLocation: '/transactions');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_FakeAuthController.new),
          transactionRepositoryProvider.overrideWithValue(
            _FakeTransactionRepository(),
          ),
        ],
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Riwayat Transaksi'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Transaksi'), findsOneWidget);

    tester.view.physicalSize = const Size(1100, 800);
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Produk & Stok'), findsOneWidget);
    expect(find.text('Transaksi'), findsWidgets);
    expect(find.byIcon(Icons.logout), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    router.dispose();
  });

  testWidgets('dashboard renders without horizontal overflow on narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const summary = DashboardSummary(
      revenue: 1250000,
      estimatedProfit: 450000,
      completedCount: 18,
      cancelledCount: 1,
      itemsSold: 95,
      activeProductCount: 12,
      lowStockCount: 2,
      revenueByPaymentMethod: {
        'Tunai': 900000,
        'Transfer': 150000,
        'QRIS': 200000,
      },
      recentSales: [],
      lowStockProducts: [],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_FakeAuthController.new),
          dashboardSummaryProvider(
            DashboardPeriod.today,
          ).overrideWith((ref) => Stream.value(summary)),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const DashboardPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Omzet Penjualan'), findsOneWidget);
    expect(find.text('Scan Pesanan Kasir'), findsOneWidget);
    expect(find.text('Scan Input Barang'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('router opens on splash screen without login', () {
    final router = createAppRouter();
    expect(router.routeInformationProvider.value.uri.path, '/splash');
    router.dispose();
  });

  test('thermal receipt printer generates 58mm and 80mm PDFs', () async {
    final data = ThermalReceiptData(
      number: 'MU-261223-0001',
      createdAt: DateTime(2026, 12, 23, 19, 30),
      cashierName: 'Pemilik',
      paymentMethod: 'Tunai',
      subtotal: 15000,
      total: 15000,
      paid: 20000,
      change: 5000,
      items: const [
        ThermalReceiptItem(
          name: 'Fotocopy A4 B/W',
          quantity: 50,
          unitPrice: 300,
          lineTotal: 15000,
        ),
      ],
    );

    final pdf58 = await ThermalReceiptPrinter.buildPdf(
      data,
      paperSize: ThermalPaperSize.mm58,
    );
    final pdf80 = await ThermalReceiptPrinter.buildPdf(
      data,
      paperSize: ThermalPaperSize.mm80,
    );

    expect(pdf58, isNotEmpty);
    expect(pdf80, isNotEmpty);
  });

  testWidgets('transactions 3-dot menu opens Rincian and Batalkan cleanly', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final now = DateTime(2026, 12, 23, 19, 15);
    final sale = Sale(
      id: 'sale-1',
      number: 'MU-261223-TEST',
      createdBy: 'owner-local',
      subtotal: 10000,
      discountTotal: 0,
      total: 10000,
      paid: 20000,
      change: 10000,
      paymentMethod: 'Tunai',
      status: 'completed',
      createdAt: now,
    );
    final items = [
      const SaleItem(
        id: 'item-1',
        saleId: 'sale-1',
        productId: 'prod-1',
        productName: 'Fotocopy A4',
        sku: 'FC-A4',
        quantity: 20,
        unitPrice: 500,
        unitCost: 200,
        lineTotal: 10000,
        totalCost: 4000,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_FakeAuthController.new),
          transactionRepositoryProvider.overrideWithValue(
            _FakeTransactionRepository(
              records: [TransactionRecord(sale: sale, cashierName: 'Pemilik')],
              items: items,
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const TransactionsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open 3-dot menu -> Rincian Transaksi
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rincian Transaksi'));
    await tester.pumpAndSettle();

    expect(find.text('Cetak Struk'), findsOneWidget);
    expect(find.text('Fotocopy A4'), findsOneWidget);

    // Tap Batalkan inside Rincian -> opens Batalkan Transaksi dialog cleanly
    await tester.tap(find.text('Batalkan'));
    await tester.pumpAndSettle();
    expect(find.text('Batalkan Transaksi'), findsWidgets);

    await tester.enterText(find.byType(TextFormField), 'Salah input jumlah');
    await tester.tap(find.widgetWithText(FilledButton, 'Batalkan Transaksi'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}

class _FakeAuthController extends AuthController {
  @override
  AuthState build() {
    final now = DateTime(2026, 12, 23);
    return AuthState(
      user: User(
        id: 'owner-local',
        username: 'owner',
        displayName: 'Pemilik',
        passwordSalt: '',
        passwordHash: '',
        role: 'owner',
        active: true,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }
}

class _FakeTransactionRepository implements TransactionRepository {
  _FakeTransactionRepository({this.records = const [], this.items = const []});

  final List<TransactionRecord> records;
  final List<SaleItem> items;

  @override
  Future<void> cancelSale({
    required String saleId,
    required String actorId,
    required String reason,
  }) async {}

  @override
  Future<void> updateSale({
    required String saleId,
    required String actorId,
    required List<EditedSaleLine> lines,
    required String paymentMethod,
    required int amountTendered,
  }) async {}

  @override
  Future<void> deleteSale({
    required String saleId,
    required String actorId,
  }) async {}

  @override
  Future<List<SaleItem>> getItems(String saleId) async => items;

  @override
  Stream<List<TransactionRecord>> watchTransactions({
    required String search,
    required String status,
  }) => Stream.value(records);
}
