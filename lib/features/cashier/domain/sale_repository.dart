import 'sale_request.dart';

class SaleReceipt {
  const SaleReceipt({
    required this.number,
    required this.subtotal,
    required this.total,
    required this.paid,
    required this.change,
    required this.paymentMethod,
    required this.createdAt,
  });

  final String number;
  final int subtotal;
  final int total;
  final int paid;
  final int change;
  final String paymentMethod;
  final DateTime createdAt;
}

abstract interface class SaleRepository {
  Future<SaleReceipt> completeSale(SaleRequest request);
}
