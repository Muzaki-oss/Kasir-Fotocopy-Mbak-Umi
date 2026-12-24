import 'package:drift/drift.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../domain/sale_repository.dart';
import '../domain/sale_request.dart';

class SaleRepositoryImpl implements SaleRepository {
  SaleRepositoryImpl(this._database);

  final AppDatabase _database;
  static const _uuid = Uuid();

  @override
  Future<SaleReceipt> completeSale(SaleRequest request) async {
    request.validate();

    return _database.transaction(() async {
      final products = <Product>[];
      for (final line in request.lines) {
        final product = await (_database.select(
          _database.products,
        )..where((item) => item.id.equals(line.productId))).getSingleOrNull();
        if (product == null || !product.active) {
          throw const FormatException(
            'Salah satu produk sudah tidak tersedia. Perbarui keranjang.',
          );
        }
        if (product.itemType != 'jasa' && line.quantity > product.stock) {
          throw FormatException(
            'Stok ${product.name} tidak mencukupi. Tersedia ${product.stock}.',
          );
        }
        products.add(product);
      }

      var subtotal = 0;
      for (var index = 0; index < products.length; index++) {
        subtotal += products[index].salePrice * request.lines[index].quantity;
      }
      final total = subtotal;
      final paid = request.paymentMethod == 'Tunai'
          ? request.amountTendered
          : total;
      if (request.paymentMethod == 'Tunai' && paid < total) {
        throw const FormatException('Uang tunai yang diterima kurang.');
      }
      if (paid < 0) {
        throw const FormatException('Nominal pembayaran tidak valid.');
      }
      final change = paid - total;
      final now = DateTime.now();
      final saleId = _uuid.v4();
      final number =
          'MU-${DateFormat('yyMMdd-HHmmss').format(now)}-${saleId.substring(0, 4).toUpperCase()}';

      await _database
          .into(_database.sales)
          .insert(
            SalesCompanion.insert(
              id: saleId,
              number: number,
              createdBy: request.userId,
              subtotal: subtotal,
              total: total,
              paid: paid,
              change: change,
              paymentMethod: request.paymentMethod,
              createdAt: now,
            ),
          );

      for (var index = 0; index < products.length; index++) {
        final product = products[index];
        final line = request.lines[index];
        final lineTotal = product.salePrice * line.quantity;
        final totalCost = product.costPrice * line.quantity;
        await _database
            .into(_database.saleItems)
            .insert(
              SaleItemsCompanion.insert(
                id: _uuid.v4(),
                saleId: saleId,
                productId: product.id,
                productName: product.name,
                sku: product.sku,
                quantity: line.quantity,
                unitPrice: product.salePrice,
                unitCost: product.costPrice,
                lineTotal: lineTotal,
                totalCost: totalCost,
              ),
            );
        if (product.itemType != 'jasa') {
          await (_database.update(
            _database.products,
          )..where((item) => item.id.equals(product.id))).write(
            ProductsCompanion(
              stock: Value(product.stock - line.quantity),
              updatedAt: Value(now),
            ),
          );
          await _database
              .into(_database.stockMovements)
              .insert(
                StockMovementsCompanion.insert(
                  id: _uuid.v4(),
                  productId: product.id,
                  type: 'sale',
                  quantityChange: -line.quantity,
                  referenceId: saleId,
                  reason: 'Penjualan $number',
                  createdBy: request.userId,
                  createdAt: now,
                ),
              );
        }
      }

      await _database
          .into(_database.payments)
          .insert(
            PaymentsCompanion.insert(
              id: _uuid.v4(),
              saleId: saleId,
              method: request.paymentMethod,
              amount: paid,
              createdAt: now,
            ),
          );

      return SaleReceipt(
        number: number,
        subtotal: subtotal,
        total: total,
        paid: paid,
        change: change,
        paymentMethod: request.paymentMethod,
        createdAt: now,
      );
    });
  }
}
