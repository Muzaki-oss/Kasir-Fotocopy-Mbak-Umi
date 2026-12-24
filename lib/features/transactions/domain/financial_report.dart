import '../../../core/database/app_database.dart';

enum ReportPeriod {
  today('Hari Ini'),
  week('7 Hari'),
  month('Bulan Ini'),
  all('Semua'),
  custom('Pilih Tanggal');

  const ReportPeriod(this.label);
  final String label;
}

class FinancialReportFilter {
  const FinancialReportFilter({
    this.search = '',
    this.status = 'Semua',
    this.paymentMethod = 'Semua',
    this.period = ReportPeriod.month,
    this.customStart,
    this.customEnd,
  });

  final String search;
  final String status;
  final String paymentMethod;
  final ReportPeriod period;
  final DateTime? customStart;
  final DateTime? customEnd;

  (DateTime?, DateTime?) resolveDateBounds([DateTime? reference]) {
    final now = reference ?? DateTime.now();
    final endOfToday = DateTime(now.year, now.month, now.day, 23, 59, 59, 999);
    switch (period) {
      case ReportPeriod.today:
        return (DateTime(now.year, now.month, now.day), endOfToday);
      case ReportPeriod.week:
        final start = DateTime(
          now.year,
          now.month,
          now.day,
        ).subtract(const Duration(days: 6));
        return (start, endOfToday);
      case ReportPeriod.month:
        return (DateTime(now.year, now.month, 1), endOfToday);
      case ReportPeriod.all:
        return (null, null);
      case ReportPeriod.custom:
        final s = customStart;
        final e = customEnd ?? customStart;
        return (
          s == null ? null : DateTime(s.year, s.month, s.day),
          e == null ? null : DateTime(e.year, e.month, e.day, 23, 59, 59, 999),
        );
    }
  }

  String describePeriod() {
    final (start, end) = resolveDateBounds();
    if (period == ReportPeriod.all || start == null || end == null) {
      return 'Semua Periode';
    }
    String fmt(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    if (start.year == end.year &&
        start.month == end.month &&
        start.day == end.day) {
      return '${period.label} (${fmt(start)})';
    }
    return '${fmt(start)} - ${fmt(end)}';
  }
}

class TransactionReportRow {
  const TransactionReportRow({
    required this.sale,
    required this.cashierName,
    required this.itemCount,
    required this.totalCost,
    required this.profit,
  });

  final Sale sale;
  final String cashierName;
  final int itemCount;
  final int totalCost;
  final int profit;

  bool get isCompleted => sale.status == 'completed';
}

class PaymentMethodSummary {
  const PaymentMethodSummary({
    required this.method,
    required this.count,
    required this.total,
  });

  final String method;
  final int count;
  final int total;
}

class DailyFinancialPoint {
  const DailyFinancialPoint({
    required this.date,
    required this.revenue,
    required this.cost,
    required this.profit,
    required this.transactionCount,
  });

  final DateTime date;
  final int revenue;
  final int cost;
  final int profit;
  final int transactionCount;
}

class ProductSalesSummary {
  const ProductSalesSummary({
    required this.productId,
    required this.sku,
    required this.productName,
    required this.itemType,
    required this.quantity,
    required this.revenue,
    required this.cost,
    required this.profit,
  });

  final String productId;
  final String sku;
  final String productName;
  final String itemType;
  final int quantity;
  final int revenue;
  final int cost;
  final int profit;
}

class FinancialReportData {
  const FinancialReportData({
    required this.periodLabel,
    required this.generatedAt,
    required this.statusFilter,
    required this.paymentMethodFilter,
    required this.startDate,
    required this.endDate,
    required this.completedCount,
    required this.cancelledCount,
    required this.totalRevenue,
    required this.totalCost,
    required this.totalProfit,
    required this.averageSale,
    required this.totalItemsSold,
    required this.goodsRevenue,
    required this.goodsCost,
    required this.goodsProfit,
    required this.goodsItemsSold,
    required this.servicesRevenue,
    required this.servicesCost,
    required this.servicesProfit,
    required this.servicesItemsSold,
    required this.paymentBreakdown,
    required this.dailySeries,
    required this.transactions,
    required this.itemBreakdown,
  });

  final String periodLabel;
  final DateTime generatedAt;
  final String statusFilter;
  final String paymentMethodFilter;
  final DateTime? startDate;
  final DateTime? endDate;
  final int completedCount;
  final int cancelledCount;
  final int totalRevenue;
  final int totalCost;
  final int totalProfit;
  final int averageSale;
  final int totalItemsSold;
  final int goodsRevenue;
  final int goodsCost;
  final int goodsProfit;
  final int goodsItemsSold;
  final int servicesRevenue;
  final int servicesCost;
  final int servicesProfit;
  final int servicesItemsSold;
  final Map<String, PaymentMethodSummary> paymentBreakdown;
  final List<DailyFinancialPoint> dailySeries;
  final List<TransactionReportRow> transactions;
  final List<ProductSalesSummary> itemBreakdown;

  int get totalTransactions => completedCount + cancelledCount;

  double get profitMarginPercent =>
      totalRevenue <= 0 ? 0 : (totalProfit / totalRevenue) * 100;

  static FinancialReportData empty({
    String periodLabel = 'Semua Periode',
    String statusFilter = 'Semua',
    String paymentMethodFilter = 'Semua',
  }) {
    return FinancialReportData(
      periodLabel: periodLabel,
      generatedAt: DateTime.now(),
      statusFilter: statusFilter,
      paymentMethodFilter: paymentMethodFilter,
      startDate: null,
      endDate: null,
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
}
