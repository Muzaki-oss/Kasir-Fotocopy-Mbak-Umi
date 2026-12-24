import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../domain/financial_report.dart';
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
  Stream<FinancialReportData> watchFinancialReport(
    FinancialReportFilter filter,
  ) {
    return _database
        .customSelect(
          'SELECT 1',
          readsFrom: {
            _database.sales,
            _database.saleItems,
            _database.products,
            _database.users,
          },
        )
        .watch()
        .asyncMap((_) => getFinancialReport(filter));
  }

  @override
  Future<FinancialReportData> getFinancialReport(
    FinancialReportFilter filter,
  ) async {
    final (startDate, endDate) = filter.resolveDateBounds();

    final query = _database.select(_database.sales).join([
      innerJoin(
        _database.users,
        _database.users.id.equalsExp(_database.sales.createdBy),
      ),
    ]);

    if (filter.status == 'Selesai') {
      query.where(_database.sales.status.equals('completed'));
    } else if (filter.status == 'Dibatalkan') {
      query.where(_database.sales.status.equals('voided'));
    }

    if (filter.paymentMethod != 'Semua') {
      query.where(_database.sales.paymentMethod.equals(filter.paymentMethod));
    }

    final term = filter.search.trim();
    if (term.isNotEmpty) {
      query.where(_database.sales.number.like('%$term%'));
    }

    if (startDate != null) {
      query.where(_database.sales.createdAt.isBiggerOrEqualValue(startDate));
    }
    if (endDate != null) {
      query.where(_database.sales.createdAt.isSmallerOrEqualValue(endDate));
    }

    query.orderBy([
      OrderingTerm(
        expression: _database.sales.createdAt,
        mode: OrderingMode.desc,
      ),
    ]);

    final joinedRows = await query.get();
    final salesList = joinedRows
        .map(
          (row) => (
            sale: row.readTable(_database.sales),
            cashierName: row.readTable(_database.users).displayName,
          ),
        )
        .toList();

    if (salesList.isEmpty) {
      return FinancialReportData(
        periodLabel: filter.describePeriod(),
        generatedAt: DateTime.now(),
        statusFilter: filter.status,
        paymentMethodFilter: filter.paymentMethod,
        startDate: startDate,
        endDate: endDate,
        completedCount: 0,
        cancelledCount: 0,
        totalRevenue: 0,
        totalCost: 0,
        totalProfit: 0,
        averageSale: 0,
        totalItemsSold: 0,
        goodsRevenue: 0,
        goodsCost: 0,
        goodsProfit: 0,
        goodsItemsSold: 0,
        servicesRevenue: 0,
        servicesCost: 0,
        servicesProfit: 0,
        servicesItemsSold: 0,
        paymentBreakdown: const {
          'Tunai': PaymentMethodSummary(method: 'Tunai', count: 0, total: 0),
          'Transfer': PaymentMethodSummary(
            method: 'Transfer',
            count: 0,
            total: 0,
          ),
          'QRIS': PaymentMethodSummary(method: 'QRIS', count: 0, total: 0),
        },
        dailySeries: const [],
        transactions: const [],
        itemBreakdown: const [],
      );
    }

    final saleIds = salesList.map((e) => e.sale.id).toList();
    final allItems = await (_database.select(
      _database.saleItems,
    )..where((i) => i.saleId.isIn(saleIds))).get();
    final products = await _database.select(_database.products).get();
    final productTypeById = {for (final p in products) p.id: p.itemType};

    final itemsBySaleId = <String, List<SaleItem>>{};
    for (final item in allItems) {
      itemsBySaleId.putIfAbsent(item.saleId, () => []).add(item);
    }

    var completedCount = 0;
    var cancelledCount = 0;
    var totalRevenue = 0;
    var totalCost = 0;
    var totalItemsSold = 0;
    var goodsRevenue = 0;
    var goodsCost = 0;
    var goodsItemsSold = 0;
    var servicesRevenue = 0;
    var servicesCost = 0;
    var servicesItemsSold = 0;

    final paymentCounts = <String, int>{'Tunai': 0, 'Transfer': 0, 'QRIS': 0};
    final paymentTotals = <String, int>{'Tunai': 0, 'Transfer': 0, 'QRIS': 0};
    final dailyAcc =
        <DateTime, ({int revenue, int cost, int profit, int count})>{};
    final productAcc =
        <
          String,
          ({
            String sku,
            String name,
            String itemType,
            int qty,
            int revenue,
            int cost,
          })
        >{};

    final transactionRows = <TransactionReportRow>[];

    for (final entry in salesList) {
      final sale = entry.sale;
      final items = itemsBySaleId[sale.id] ?? const <SaleItem>[];
      final saleItemQty = items.fold<int>(0, (sum, i) => sum + i.quantity);
      final saleItemCost = items.fold<int>(0, (sum, i) => sum + i.totalCost);
      final saleProfit = sale.total - saleItemCost;

      transactionRows.add(
        TransactionReportRow(
          sale: sale,
          cashierName: entry.cashierName,
          itemCount: saleItemQty,
          totalCost: saleItemCost,
          profit: saleProfit,
        ),
      );

      if (sale.status == 'completed') {
        completedCount++;
        totalRevenue += sale.total;
        totalCost += saleItemCost;
        totalItemsSold += saleItemQty;

        paymentCounts[sale.paymentMethod] =
            (paymentCounts[sale.paymentMethod] ?? 0) + 1;
        paymentTotals[sale.paymentMethod] =
            (paymentTotals[sale.paymentMethod] ?? 0) + sale.total;

        final dayKey = DateTime(
          sale.createdAt.year,
          sale.createdAt.month,
          sale.createdAt.day,
        );
        final prevDay = dailyAcc[dayKey];
        dailyAcc[dayKey] = (
          revenue: (prevDay?.revenue ?? 0) + sale.total,
          cost: (prevDay?.cost ?? 0) + saleItemCost,
          profit: (prevDay?.profit ?? 0) + saleProfit,
          count: (prevDay?.count ?? 0) + 1,
        );

        for (final item in items) {
          final itemType = productTypeById[item.productId] ?? 'barang';
          if (itemType == 'jasa') {
            servicesRevenue += item.lineTotal;
            servicesCost += item.totalCost;
            servicesItemsSold += item.quantity;
          } else {
            goodsRevenue += item.lineTotal;
            goodsCost += item.totalCost;
            goodsItemsSold += item.quantity;
          }

          final prevProduct = productAcc[item.productId];
          productAcc[item.productId] = (
            sku: item.sku,
            name: item.productName,
            itemType: itemType,
            qty: (prevProduct?.qty ?? 0) + item.quantity,
            revenue: (prevProduct?.revenue ?? 0) + item.lineTotal,
            cost: (prevProduct?.cost ?? 0) + item.totalCost,
          );
        }
      } else if (sale.status == 'voided') {
        cancelledCount++;
      }
    }

    final sortedDays = dailyAcc.keys.toList()..sort();
    final dailySeries = sortedDays
        .map(
          (day) => DailyFinancialPoint(
            date: day,
            revenue: dailyAcc[day]!.revenue,
            cost: dailyAcc[day]!.cost,
            profit: dailyAcc[day]!.profit,
            transactionCount: dailyAcc[day]!.count,
          ),
        )
        .toList();

    final itemBreakdown =
        productAcc.entries
            .map(
              (e) => ProductSalesSummary(
                productId: e.key,
                sku: e.value.sku,
                productName: e.value.name,
                itemType: e.value.itemType,
                quantity: e.value.qty,
                revenue: e.value.revenue,
                cost: e.value.cost,
                profit: e.value.revenue - e.value.cost,
              ),
            )
            .toList()
          ..sort((a, b) => b.revenue.compareTo(a.revenue));

    final paymentBreakdown = <String, PaymentMethodSummary>{
      for (final method in paymentTotals.keys)
        method: PaymentMethodSummary(
          method: method,
          count: paymentCounts[method] ?? 0,
          total: paymentTotals[method] ?? 0,
        ),
    };

    final totalProfit = totalRevenue - totalCost;
    final averageSale = completedCount == 0
        ? 0
        : (totalRevenue / completedCount).round();

    return FinancialReportData(
      periodLabel: filter.describePeriod(),
      generatedAt: DateTime.now(),
      statusFilter: filter.status,
      paymentMethodFilter: filter.paymentMethod,
      startDate: startDate,
      endDate: endDate,
      completedCount: completedCount,
      cancelledCount: cancelledCount,
      totalRevenue: totalRevenue,
      totalCost: totalCost,
      totalProfit: totalProfit,
      averageSale: averageSale,
      totalItemsSold: totalItemsSold,
      goodsRevenue: goodsRevenue,
      goodsCost: goodsCost,
      goodsProfit: goodsRevenue - goodsCost,
      goodsItemsSold: goodsItemsSold,
      servicesRevenue: servicesRevenue,
      servicesCost: servicesCost,
      servicesProfit: servicesRevenue - servicesCost,
      servicesItemsSold: servicesItemsSold,
      paymentBreakdown: paymentBreakdown,
      dailySeries: dailySeries,
      transactions: transactionRows,
      itemBreakdown: itemBreakdown,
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
