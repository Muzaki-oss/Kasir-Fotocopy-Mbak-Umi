import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mba_umi_pos/core/database/app_database.dart';
import 'package:mba_umi_pos/features/cashier/data/sale_repository_impl.dart';
import 'package:mba_umi_pos/features/cashier/domain/sale_request.dart';
import 'package:mba_umi_pos/features/products/data/product_repository_impl.dart';
import 'package:mba_umi_pos/features/products/domain/product_draft.dart';
import 'package:mba_umi_pos/features/transactions/data/transaction_repository_impl.dart';
import 'package:mba_umi_pos/features/transactions/domain/financial_report.dart';
import 'package:mba_umi_pos/features/transactions/domain/transaction_repository.dart';

void main() {
  late AppDatabase database;
  late ProductRepositoryImpl products;
  late SaleRepositoryImpl sales;
  late TransactionRepositoryImpl transactions;
  late String productId;
  late String saleId;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    products = ProductRepositoryImpl(database);
    sales = SaleRepositoryImpl(database);
    transactions = TransactionRepositoryImpl(database);
    await products.ensureDefaults();
    for (final (id, name, role) in [
      ('owner-user', 'Pemilik', 'owner'),
      ('cashier-user', 'Kasir', 'cashier'),
    ]) {
      await database
          .into(database.users)
          .insert(
            UsersCompanion.insert(
              id: id,
              username: id,
              displayName: name,
              passwordSalt: 'salt',
              passwordHash: 'hash',
              role: role,
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
            ),
          );
    }

    await products.save(
      ProductDraft(
        sku: 'ATK-001',
        name: 'Kertas A4',
        categoryId: (await products.getCategories()).first.id,
        unitId: (await products.getUnits()).first.id,
        costPrice: 100,
        salePrice: 200,
        stock: 3,
        minimumStock: 1,
      ),
    );
    productId =
        (await products.watchProducts(search: '', includeInactive: true).first)
            .single
            .product
            .id;
    await sales.completeSale(
      SaleRequest(
        lines: [SaleLineRequest(productId: productId, quantity: 2)],
        paymentMethod: 'Tunai',
        amountTendered: 400,
        userId: 'cashier-user',
      ),
    );
    saleId = (await database.select(database.sales).getSingle()).id;
  });

  tearDown(() async {
    await database.close();
  });

  test(
    'owner cancellation reverses stock once and records its reason',
    () async {
      await transactions.cancelSale(
        saleId: saleId,
        actorId: 'owner-user',
        reason: 'Salah input barang',
      );

      final product = await (database.select(
        database.products,
      )..where((item) => item.id.equals(productId))).getSingle();
      final sale = await (database.select(
        database.sales,
      )..where((item) => item.id.equals(saleId))).getSingle();
      final movements = await (database.select(
        database.stockMovements,
      )..where((item) => item.referenceId.equals(saleId))).get();

      expect(product.stock, 3);
      expect(sale.status, 'voided');
      expect(sale.cancelledBy, 'owner-user');
      expect(sale.cancellationReason, 'Salah input barang');
      expect(movements.map((item) => item.quantityChange), [-2, 2]);
      expect(movements.last.type, 'sale_reversal');

      await expectLater(
        transactions.cancelSale(
          saleId: saleId,
          actorId: 'owner-user',
          reason: 'Pembatalan kedua',
        ),
        throwsA(isA<FormatException>()),
      );
      expect(
        await (database.select(
          database.stockMovements,
        )..where((item) => item.referenceId.equals(saleId))).get(),
        hasLength(2),
      );
    },
  );

  test('cashier cannot cancel a completed sale', () async {
    await expectLater(
      transactions.cancelSale(
        saleId: saleId,
        actorId: 'cashier-user',
        reason: 'Salah input barang',
      ),
      throwsA(isA<FormatException>()),
    );

    expect(
      (await (database.select(
        database.products,
      )..where((item) => item.id.equals(productId))).getSingle()).stock,
      1,
    );
    expect(
      (await (database.select(
        database.sales,
      )..where((item) => item.id.equals(saleId))).getSingle()).status,
      'completed',
    );
  });

  test('cancellation requires a meaningful reason', () async {
    await expectLater(
      transactions.cancelSale(
        saleId: saleId,
        actorId: 'owner-user',
        reason: 'no',
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('owner can edit completed sale and stock adjusts atomically', () async {
    // Initially sold 2 of 3 stock (remaining = 1, total = 400)
    await transactions.updateSale(
      saleId: saleId,
      actorId: 'owner-user',
      lines: [EditedSaleLine(productId: productId, quantity: 3)],
      paymentMethod: 'QRIS',
      amountTendered: 600,
    );

    final product = await (database.select(
      database.products,
    )..where((item) => item.id.equals(productId))).getSingle();
    final sale = await (database.select(
      database.sales,
    )..where((item) => item.id.equals(saleId))).getSingle();
    final items = await transactions.getItems(saleId);

    expect(product.stock, 0);
    expect(sale.total, 600);
    expect(sale.paymentMethod, 'QRIS');
    expect(items.single.quantity, 3);
  });

  test('owner can delete completed sale and restore goods stock', () async {
    await transactions.deleteSale(saleId: saleId, actorId: 'owner-user');

    final product = await (database.select(
      database.products,
    )..where((item) => item.id.equals(productId))).getSingle();
    expect(product.stock, 3);
    expect(await database.select(database.sales).get(), isEmpty);
    expect(await database.select(database.saleItems).get(), isEmpty);
    expect(await database.select(database.payments).get(), isEmpty);
  });

  test(
    'getFinancialReport aggregates revenue, cost, profit, jasa vs barang, and excludes voided sales',
    () async {
      await products.save(
        ProductDraft(
          sku: 'FC-BW',
          name: 'Fotocopy B/W',
          itemType: 'jasa',
          categoryId: (await products.getCategories()).first.id,
          unitId: (await products.getUnits()).first.id,
          costPrice: 100,
          salePrice: 300,
          stock: 0,
          minimumStock: 0,
        ),
      );
      final serviceId =
          (await products
                  .watchProducts(search: 'FC-BW', includeInactive: true)
                  .first)
              .single
              .product
              .id;

      await sales.completeSale(
        SaleRequest(
          lines: [SaleLineRequest(productId: serviceId, quantity: 10)],
          paymentMethod: 'QRIS',
          amountTendered: 3000,
          userId: 'cashier-user',
        ),
      );

      // Initial sale in setUp: 2 * 200 = 400 (cost 200, profit 200, Tunai, Barang)
      // Service sale above: 10 * 300 = 3000 (cost 1000, profit 2000, QRIS, Jasa)
      final report = await transactions.getFinancialReport(
        const FinancialReportFilter(period: ReportPeriod.all),
      );
      expect(report.completedCount, 2);
      expect(report.cancelledCount, 0);
      expect(report.totalRevenue, 3400);
      expect(report.totalCost, 1200);
      expect(report.totalProfit, 2200);
      expect(report.goodsRevenue, 400);
      expect(report.servicesRevenue, 3000);
      expect(report.paymentBreakdown['Tunai']?.total, 400);
      expect(report.paymentBreakdown['QRIS']?.total, 3000);
      expect(report.dailySeries, hasLength(1));
      expect(report.itemBreakdown, hasLength(2));

      // Cancel the initial goods sale -> only QRIS Jasa remains in active financial totals
      await transactions.cancelSale(
        saleId: saleId,
        actorId: 'owner-user',
        reason: 'Pembeli batal',
      );
      final afterCancel = await transactions.getFinancialReport(
        const FinancialReportFilter(period: ReportPeriod.all),
      );
      expect(afterCancel.completedCount, 1);
      expect(afterCancel.cancelledCount, 1);
      expect(afterCancel.totalRevenue, 3000);
      expect(afterCancel.totalCost, 1000);
      expect(afterCancel.totalProfit, 2000);
    },
  );
}
