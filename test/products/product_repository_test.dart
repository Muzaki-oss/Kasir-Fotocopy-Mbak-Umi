import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mba_umi_pos/core/database/app_database.dart';
import 'package:mba_umi_pos/features/products/data/product_repository_impl.dart';
import 'package:mba_umi_pos/features/products/domain/product_draft.dart';

void main() {
  late AppDatabase database;
  late ProductRepositoryImpl repository;
  late String categoryId;
  late String unitId;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    repository = ProductRepositoryImpl(database);
    await repository.ensureDefaults();
    categoryId = (await repository.getCategories()).first.id;
    unitId = (await repository.getUnits()).first.id;
  });

  tearDown(() async {
    await database.close();
  });

  ProductDraft draft({String? id, String sku = 'ATK-001', int stock = 5}) {
    return ProductDraft(
      id: id,
      sku: sku,
      name: 'Kertas A4',
      categoryId: categoryId,
      unitId: unitId,
      costPrice: 45000,
      salePrice: 55000,
      stock: stock,
      minimumStock: 2,
    );
  }

  test('saves product, normalizes SKU, and preserves stock on edit', () async {
    await repository.save(draft(sku: ' atk-001 '));
    final created =
        (await repository
                .watchProducts(search: '', includeInactive: true)
                .first)
            .single;

    expect(created.product.sku, 'ATK-001');
    expect(created.product.stock, 5);
    expect(created.categoryName, 'Umum');

    await repository.save(draft(id: created.product.id, stock: 99));
    final edited =
        (await repository
                .watchProducts(search: '', includeInactive: true)
                .first)
            .single;

    expect(edited.product.stock, 5);
    expect(edited.product.salePrice, 55000);
  });

  test('rejects duplicate SKU without overwriting existing product', () async {
    await repository.save(draft());

    await expectLater(
      repository.save(draft(sku: 'atk-001')),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          'SKU sudah digunakan produk lain.',
        ),
      ),
    );

    final products = await repository
        .watchProducts(search: '', includeInactive: true)
        .first;
    expect(products, hasLength(1));
  });

  test('rejects duplicate barcode', () async {
    final first = ProductDraft(
      sku: 'ATK-001',
      barcode: '899100000001',
      name: 'Kertas A4',
      categoryId: categoryId,
      unitId: unitId,
      costPrice: 45000,
      salePrice: 55000,
      stock: 5,
      minimumStock: 2,
    );
    final second = ProductDraft(
      sku: 'ATK-002',
      barcode: '899100000001',
      name: 'Kertas A3',
      categoryId: categoryId,
      unitId: unitId,
      costPrice: 60000,
      salePrice: 70000,
      stock: 4,
      minimumStock: 1,
    );
    await repository.save(first);

    await expectLater(
      repository.save(second),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          'Barcode sudah digunakan produk lain.',
        ),
      ),
    );
  });

  test('archives product without deleting its record', () async {
    await repository.save(draft());
    final product =
        (await repository
                .watchProducts(search: '', includeInactive: true)
                .first)
            .single
            .product;

    await repository.setActive(product.id, false);

    expect(
      await repository.watchProducts(search: '', includeInactive: false).first,
      isEmpty,
    );
    expect(
      (await repository.watchProducts(search: '', includeInactive: true).first)
          .single
          .product
          .active,
      isFalse,
    );
  });

  test('rejects negative values at the domain boundary', () {
    expect(() => draft(stock: -1).validate(), throwsA(isA<FormatException>()));
  });

  test('adjustStock updates stock atomically and records movement', () async {
    await database
        .into(database.users)
        .insert(
          UsersCompanion.insert(
            id: 'owner-local',
            username: 'owner',
            displayName: 'Pemilik',
            passwordSalt: 's',
            passwordHash: 'h',
            role: 'owner',
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        );
    await repository.save(draft(stock: 5));
    final productId =
        (await repository
                .watchProducts(search: '', includeInactive: true)
                .first)
            .single
            .product
            .id;

    await repository.adjustStock(
      productId: productId,
      quantityChange: 10,
      reason: 'Restok supplier',
      actorId: 'owner-local',
    );
    await repository.adjustStock(
      productId: productId,
      quantityChange: -3,
      reason: 'Barang rusak',
      actorId: 'owner-local',
    );

    final updated =
        (await repository
                .watchProducts(search: '', includeInactive: true)
                .first)
            .single
            .product;
    expect(updated.stock, 12);

    final movements = await database.select(database.stockMovements).get();
    expect(movements.map((m) => m.quantityChange), [10, -3]);
    expect(movements.every((m) => m.type == 'adjustment'), isTrue);

    await expectLater(
      repository.adjustStock(
        productId: productId,
        quantityChange: -20,
        reason: 'Melebihi stok',
        actorId: 'owner-local',
      ),
      throwsA(isA<FormatException>()),
    );
  });
}
