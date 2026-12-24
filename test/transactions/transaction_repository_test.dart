import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mba_umi_pos/core/database/app_database.dart';
import 'package:mba_umi_pos/features/cashier/data/sale_repository_impl.dart';
import 'package:mba_umi_pos/features/cashier/domain/sale_request.dart';
import 'package:mba_umi_pos/features/products/data/product_repository_impl.dart';
import 'package:mba_umi_pos/features/products/domain/product_draft.dart';
import 'package:mba_umi_pos/features/transactions/data/transaction_repository_impl.dart';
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
}
