import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers.dart';

enum DashboardPeriod {
  today('Hari Ini'),
  week('7 Hari'),
  month('Bulan Ini'),
  all('Semua');

  const DashboardPeriod(this.label);
  final String label;
}

class DashboardSummary {
  const DashboardSummary({
    required this.revenue,
    required this.estimatedProfit,
    required this.completedCount,
    required this.cancelledCount,
    required this.itemsSold,
    required this.activeProductCount,
    required this.lowStockCount,
    required this.revenueByPaymentMethod,
    required this.recentSales,
    required this.lowStockProducts,
  });

  final int revenue;
  final int estimatedProfit;
  final int completedCount;
  final int cancelledCount;
  final int itemsSold;
  final int activeProductCount;
  final int lowStockCount;
  final Map<String, int> revenueByPaymentMethod;
  final List<Sale> recentSales;
  final List<Product> lowStockProducts;

  double get profitMarginPercent =>
      revenue <= 0 ? 0 : (estimatedProfit / revenue) * 100;
}

final dashboardSummaryProvider = StreamProvider.autoDispose
    .family<DashboardSummary, DashboardPeriod>((ref, period) {
      final database = ref.watch(appDatabaseProvider);
      return database
          .customSelect(
            'SELECT 1',
            readsFrom: {database.sales, database.saleItems, database.products},
          )
          .watch()
          .asyncMap((_) => _loadSummary(database, period));
    });

Future<DashboardSummary> _loadSummary(
  AppDatabase database,
  DashboardPeriod period,
) async {
  final now = DateTime.now();
  final DateTime? startDate = switch (period) {
    DashboardPeriod.today => DateTime(now.year, now.month, now.day),
    DashboardPeriod.week => DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(const Duration(days: 6)),
    DashboardPeriod.month => DateTime(now.year, now.month, 1),
    DashboardPeriod.all => null,
  };

  final salesQuery = database.select(database.sales)
    ..orderBy([(s) => OrderingTerm.desc(s.createdAt)]);
  if (startDate != null) {
    salesQuery.where((s) => s.createdAt.isBiggerOrEqualValue(startDate));
  }
  final periodSales = await salesQuery.get();

  var revenue = 0;
  var completedCount = 0;
  var cancelledCount = 0;
  final revenueByMethod = <String, int>{'Tunai': 0, 'Transfer': 0, 'QRIS': 0};
  final completedIds = <String>[];

  for (final sale in periodSales) {
    if (sale.status == 'completed') {
      completedCount++;
      revenue += sale.total;
      completedIds.add(sale.id);
      revenueByMethod[sale.paymentMethod] =
          (revenueByMethod[sale.paymentMethod] ?? 0) + sale.total;
    } else if (sale.status == 'voided') {
      cancelledCount++;
    }
  }

  var estimatedProfit = 0;
  var itemsSold = 0;
  if (completedIds.isNotEmpty) {
    final items = await (database.select(
      database.saleItems,
    )..where((i) => i.saleId.isIn(completedIds))).get();
    for (final item in items) {
      itemsSold += item.quantity;
      estimatedProfit += item.lineTotal - item.totalCost;
    }
  }

  final recentSales =
      await (database.select(database.sales)
            ..orderBy([(s) => OrderingTerm.desc(s.createdAt)])
            ..limit(6))
          .get();

  final activeProducts =
      await (database.select(database.products)
            ..where((p) => p.active.equals(true))
            ..orderBy([(p) => OrderingTerm.asc(p.stock)]))
          .get();

  final lowStockAll = activeProducts
      .where((p) => p.itemType != 'jasa' && p.stock <= p.minimumStock)
      .toList();

  return DashboardSummary(
    revenue: revenue,
    estimatedProfit: estimatedProfit,
    completedCount: completedCount,
    cancelledCount: cancelledCount,
    itemsSold: itemsSold,
    activeProductCount: activeProducts.length,
    lowStockCount: lowStockAll.length,
    revenueByPaymentMethod: revenueByMethod,
    recentSales: recentSales,
    lowStockProducts: lowStockAll.take(5).toList(),
  );
}
