import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../domain/product_draft.dart';
import '../domain/product_repository.dart';

class ProductRepositoryImpl implements ProductRepository {
  ProductRepositoryImpl(this._database);

  final AppDatabase _database;
  static const _uuid = Uuid();

  @override
  Future<void> ensureDefaults() async {
    await _database.transaction(() async {
      if ((await _database.select(_database.categories).get()).isEmpty) {
        await _database
            .into(_database.categories)
            .insert(
              CategoriesCompanion.insert(
                id: 'category-general',
                name: 'Umum',
                createdAt: DateTime.now(),
              ),
            );
      }

      if ((await _database.select(_database.units).get()).isEmpty) {
        const defaults = [
          ('unit-pcs', 'pcs'),
          ('unit-lembar', 'lembar'),
          ('unit-pak', 'pak'),
          ('unit-rim', 'rim'),
          ('unit-meter', 'meter'),
        ];
        for (final (id, name) in defaults) {
          await _database
              .into(_database.units)
              .insert(UnitsCompanion.insert(id: id, name: name));
        }
      }
    });
  }

  @override
  Future<List<Category>> getCategories() {
    return (_database.select(_database.categories)
          ..where((category) => category.active.equals(true))
          ..orderBy([(category) => OrderingTerm.asc(category.name)]))
        .get();
  }

  @override
  Future<List<Unit>> getUnits() {
    return (_database.select(
      _database.units,
    )..orderBy([(unit) => OrderingTerm.asc(unit.name)])).get();
  }

  @override
  Future<ProductRecord?> findActiveProductByCode(String code) async {
    final normalized = code.trim();
    if (normalized.isEmpty) return null;
    final query =
        _database.select(_database.products).join([
            innerJoin(
              _database.categories,
              _database.categories.id.equalsExp(_database.products.categoryId),
            ),
            innerJoin(
              _database.units,
              _database.units.id.equalsExp(_database.products.unitId),
            ),
          ])
          ..where(_database.products.active.equals(true))
          ..where(
            _database.products.sku.equals(normalized.toUpperCase()) |
                _database.products.barcode.equals(normalized),
          )
          ..limit(1);
    final row = await query.getSingleOrNull();
    if (row == null) return null;
    return ProductRecord(
      product: row.readTable(_database.products),
      categoryName: row.readTable(_database.categories).name,
      unitName: row.readTable(_database.units).name,
    );
  }

  @override
  Stream<List<ProductRecord>> watchProducts({
    required String search,
    required bool includeInactive,
  }) {
    final query = _database.select(_database.products).join([
      innerJoin(
        _database.categories,
        _database.categories.id.equalsExp(_database.products.categoryId),
      ),
      innerJoin(
        _database.units,
        _database.units.id.equalsExp(_database.products.unitId),
      ),
    ]);

    if (!includeInactive) {
      query.where(_database.products.active.equals(true));
    }
    final term = search.trim();
    if (term.isNotEmpty) {
      final pattern = '%$term%';
      query.where(
        _database.products.name.like(pattern) |
            _database.products.sku.like(pattern) |
            _database.products.barcode.like(pattern),
      );
    }
    query.orderBy([OrderingTerm.asc(_database.products.name)]);

    return query.watch().map(
      (rows) => rows
          .map(
            (row) => ProductRecord(
              product: row.readTable(_database.products),
              categoryName: row.readTable(_database.categories).name,
              unitName: row.readTable(_database.units).name,
            ),
          )
          .toList(),
    );
  }

  @override
  Future<void> save(ProductDraft draft) async {
    draft.validate();
    final normalizedSku = draft.sku.trim().toUpperCase();
    final normalizedBarcode = _nullableTrimmed(draft.barcode);
    final products = await _database.select(_database.products).get();
    final duplicateSku = products.any(
      (product) =>
          product.sku.toUpperCase() == normalizedSku && product.id != draft.id,
    );
    if (duplicateSku) {
      throw const FormatException('SKU sudah digunakan produk lain.');
    }
    if (normalizedBarcode != null &&
        products.any(
          (product) =>
              product.barcode == normalizedBarcode && product.id != draft.id,
        )) {
      throw const FormatException('Barcode sudah digunakan produk lain.');
    }

    final now = DateTime.now();
    final id = draft.id ?? _uuid.v4();
    if (draft.id == null) {
      await _database
          .into(_database.products)
          .insert(
            ProductsCompanion.insert(
              id: id,
              sku: normalizedSku,
              barcode: Value(normalizedBarcode),
              name: draft.name.trim(),
              itemType: Value(draft.itemType),
              categoryId: draft.categoryId,
              unitId: draft.unitId,
              costPrice: draft.costPrice,
              salePrice: draft.salePrice,
              stock: Value(draft.isService ? 0 : draft.stock),
              minimumStock: Value(draft.isService ? 0 : draft.minimumStock),
              imagePath: Value(_nullableTrimmed(draft.imagePath)),
              note: Value(_nullableTrimmed(draft.note)),
              createdAt: now,
              updatedAt: now,
            ),
          );
      return;
    }

    await (_database.update(
      _database.products,
    )..where((product) => product.id.equals(id))).write(
      ProductsCompanion(
        sku: Value(normalizedSku),
        barcode: Value(normalizedBarcode),
        name: Value(draft.name.trim()),
        itemType: Value(draft.itemType),
        categoryId: Value(draft.categoryId),
        unitId: Value(draft.unitId),
        costPrice: Value(draft.costPrice),
        salePrice: Value(draft.salePrice),
        minimumStock: Value(draft.isService ? 0 : draft.minimumStock),
        imagePath: Value(_nullableTrimmed(draft.imagePath)),
        note: Value(_nullableTrimmed(draft.note)),
        updatedAt: Value(now),
      ),
    );
  }

  @override
  Future<void> setActive(String id, bool active) async {
    await (_database.update(
      _database.products,
    )..where((product) => product.id.equals(id))).write(
      ProductsCompanion(
        active: Value(active),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  @override
  Future<void> adjustStock({
    required String productId,
    required int quantityChange,
    required String reason,
    required String actorId,
  }) async {
    if (quantityChange == 0) {
      throw const FormatException('Perubahan stok tidak boleh 0.');
    }
    final normalizedReason = reason.trim();
    if (normalizedReason.length < 3) {
      throw const FormatException('Alasan penyesuaian minimal 3 karakter.');
    }

    await _database.transaction(() async {
      final product = await (_database.select(
        _database.products,
      )..where((p) => p.id.equals(productId))).getSingleOrNull();
      if (product == null) {
        throw const FormatException('Produk tidak ditemukan.');
      }
      if (product.itemType == 'jasa') {
        throw const FormatException('Item jasa tidak menggunakan stok.');
      }
      final nextStock = product.stock + quantityChange;
      if (nextStock < 0) {
        throw FormatException(
          'Stok tidak mencukupi. Sisa stok saat ini ${product.stock}.',
        );
      }

      final now = DateTime.now();
      await (_database.update(
        _database.products,
      )..where((p) => p.id.equals(productId))).write(
        ProductsCompanion(stock: Value(nextStock), updatedAt: Value(now)),
      );
      await _database
          .into(_database.stockMovements)
          .insert(
            StockMovementsCompanion.insert(
              id: _uuid.v4(),
              productId: productId,
              type: 'adjustment',
              quantityChange: quantityChange,
              referenceId: productId,
              reason: normalizedReason,
              createdBy: actorId,
              createdAt: now,
            ),
          );
    });
  }

  @override
  Future<void> createCategory(String name) async {
    final normalized = name.trim();
    if (normalized.isEmpty) {
      throw const FormatException('Nama kategori wajib diisi.');
    }
    final categories = await _database.select(_database.categories).get();
    if (categories.any(
      (category) => category.name.toLowerCase() == normalized.toLowerCase(),
    )) {
      throw const FormatException('Nama kategori sudah digunakan.');
    }
    await _database
        .into(_database.categories)
        .insert(
          CategoriesCompanion.insert(
            id: _uuid.v4(),
            name: normalized,
            createdAt: DateTime.now(),
          ),
        );
  }

  String? _nullableTrimmed(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}
