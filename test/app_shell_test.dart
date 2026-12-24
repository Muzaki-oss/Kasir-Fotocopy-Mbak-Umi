import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mba_umi_pos/app/router/app_router.dart';
import 'package:mba_umi_pos/app/theme/app_theme.dart';
import 'package:mba_umi_pos/core/database/app_database.dart';
import 'package:mba_umi_pos/core/printing/thermal_receipt_printer.dart';
import 'package:mba_umi_pos/features/auth/presentation/auth_controller.dart';
import 'package:mba_umi_pos/features/dashboard/data/dashboard_providers.dart';
import 'package:mba_umi_pos/features/dashboard/presentation/dashboard_page.dart';
import 'package:mba_umi_pos/features/transactions/data/financial_report_excel_generator.dart';
import 'package:mba_umi_pos/features/transactions/data/financial_report_pdf_generator.dart';
import 'package:mba_umi_pos/features/transactions/domain/financial_report.dart';
import 'package:mba_umi_pos/features/transactions/domain/transaction_repository.dart';
import 'package:mba_umi_pos/features/transactions/presentation/transaction_providers.dart';
import 'package:mba_umi_pos/features/transactions/presentation/transactions_page.dart';
import 'package:xml/xml.dart';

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
    expect(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Transaksi'),
      ),
      findsOneWidget,
    );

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
      cashierName: 'Mbak Umi',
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

  test(
    'financial report PDF and Excel (.xlsx) generators produce valid files',
    () async {
      final now = DateTime(2026, 12, 24, 14, 0);
      final sale = Sale(
        id: 'sale-1',
        number: 'MU-261224-0001',
        createdBy: 'owner-local',
        subtotal: 50000,
        discountTotal: 0,
        total: 50000,
        paid: 50000,
        change: 0,
        paymentMethod: 'QRIS',
        status: 'completed',
        createdAt: now,
      );
      final report = FinancialReportData(
        periodLabel: 'Bulan Ini',
        generatedAt: now,
        statusFilter: 'Semua',
        paymentMethodFilter: 'Semua',
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 24, 23, 59),
        completedCount: 1,
        cancelledCount: 0,
        totalRevenue: 50000,
        totalCost: 20000,
        totalProfit: 30000,
        averageSale: 50000,
        totalItemsSold: 100,
        goodsRevenue: 0,
        goodsCost: 0,
        goodsProfit: 0,
        goodsItemsSold: 0,
        servicesRevenue: 50000,
        servicesCost: 20000,
        servicesProfit: 30000,
        servicesItemsSold: 100,
        paymentBreakdown: const {
          'Tunai': PaymentMethodSummary(method: 'Tunai', count: 0, total: 0),
          'Transfer': PaymentMethodSummary(
            method: 'Transfer',
            count: 0,
            total: 0,
          ),
          'QRIS': PaymentMethodSummary(method: 'QRIS', count: 1, total: 50000),
        },
        dailySeries: [
          DailyFinancialPoint(
            date: DateTime(2026, 12, 24),
            revenue: 50000,
            cost: 20000,
            profit: 30000,
            transactionCount: 1,
          ),
        ],
        transactions: [
          TransactionReportRow(
            sale: sale,
            cashierName: 'Mbak Umi',
            itemCount: 100,
            totalCost: 20000,
            profit: 30000,
          ),
        ],
        itemBreakdown: const [
          ProductSalesSummary(
            productId: 'prod-1',
            sku: 'FC-A4',
            productName: 'Fotocopy A4',
            itemType: 'jasa',
            quantity: 100,
            revenue: 50000,
            cost: 20000,
            profit: 30000,
          ),
        ],
      );

      final pdfBytes = await FinancialReportPdfGenerator.generate(report);
      expect(utf8.decode(pdfBytes.take(5).toList()), '%PDF-');

      final xlsxBytes = FinancialReportExcelGenerator.generate(report);
      final decodedArchive = ZipDecoder().decodeBytes(xlsxBytes);
      final names = decodedArchive.files.map((f) => f.name).toSet();
      expect(
        names,
        containsAll([
          '[Content_Types].xml',
          '_rels/.rels',
          'xl/workbook.xml',
          'xl/_rels/workbook.xml.rels',
          'xl/styles.xml',
          'xl/worksheets/sheet1.xml',
          'xl/worksheets/sheet2.xml',
          'xl/worksheets/sheet3.xml',
        ]),
      );

      for (final file in decodedArchive.files) {
        final content = utf8.decode(file.content as List<int>);
        final doc = XmlDocument.parse(content);
        expect(doc.rootElement, isNotNull);
      }

      final sheet2Xml = utf8.decode(
        decodedArchive
                .firstWhere((f) => f.name == 'xl/worksheets/sheet2.xml')
                .content
            as List<int>,
      );
      expect(sheet2Xml, contains('MU-261224-0001'));
      expect(sheet2Xml, contains('50000'));
    },
  );

  testWidgets(
    'transactions shows charts, export sheet, and 3-dot Rincian/Batalkan cleanly',
    (tester) async {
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
                records: [
                  TransactionRecord(sale: sale, cashierName: 'Mbak Umi'),
                ],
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

      // Simple financial monitoring chart renders
      expect(find.text('Grafik Pemantauan Keuangan'), findsOneWidget);
      expect(find.text('Export'), findsOneWidget);

      // Open Export Laporan sheet and switch between PDF & Excel
      await tester.tap(find.text('Export'));
      await tester.pumpAndSettle();
      expect(find.text('Export Laporan Keuangan'), findsOneWidget);
      expect(find.text('PDF (.pdf)'), findsOneWidget);
      expect(find.text('Excel (.xlsx)'), findsOneWidget);

      await tester.tap(find.text('Excel (.xlsx)'));
      await tester.pumpAndSettle();
      expect(find.text('Simpan Excel (.xlsx)'), findsOneWidget);

      // Close sheet via Navigator pop
      Navigator.of(tester.element(find.text('Export Laporan Keuangan'))).pop();
      await tester.pumpAndSettle();

      // Scroll down to transaction row and open 3-dot menu -> Rincian Transaksi
      await tester.scrollUntilVisible(
        find.byType(PopupMenuButton<String>),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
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
    },
  );
}

class _FakeAuthController extends AuthController {
  @override
  AuthState build() {
    final now = DateTime(2026, 12, 23);
    return AuthState(
      user: User(
        id: 'owner-local',
        username: 'owner',
        displayName: 'Mbak Umi',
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
  Future<FinancialReportData> getFinancialReport(
    FinancialReportFilter filter,
  ) async {
    final rows = records.map((r) {
      final cost = items.fold<int>(0, (s, i) => s + i.totalCost);
      final qty = items.fold<int>(0, (s, i) => s + i.quantity);
      return TransactionReportRow(
        sale: r.sale,
        cashierName: r.cashierName,
        itemCount: qty,
        totalCost: cost,
        profit: r.sale.total - cost,
      );
    }).toList();
    final totalRevenue = rows
        .where((r) => r.isCompleted)
        .fold<int>(0, (s, r) => s + r.sale.total);
    final totalCost = rows
        .where((r) => r.isCompleted)
        .fold<int>(0, (s, r) => s + r.totalCost);
    final completedCount = rows.where((r) => r.isCompleted).length;
    return FinancialReportData(
      periodLabel: filter.describePeriod(),
      generatedAt: DateTime(2026, 12, 23, 19, 15),
      statusFilter: filter.status,
      paymentMethodFilter: filter.paymentMethod,
      startDate: null,
      endDate: null,
      completedCount: completedCount,
      cancelledCount: rows.length - completedCount,
      totalRevenue: totalRevenue,
      totalCost: totalCost,
      totalProfit: totalRevenue - totalCost,
      averageSale: completedCount == 0
          ? 0
          : (totalRevenue / completedCount).round(),
      totalItemsSold: rows.fold<int>(0, (s, r) => s + r.itemCount),
      goodsRevenue: 0,
      goodsCost: 0,
      goodsProfit: 0,
      goodsItemsSold: 0,
      servicesRevenue: totalRevenue,
      servicesCost: totalCost,
      servicesProfit: totalRevenue - totalCost,
      servicesItemsSold: rows.fold<int>(0, (s, r) => s + r.itemCount),
      paymentBreakdown: {
        'Tunai': PaymentMethodSummary(
          method: 'Tunai',
          count: completedCount,
          total: totalRevenue,
        ),
        'Transfer': const PaymentMethodSummary(
          method: 'Transfer',
          count: 0,
          total: 0,
        ),
        'QRIS': const PaymentMethodSummary(method: 'QRIS', count: 0, total: 0),
      },
      dailySeries: rows.isEmpty
          ? const []
          : [
              DailyFinancialPoint(
                date: DateTime(2026, 12, 23),
                revenue: totalRevenue,
                cost: totalCost,
                profit: totalRevenue - totalCost,
                transactionCount: completedCount,
              ),
            ],
      transactions: rows,
      itemBreakdown: const [],
    );
  }

  @override
  Stream<FinancialReportData> watchFinancialReport(
    FinancialReportFilter filter,
  ) => Stream.fromFuture(getFinancialReport(filter));

  @override
  Stream<List<TransactionRecord>> watchTransactions({
    required String search,
    required String status,
  }) => Stream.value(records);
}
