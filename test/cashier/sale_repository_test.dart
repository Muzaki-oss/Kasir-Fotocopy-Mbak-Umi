import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mba_umi_pos/core/database/app_database.dart';
import 'package:mba_umi_pos/features/cashier/data/sale_repository_impl.dart';
import 'package:mba_umi_pos/features/cashier/domain/sale_request.dart';
import 'package:mba_umi_pos/features/products/data/product_repository_impl.dart';
import 'package:mba_umi_pos/features/products/domain/product_draft.dart';

void main() {
  late AppDatabase database;
  late ProductRepositoryImpl products;
  late SaleRepositoryImpl sales;
  late String productId;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    products = ProductRepositoryImpl(database);
    sales = SaleRepositoryImpl(database);
    await products.ensureDefaults();
    await database
        .into(database.users)
        .insert(
          UsersCompanion.insert(
            id: 'test-owner',
            username: 'owner',
            displayName: 'Pemilik',
            passwordSalt: 'salt',
            passwordHash: 'hash',
            role: 'owner',
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        );
    final categoryId = (await products.getCategories()).first.id;
    final unitId = (await products.getUnits()).first.id;
    await products.save(
      ProductDraft(
        sku: 'ATK-001',
        name: 'Kertas A4',
        categoryId: categoryId,
        unitId: unitId,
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
  });

  tearDown(() async {
    await database.close();
  });

  SaleRequest request({
    int quantity = 2,
    int amountTendered = 500,
    String userId = 'test-owner',
  }) {
    return SaleRequest(
      lines: [SaleLineRequest(productId: productId, quantity: quantity)],
      paymentMethod: 'Tunai',
      amountTendered: amountTendered,
      userId: userId,
    );
  }

  test(
    'sale atomically updates stock and stores price/cost snapshots',
    () async {
      final receipt = await sales.completeSale(request());

      expect(receipt.total, 400);
      expect(receipt.paid, 500);
      expect(receipt.change, 100);
      expect((await database.select(database.products).getSingle()).stock, 1);
      final sale = await database.select(database.sales).getSingle();
      final item = await database.select(database.saleItems).getSingle();
      final payment = await database.select(database.payments).getSingle();
      final movement = await database
          .select(database.stockMovements)
          .getSingle();

      expect(sale.number, receipt.number);
      expect(item.unitPrice, 200);
      expect(item.unitCost, 100);
      expect(item.quantity, 2);
      expect(payment.amount, 500);
      expect(movement.quantityChange, -2);
      expect(movement.referenceId, sale.id);

      await products.save(
        ProductDraft(
          id: productId,
          sku: 'ATK-001',
          name: 'Kertas A4',
          categoryId: (await products.getCategories()).first.id,
          unitId: (await products.getUnits()).first.id,
          costPrice: 125,
          salePrice: 250,
          stock: 1,
          minimumStock: 1,
        ),
      );
      final historicalItem = await database
          .select(database.saleItems)
          .getSingle();
      expect(historicalItem.unitPrice, 200);
      expect(historicalItem.unitCost, 100);
    },
  );

  test('underpayment is rejected without creating a transaction', () async {
    await expectLater(
      sales.completeSale(request(amountTendered: 399)),
      throwsA(isA<FormatException>()),
    );

    expect(await database.select(database.sales).get(), isEmpty);
    expect((await database.select(database.products).getSingle()).stock, 3);
  });

  test('insufficient stock rejects sale without changing stock', () async {
    await expectLater(
      sales.completeSale(request(quantity: 4)),
      throwsA(isA<FormatException>()),
    );

    expect((await database.select(database.products).getSingle()).stock, 3);
    expect(await database.select(database.sales).get(), isEmpty);
    expect(await database.select(database.stockMovements).get(), isEmpty);
  });

  test('database failure rolls back the entire sale', () async {
    await expectLater(
      sales.completeSale(request(userId: 'missing-user')),
      throwsA(anything),
    );

    expect((await database.select(database.products).getSingle()).stock, 3);
    expect(await database.select(database.sales).get(), isEmpty);
    expect(await database.select(database.saleItems).get(), isEmpty);
    expect(await database.select(database.payments).get(), isEmpty);
    expect(await database.select(database.stockMovements).get(), isEmpty);
  });

  test('jasa item sells freely without stock restriction', () async {
    final categoryId = (await products.getCategories()).first.id;
    final unitId = (await products.getUnits()).first.id;
    await products.save(
      ProductDraft(
        sku: 'FC-BW',
        name: 'Fotocopy A4 B/W',
        itemType: 'jasa',
        categoryId: categoryId,
        unitId: unitId,
        costPrice: 150,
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

    final receipt = await sales.completeSale(
      SaleRequest(
        lines: [SaleLineRequest(productId: serviceId, quantity: 50)],
        paymentMethod: 'Tunai',
        amountTendered: 20000,
        userId: 'test-owner',
      ),
    );

    expect(receipt.total, 15000);
    expect(receipt.change, 5000);
    expect(await database.select(database.stockMovements).get(), isEmpty);
  });
}
