class SaleLineRequest {
  const SaleLineRequest({required this.productId, required this.quantity});

  final String productId;
  final int quantity;
}

class SaleRequest {
  const SaleRequest({
    required this.lines,
    required this.paymentMethod,
    required this.amountTendered,
    required this.userId,
  });

  final List<SaleLineRequest> lines;
  final String paymentMethod;
  final int amountTendered;
  final String userId;

  void validate() {
    if (lines.isEmpty) {
      throw const FormatException('Keranjang masih kosong.');
    }
    if (userId.trim().isEmpty) {
      throw const FormatException('Pengguna kasir tidak ditemukan.');
    }
    if (!const {'Tunai', 'Transfer', 'QRIS'}.contains(paymentMethod)) {
      throw const FormatException('Metode pembayaran tidak valid.');
    }
    if (amountTendered < 0) {
      throw const FormatException('Nominal pembayaran tidak valid.');
    }
    if (lines.any((line) => line.quantity <= 0)) {
      throw const FormatException('Jumlah barang harus lebih dari nol.');
    }
    if (lines.map((line) => line.productId).toSet().length != lines.length) {
      throw const FormatException(
        'Barang yang sama tidak boleh ganda di keranjang.',
      );
    }
  }
}
