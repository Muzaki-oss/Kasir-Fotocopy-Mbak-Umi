class ProductDraft {
  const ProductDraft({
    this.id,
    required this.sku,
    this.barcode,
    required this.name,
    this.itemType = 'barang',
    required this.categoryId,
    required this.unitId,
    required this.costPrice,
    required this.salePrice,
    required this.stock,
    required this.minimumStock,
    this.imagePath,
    this.note,
  });

  final String? id;
  final String sku;
  final String? barcode;
  final String name;
  final String itemType;
  final String categoryId;
  final String unitId;
  final int costPrice;
  final int salePrice;
  final int stock;
  final int minimumStock;
  final String? imagePath;
  final String? note;

  bool get isService => itemType == 'jasa';

  void validate() {
    if (sku.trim().isEmpty) {
      throw const FormatException('SKU wajib diisi.');
    }
    if (name.trim().isEmpty) {
      throw const FormatException('Nama produk wajib diisi.');
    }
    if (itemType != 'barang' && itemType != 'jasa') {
      throw const FormatException('Tipe item harus barang atau jasa.');
    }
    if (categoryId.isEmpty || unitId.isEmpty) {
      throw const FormatException('Kategori dan satuan wajib dipilih.');
    }
    if (costPrice < 0 || salePrice < 0) {
      throw const FormatException('Harga tidak boleh bernilai negatif.');
    }
    if (!isService && (stock < 0 || minimumStock < 0)) {
      throw const FormatException('Stok tidak boleh bernilai negatif.');
    }
  }
}
