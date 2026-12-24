import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../domain/transaction_repository.dart';

class TransactionRepositoryImpl implements TransactionRepository {
  TransactionRepositoryImpl(this._database);

  final AppDatabase _database;
  static const _uuid = Uuid();

  @override
  Stream<List<TransactionRecord>> watchTransactions({
    required String search,
    required String status,
  }) {
    final query = _database.select(_database.sales).join([
      innerJoin(
        _database.users,
        _database.users.id.equalsExp(_database.sales.createdBy),
      ),
    ]);

    if (status == 'Selesai') {
      query.where(_database.sales.status.equals('completed'));
    } else if (status == 'Dibatalkan') {
      query.where(_database.sales.status.equals('voided'));
    }
    final term = search.trim();
    if (term.isNotEmpty) {
      query.where(_database.sales.number.like('%$term%'));
    }
    query.orderBy([
      OrderingTerm(
        expression: _database.sales.createdAt,
        mode: OrderingMode.desc,
      ),
    ]);

    return query.watch().map(
      (rows) => rows
          .map(
            (row) => TransactionRecord(
              sale: row.readTable(_database.sales),
              cashierName: row.readTable(_database.users).displayName,
            ),
          )
          .toList(),
    );
  }

  @override
  Future<List<SaleItem>> getItems(String saleId) {
    return (_database.select(_database.saleItems)
          ..where((item) => item.saleId.equals(saleId))
          ..orderBy([(item) => OrderingTerm.asc(item.sku)]))
        .get();
  }

  Future<User> _requireActiveOwner(String actorId) async {
    final actor =
        await (_database.select(_database.users)
              ..where((user) => user.id.equals(actorId))
              ..where((user) => user.active.equals(true)))
            .getSingleOrNull();
    if (actor == null || actor.role.toLowerCase() != 'owner') {
      throw const FormatException(
        'Aksi ini hanya dapat dilakukan oleh owner aktif.',
      );
    }
    return actor;
  }

  @override
  Future<void> cancelSale({
    required String saleId,
    required String actorId,
    required String reason,
  }) async {
    final normalizedReason = reason.trim();
    if (normalizedReason.length < 4) {
      throw const FormatException('Alasan pembatalan minimal 4 karakter.');
    }

    await _database.transaction(() async {
      await _requireActiveOwner(actorId);

      final sale = await (_database.select(
        _database.sales,
      )..where((item) => item.id.equals(saleId))).getSingleOrNull();
      if (sale == null) {
        throw const FormatException('Transaksi tidak ditemukan.');
      }
      if (sale.status != 'completed') {
        throw const FormatException('Transaksi ini sudah dibatalkan.');
      }

      final items = await getItems(saleId);
      if (items.isEmpty) {
        throw const FormatException(
          'Detail transaksi kosong; pembatalan tidak dapat dilakukan.',
        );
      }
      final now = DateTime.now();
      for (final item in items) {
        final product =
            await (_database.select(_database.products)
                  ..where((product) => product.id.equals(item.productId)))
                .getSingleOrNull();
        if (product == null) {
          throw FormatException(
            'Produk ${item.productName} tidak ditemukan; stok tidak diubah.',
          );
        }
        if (product.itemType != 'jasa') {
          await (_database.update(
            _database.products,
          )..where((product) => product.id.equals(item.productId))).write(
            ProductsCompanion(
              stock: Value(product.stock + item.quantity),
              updatedAt: Value(now),
            ),
          );
          await _database
              .into(_database.stockMovements)
              .insert(
                StockMovementsCompanion.insert(
                  id: _uuid.v4(),
                  productId: item.productId,
                  type: 'sale_reversal',
                  quantityChange: item.quantity,
                  referenceId: sale.id,
                  reason: 'Pembatalan ${sale.number}: $normalizedReason',
                  createdBy: actorId,
                  createdAt: now,
                ),
              );
        }
      }

      await (_database.update(
        _database.sales,
      )..where((item) => item.id.equals(saleId))).write(
        SalesCompanion(
          status: const Value('voided'),
          cancelledAt: Value(now),
          cancelledBy: Value(actorId),
          cancellationReason: Value(normalizedReason),
        ),
      );
    });
  }

  @override
  Future<void> updateSale({
    required String saleId,
    required String actorId,
    required List<EditedSaleLine> lines,
    required String paymentMethod,
    required int amountTendered,
  }) async {
    if (lines.isEmpty) {
      throw const FormatException('Transaksi minimal harus memiliki 1 item.');
    }
    final mergedQty = <String, int>{};
    for (final line in lines) {
      if (line.quantity <= 0) {
        throw const FormatException('Jumlah item harus lebih dari 0.');
      }
      mergedQty[line.productId] =
          (mergedQty[line.productId] ?? 0) + line.quantity;
    }

    await _database.transaction(() async {
      await _requireActiveOwner(actorId);

      final sale = await (_database.select(
        _database.sales,
      )..where((item) => item.id.equals(saleId))).getSingleOrNull();
      if (sale == null) {
        throw const FormatException('Transaksi tidak ditemukan.');
      }
      if (sale.status != 'completed') {
        throw const FormatException(
          'Hanya transaksi berstatus Selesai yang dapat diubah.',
        );
      }

      final oldItems = await getItems(saleId);
      final oldMap = {for (final item in oldItems) item.productId: item};
      final now = DateTime.now();

      // Return stock for removed items first
      for (final oldItem in oldItems) {
        if (!mergedQty.containsKey(oldItem.productId)) {
          final product =
              await (_database.select(_database.products)
                    ..where((item) => item.id.equals(oldItem.productId)))
                  .getSingleOrNull();
          if (product != null && product.itemType != 'jasa') {
            await (_database.update(
              _database.products,
            )..where((item) => item.id.equals(product.id))).write(
              ProductsCompanion(
                stock: Value(product.stock + oldItem.quantity),
                updatedAt: Value(now),
              ),
            );
            await _database
                .into(_database.stockMovements)
                .insert(
                  StockMovementsCompanion.insert(
                    id: _uuid.v4(),
                    productId: product.id,
                    type: 'sale_edit',
                    quantityChange: oldItem.quantity,
                    referenceId: sale.id,
                    reason: 'Edit ${sale.number}: hapus item',
                    createdBy: actorId,
                    createdAt: now,
                  ),
                );
          }
        }
      }

      final nextItems = <SaleItemsCompanion>[];
      var subtotal = 0;

      for (final entry in mergedQty.entries) {
        final productId = entry.key;
        final newQty = entry.value;
        final product = await (_database.select(
          _database.products,
        )..where((item) => item.id.equals(productId))).getSingleOrNull();
        if (product == null) {
          throw const FormatException('Salah satu produk tidak ditemukan.');
        }

        final oldItem = oldMap[productId];
        final oldQty = oldItem?.quantity ?? 0;
        final stockDelta = oldQty - newQty;

        if (product.itemType != 'jasa' && stockDelta != 0) {
          final nextStock = product.stock + stockDelta;
          if (nextStock < 0) {
            throw FormatException(
              'Stok ${product.name} tidak mencukupi. Tersedia ${product.stock + oldQty}.',
            );
          }
          await (_database.update(
            _database.products,
          )..where((item) => item.id.equals(product.id))).write(
            ProductsCompanion(stock: Value(nextStock), updatedAt: Value(now)),
          );
          await _database
              .into(_database.stockMovements)
              .insert(
                StockMovementsCompanion.insert(
                  id: _uuid.v4(),
                  productId: product.id,
                  type: 'sale_edit',
                  quantityChange: stockDelta,
                  referenceId: sale.id,
                  reason: 'Edit transaksi ${sale.number}',
                  createdBy: actorId,
                  createdAt: now,
                ),
              );
        }

        final unitPrice = oldItem?.unitPrice ?? product.salePrice;
        final unitCost = oldItem?.unitCost ?? product.costPrice;
        final lineTotal = unitPrice * newQty;
        final totalCost = unitCost * newQty;
        subtotal += lineTotal;

        nextItems.add(
          SaleItemsCompanion.insert(
            id: _uuid.v4(),
            saleId: sale.id,
            productId: product.id,
            productName: oldItem?.productName ?? product.name,
            sku: oldItem?.sku ?? product.sku,
            quantity: newQty,
            unitPrice: unitPrice,
            unitCost: unitCost,
            lineTotal: lineTotal,
            totalCost: totalCost,
          ),
        );
      }

      final total = subtotal;
      final paid = paymentMethod == 'Tunai' ? amountTendered : total;
      if (paymentMethod == 'Tunai' && paid < total) {
        throw const FormatException('Uang tunai yang diterima kurang.');
      }
      final change = paid - total;

      await (_database.delete(
        _database.saleItems,
      )..where((item) => item.saleId.equals(sale.id))).go();
      for (final item in nextItems) {
        await _database.into(_database.saleItems).insert(item);
      }

      await (_database.update(
        _database.sales,
      )..where((item) => item.id.equals(sale.id))).write(
        SalesCompanion(
          subtotal: Value(subtotal),
          total: Value(total),
          paid: Value(paid),
          change: Value(change),
          paymentMethod: Value(paymentMethod),
        ),
      );

      await (_database.delete(
        _database.payments,
      )..where((item) => item.saleId.equals(sale.id))).go();
      await _database
          .into(_database.payments)
          .insert(
            PaymentsCompanion.insert(
              id: _uuid.v4(),
              saleId: sale.id,
              method: paymentMethod,
              amount: paid,
              createdAt: now,
            ),
          );
    });
  }

  @override
  Future<void> deleteSale({
    required String saleId,
    required String actorId,
  }) async {
    await _database.transaction(() async {
      await _requireActiveOwner(actorId);

      final sale = await (_database.select(
        _database.sales,
      )..where((item) => item.id.equals(saleId))).getSingleOrNull();
      if (sale == null) {
        throw const FormatException('Transaksi tidak ditemukan.');
      }

      final items = await getItems(saleId);
      final now = DateTime.now();

      if (sale.status == 'completed') {
        for (final item in items) {
          final product = await (_database.select(
            _database.products,
          )..where((p) => p.id.equals(item.productId))).getSingleOrNull();
          if (product != null && product.itemType != 'jasa') {
            await (_database.update(
              _database.products,
            )..where((p) => p.id.equals(product.id))).write(
              ProductsCompanion(
                stock: Value(product.stock + item.quantity),
                updatedAt: Value(now),
              ),
            );
            await _database
                .into(_database.stockMovements)
                .insert(
                  StockMovementsCompanion.insert(
                    id: _uuid.v4(),
                    productId: product.id,
                    type: 'sale_deleted',
                    quantityChange: item.quantity,
                    referenceId: sale.id,
                    reason: 'Hapus transaksi ${sale.number}',
                    createdBy: actorId,
                    createdAt: now,
                  ),
                );
          }
        }
      }

      await (_database.delete(
        _database.payments,
      )..where((p) => p.saleId.equals(sale.id))).go();
      await (_database.delete(
        _database.saleItems,
      )..where((i) => i.saleId.equals(sale.id))).go();
      await (_database.delete(
        _database.sales,
      )..where((s) => s.id.equals(sale.id))).go();
    });
  }
}
