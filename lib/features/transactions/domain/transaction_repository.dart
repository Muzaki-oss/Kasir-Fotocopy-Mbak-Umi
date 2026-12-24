import '../../../core/database/app_database.dart';
import 'financial_report.dart';

class TransactionRecord {
  const TransactionRecord({required this.sale, required this.cashierName});

  final Sale sale;
  final String cashierName;
}

class EditedSaleLine {
  const EditedSaleLine({required this.productId, required this.quantity});

  final String productId;
  final int quantity;
}

abstract interface class TransactionRepository {
  Stream<List<TransactionRecord>> watchTransactions({
    required String search,
    required String status,
  });

  Stream<FinancialReportData> watchFinancialReport(
    FinancialReportFilter filter,
  );

  Future<FinancialReportData> getFinancialReport(FinancialReportFilter filter);

  Future<List<SaleItem>> getItems(String saleId);

  Future<void> cancelSale({
    required String saleId,
    required String actorId,
    required String reason,
  });

  Future<void> updateSale({
    required String saleId,
    required String actorId,
    required List<EditedSaleLine> lines,
    required String paymentMethod,
    required int amountTendered,
  });

  Future<void> deleteSale({required String saleId, required String actorId});
}
