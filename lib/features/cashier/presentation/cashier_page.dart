import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/printing/thermal_receipt_printer.dart';
import '../../../core/scanner/barcode_scanner_dialog.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../printer/presentation/printer_providers.dart';
import '../../products/domain/product_repository.dart';
import '../../products/presentation/product_providers.dart';
import '../domain/sale_repository.dart';
import '../domain/sale_request.dart';
import 'cashier_providers.dart';

class CashierPage extends ConsumerStatefulWidget {
  const CashierPage({
    this.initialTypeFilter,
    this.autoOpenScanner = false,
    super.key,
  });

  final String? initialTypeFilter;
  final bool autoOpenScanner;

  @override
  ConsumerState<CashierPage> createState() => _CashierPageState();
}

class _CashierPageState extends ConsumerState<CashierPage> {
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  final Map<String, _CartEntry> _cart = {};
  List<String> _categories = const [];
  late Stream<List<ProductRecord>> _productStream;
  String? _selectedType; // null = Semua, 'jasa' = Jasa, 'barang' = Barang
  String? _selectedCategory;
  bool _loadingCategories = true;
  bool _processingPayment = false;
  bool _didAutoScan = false;

  ProductRepository get _products => ref.read(productRepositoryProvider);

  int get _itemCount =>
      _cart.values.fold(0, (total, entry) => total + entry.quantity);

  int get _total => _cart.values.fold(
    0,
    (total, entry) => total + entry.record.product.salePrice * entry.quantity,
  );

  @override
  void initState() {
    super.initState();
    _selectedType = _normalizeType(widget.initialTypeFilter);
    _productStream = _products.watchProducts(
      search: '',
      includeInactive: false,
    );
    _loadCategories();
    if (widget.autoOpenScanner && !_didAutoScan) {
      _didAutoScan = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openBarcodeScanner();
      });
    }
  }

  @override
  void didUpdateWidget(covariant CashierPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTypeFilter != widget.initialTypeFilter) {
      setState(() {
        _selectedType = _normalizeType(widget.initialTypeFilter);
      });
    }
    if (widget.autoOpenScanner && !oldWidget.autoOpenScanner) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openBarcodeScanner();
      });
    }
  }

  String? _normalizeType(String? value) {
    if (value == 'jasa' || value == 'barang') return value;
    return null;
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    try {
      await _products.ensureDefaults();
      final categories = await _products.getCategories();
      if (!mounted) return;
      setState(() {
        _categories = categories.map((category) => category.name).toList();
        _loadingCategories = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadingCategories = false);
      _showMessage('Gagal memuat kategori: $error');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _addProduct(ProductRecord record) {
    final product = record.product;
    final isService = product.itemType == 'jasa';
    final currentQuantity = _cart[product.id]?.quantity ?? 0;
    if (!product.active) {
      _showMessage('Produk ini sedang nonaktif.');
      return;
    }
    if (!isService && currentQuantity >= product.stock) {
      _showMessage('Stok ${product.name} tidak mencukupi.');
      return;
    }
    setState(() {
      _cart[product.id] = _CartEntry(
        record: record,
        quantity: currentQuantity + 1,
      );
    });
  }

  void _changeQuantity(String productId, int quantity) {
    final entry = _cart[productId];
    if (entry == null) return;
    final isService = entry.record.product.itemType == 'jasa';
    if (!isService && quantity > entry.record.product.stock) {
      _showMessage('Jumlah melebihi stok ${entry.record.product.name}.');
      return;
    }
    setState(() {
      if (quantity <= 0) {
        _cart.remove(productId);
      } else {
        _cart[productId] = _CartEntry(record: entry.record, quantity: quantity);
      }
    });
  }

  Future<void> _editQuantity(_CartEntry entry) async {
    final nextQty = await showDialog<int>(
      context: context,
      builder: (context) => _EditQuantityDialog(entry: entry),
    );
    if (nextQty != null && mounted) {
      _changeQuantity(entry.record.product.id, nextQty);
    }
  }

  Future<void> _openBarcodeScanner() async {
    final code = await showBarcodeScannerDialog(
      context,
      title: 'Scan Pesanan Kasir',
      subtitle: 'Scan barcode barang untuk langsung masuk ke keranjang',
    );
    if (code == null || !mounted) return;
    await _scanOrSearch(code, fromCameraDialog: true);
  }

  Future<void> _scanOrSearch(
    String code, {
    bool fromCameraDialog = false,
  }) async {
    final ProductRecord? product;
    try {
      product = await _products.findActiveProductByCode(code);
    } catch (error) {
      _showMessage('Pencarian produk gagal: $error');
      return;
    }
    if (!mounted) return;
    if (product == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Barcode/SKU belum terdaftar: $code'),
            action: SnackBarAction(
              label: 'Input Barang',
              textColor: AppTheme.gold,
              onPressed: () => context.go('/products'),
            ),
          ),
        );
      _searchController.clear();
      _refreshProducts();
      if (!fromCameraDialog) _searchFocus.requestFocus();
      return;
    }
    _addProduct(product);
    _searchController.clear();
    _refreshProducts();
    if (fromCameraDialog) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('${product.product.name} ditambahkan ke keranjang.'),
            action: SnackBarAction(
              label: 'Scan Lagi',
              textColor: AppTheme.gold,
              onPressed: _openBarcodeScanner,
            ),
          ),
        );
    } else {
      _searchFocus.requestFocus();
    }
  }

  void _refreshProducts() {
    setState(() {
      _productStream = _products.watchProducts(
        search: _searchController.text,
        includeInactive: false,
      );
    });
  }

  Future<void> _checkout() async {
    if (_cart.isEmpty || _processingPayment) return;
    final payment = await showDialog<_PaymentDetails>(
      context: context,
      builder: (context) => _PaymentDialog(total: _total),
    );
    if (payment == null || !mounted) return;

    final cartSnapshot = _cart.values.toList();
    setState(() => _processingPayment = true);
    try {
      final user = await ref.read(authProvider.notifier).ensureActiveUser();
      final SaleReceipt receipt = await ref
          .read(saleRepositoryProvider)
          .completeSale(
            SaleRequest(
              lines: cartSnapshot
                  .map(
                    (entry) => SaleLineRequest(
                      productId: entry.record.product.id,
                      quantity: entry.quantity,
                    ),
                  )
                  .toList(),
              paymentMethod: payment.method,
              amountTendered: payment.amountTendered,
              userId: user.id,
            ),
          );
      if (!mounted) return;
      setState(() {
        _cart.clear();
        _processingPayment = false;
      });
      final thermalData = ThermalReceiptData(
        number: receipt.number,
        createdAt: receipt.createdAt,
        cashierName: user.displayName,
        paymentMethod: receipt.paymentMethod,
        subtotal: receipt.subtotal,
        total: receipt.total,
        paid: receipt.paid,
        change: receipt.change,
        items: cartSnapshot
            .map(
              (entry) => ThermalReceiptItem(
                name: entry.record.product.name,
                quantity: entry.quantity,
                unitPrice: entry.record.product.salePrice,
                lineTotal: entry.record.product.salePrice * entry.quantity,
              ),
            )
            .toList(),
      );
      if (!mounted) return;
      await _showReceipt(receipt, cartSnapshot, thermalData);
    } catch (error) {
      if (!mounted) return;
      setState(() => _processingPayment = false);
      _showMessage(error.toString().replaceFirst('FormatException: ', ''));
    }
  }

  Future<void> _showReceipt(
    SaleReceipt receipt,
    List<_CartEntry> items,
    ThermalReceiptData thermalData,
  ) async {
    final money = _formatMoney;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => _ReceiptSuccessDialog(
        receipt: receipt,
        items: items,
        thermalData: thermalData,
        money: money,
      ),
    );
  }

  Future<void> _showMobileCart() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(sheetContext).height * 0.8,
            child: _buildCart(
              compact: true,
              onChangeQuantity: (id, value) {
                _changeQuantity(id, value);
                setSheetState(() {});
              },
              onEditQuantity: (entry) async {
                await _editQuantity(entry);
                setSheetState(() {});
              },
              onClearCart: () {
                setState(() => _cart.clear());
                setSheetState(() {});
              },
              onCheckout: () {
                Navigator.pop(sheetContext);
                _checkout();
              },
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 850;
    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.f2) {
          _searchFocus.requestFocus();
          return KeyEventResult.handled;
        }
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.f3) {
          _openBarcodeScanner();
          return KeyEventResult.handled;
        }
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.f4) {
          _checkout();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Kasir',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
              ),
              Text(
                'Barang & Jasa Fotocopy  •  F2 cari  •  F3 scan  •  F4 bayar',
                style: const TextStyle(fontSize: 12, color: AppTheme.muted),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Pengaturan Printer Thermal',
              onPressed: () => context.go('/printer'),
              icon: const Icon(Icons.print_outlined, color: AppTheme.brandBlue),
            ),
            IconButton(
              tooltip: 'Scan barcode barang (F3)',
              onPressed: _openBarcodeScanner,
              icon: const Icon(
                Icons.qr_code_scanner_rounded,
                color: AppTheme.brandBlue,
              ),
            ),
            if (_cart.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: TextButton.icon(
                  onPressed: () => setState(() => _cart.clear()),
                  icon: const Icon(Icons.delete_sweep_outlined, size: 19),
                  label: const Text('Kosongkan'),
                ),
              ),
          ],
        ),
        body: Row(
          children: [
            Expanded(
              flex: isWide ? 7 : 1,
              child: _buildCatalog(_productStream, isWide),
            ),
            if (isWide) ...[
              const VerticalDivider(width: 1),
              Container(
                width: 400,
                color: Colors.white,
                child: _buildCart(
                  compact: false,
                  onChangeQuantity: _changeQuantity,
                  onEditQuantity: _editQuantity,
                  onClearCart: () => setState(() => _cart.clear()),
                  onCheckout: _checkout,
                ),
              ),
            ],
          ],
        ),
        bottomNavigationBar: isWide
            ? null
            : SafeArea(
                top: false,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(top: BorderSide(color: AppTheme.cardBorder)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: _cart.isEmpty ? null : _showMobileCart,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Keranjang ($_itemCount item)',
                                style: const TextStyle(
                                  color: AppTheme.muted,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                _formatMoney.format(_total),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.brandBlue,
                                  fontSize: 18,
                                  fontFeatures: AppTheme.tabularNumbers,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: _cart.isEmpty || _processingPayment
                            ? null
                            : _showMobileCart,
                        icon: const Icon(Icons.shopping_bag_outlined, size: 18),
                        label: const Text('Lihat Keranjang'),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildCatalog(Stream<List<ProductRecord>> stream, bool isWide) {
    return Padding(
      padding: EdgeInsets.fromLTRB(isWide ? 22 : 14, 14, isWide ? 22 : 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // BRImo-inspired segmented Barang & Jasa switcher
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.cardBorder),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _TypeTabButton(
                    label: 'Semua',
                    icon: Icons.apps_rounded,
                    selected: _selectedType == null,
                    activeColor: AppTheme.navy,
                    onTap: () => setState(() => _selectedType = null),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _TypeTabButton(
                    label: 'Jasa',
                    icon: Icons.print_rounded,
                    selected: _selectedType == 'jasa',
                    activeColor: AppTheme.gold,
                    onTap: () => setState(() => _selectedType = 'jasa'),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _TypeTabButton(
                    label: 'Barang',
                    icon: Icons.shopping_bag_outlined,
                    selected: _selectedType == 'barang',
                    activeColor: AppTheme.brandBlue,
                    onTap: () => setState(() => _selectedType = 'barang'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  focusNode: _searchFocus,
                  onChanged: (_) => _refreshProducts(),
                  onSubmitted: _scanOrSearch,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Kosongkan pencarian',
                            onPressed: () {
                              _searchController.clear();
                              _refreshProducts();
                              _searchFocus.requestFocus();
                            },
                            icon: const Icon(Icons.close_rounded),
                          ),
                    hintText:
                        'Cari jasa fotocopy, barang, SKU, atau barcode...',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                onPressed: _openBarcodeScanner,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFE6F0FA),
                  foregroundColor: AppTheme.brandBlue,
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.qr_code_scanner_rounded, size: 19),
                label: const Text('Scan'),
              ),
              if (isWide) ...[
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: () => context.go('/products'),
                  icon: const Icon(Icons.inventory_2_outlined, size: 18),
                  label: const Text('Kelola'),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          if (_loadingCategories)
            const LinearProgressIndicator(minHeight: 2)
          else if (_categories.length > 1)
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _CategoryChip(
                    label: 'Semua Kategori',
                    selected: _selectedCategory == null,
                    onTap: () => setState(() => _selectedCategory = null),
                  ),
                  for (final category in _categories)
                    _CategoryChip(
                      label: category,
                      selected: _selectedCategory == category,
                      onTap: () => setState(
                        () => _selectedCategory = _selectedCategory == category
                            ? null
                            : category,
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Expanded(
            child: StreamBuilder<List<ProductRecord>>(
              stream: stream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text('Gagal memuat katalog: ${snapshot.error}'),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final products = snapshot.data!.where((record) {
                  if (_selectedType != null &&
                      record.product.itemType != _selectedType) {
                    return false;
                  }
                  if (_selectedCategory != null &&
                      record.categoryName != _selectedCategory) {
                    return false;
                  }
                  return true;
                }).toList();

                if (products.isEmpty) {
                  final emptyLabel = _selectedType == 'jasa'
                      ? 'Belum ada item jasa fotocopy/print'
                      : _selectedType == 'barang'
                      ? 'Belum ada barang tersedia'
                      : 'Produk tidak ditemukan';
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _selectedType == 'jasa'
                              ? Icons.print_outlined
                              : Icons.search_off_rounded,
                          size: 46,
                          color: AppTheme.muted,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          emptyLabel,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Tambahkan item Barang atau Jasa di menu Produk.',
                          style: TextStyle(color: AppTheme.muted, fontSize: 13),
                        ),
                        const SizedBox(height: 14),
                        OutlinedButton.icon(
                          onPressed: () => context.go('/products'),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Tambah di Produk'),
                        ),
                      ],
                    ),
                  );
                }
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth >= 980
                        ? 4
                        : constraints.maxWidth >= 640
                        ? 3
                        : 2;
                    return GridView.builder(
                      itemCount: products.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: 0.9,
                      ),
                      itemBuilder: (context, index) {
                        final record = products[index];
                        final inCartQty =
                            _cart[record.product.id]?.quantity ?? 0;
                        return _ProductCard(
                          record: record,
                          inCartQuantity: inCartQty,
                          onTap: () => _addProduct(record),
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCart({
    required bool compact,
    required void Function(String productId, int quantity) onChangeQuantity,
    required Future<void> Function(_CartEntry entry) onEditQuantity,
    required VoidCallback onClearCart,
    required VoidCallback onCheckout,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 14, 14),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFFE6F0FA),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.shopping_cart_outlined,
                  color: AppTheme.brandBlue,
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Keranjang ($_itemCount)',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ink,
                      ),
                    ),
                    const Text(
                      'Ketuk angka jumlah untuk ubah cepat',
                      style: TextStyle(fontSize: 11, color: AppTheme.muted),
                    ),
                  ],
                ),
              ),
              if (_cart.isNotEmpty)
                TextButton.icon(
                  onPressed: onClearCart,
                  style: TextButton.styleFrom(foregroundColor: AppTheme.red),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Hapus'),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _cart.isEmpty
              ? const _EmptyCart()
              : ListView.separated(
                  padding: const EdgeInsets.all(14),
                  itemCount: _cart.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final entry = _cart.values.elementAt(index);
                    return _CartItemTile(
                      entry: entry,
                      onDecrease: () => onChangeQuantity(
                        entry.record.product.id,
                        entry.quantity - 1,
                      ),
                      onIncrease: () => onChangeQuantity(
                        entry.record.product.id,
                        entry.quantity + 1,
                      ),
                      onTapQuantity: () => onEditQuantity(entry),
                    );
                  },
                ),
        ),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: const BoxDecoration(
            color: AppTheme.softFill,
            border: Border(top: BorderSide(color: AppTheme.cardBorder)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ReceiptRow(label: 'Jumlah item', value: '$_itemCount'),
              const SizedBox(height: 6),
              _ReceiptRow(
                label: 'Subtotal',
                value: _formatMoney.format(_total),
              ),
              const Divider(height: 22),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'TOTAL BAYAR',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppTheme.muted,
                        fontSize: 12,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  Text(
                    _formatMoney.format(_total),
                    style: const TextStyle(
                      color: AppTheme.brandBlue,
                      fontWeight: FontWeight.w900,
                      fontSize: 22,
                      fontFeatures: AppTheme.tabularNumbers,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _cart.isEmpty || _processingPayment
                    ? null
                    : onCheckout,
                icon: _processingPayment
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.payments_rounded),
                label: Text(
                  _processingPayment ? 'Memproses...' : 'Bayar  •  F4',
                ),
                style: FilledButton.styleFrom(
                  minimumSize: Size.fromHeight(compact ? 50 : 54),
                  textStyle: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  NumberFormat get _formatMoney =>
      NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
}

class _TypeTabButton extends StatelessWidget {
  const _TypeTabButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.activeColor,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final Color activeColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? activeColor : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? Colors.white : AppTheme.muted,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? Colors.white : AppTheme.muted,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CartEntry {
  const _CartEntry({required this.record, required this.quantity});

  final ProductRecord record;
  final int quantity;
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.record,
    required this.inCartQuantity,
    required this.onTap,
  });

  final ProductRecord record;
  final int inCartQuantity;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final product = record.product;
    final isService = product.itemType == 'jasa';
    final available = isService || product.stock > 0;
    final lowStock =
        !isService && available && product.stock <= product.minimumStock;
    final money = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );
    final accent = isService ? AppTheme.gold : AppTheme.brandBlue;

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: inCartQuantity > 0 ? accent : AppTheme.cardBorder,
          width: inCartQuantity > 0 ? 1.8 : 1,
        ),
      ),
      child: InkWell(
        onTap: available ? onTap : null,
        child: Opacity(
          opacity: available ? 1 : 0.56,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Stack(
                    children: [
                      Container(
                        width: double.infinity,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: isService
                              ? const Color(0xFFFEF3C7).withValues(alpha: 0.55)
                              : inCartQuantity > 0
                              ? const Color(0xFFE6F0FA)
                              : AppTheme.softFill,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: _ProductImageOrIcon(
                          imagePath: product.imagePath,
                          fallbackIcon: isService
                              ? Icons.print_rounded
                              : Icons.shopping_bag_outlined,
                          iconColor: accent,
                          iconSize: 34,
                        ),
                      ),
                      Positioned(
                        top: 8,
                        left: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: isService
                                ? AppTheme.gold
                                : AppTheme.brandBlue,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            isService ? 'JASA' : 'BARANG',
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ),
                      if (inCartQuantity > 0)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.navy,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '×$inCartQuantity',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  product.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: AppTheme.ink,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isService
                      ? 'Per ${record.unitName} • ${record.categoryName}'
                      : available
                      ? 'Stok ${product.stock} ${record.unitName}'
                      : 'Stok habis',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isService
                        ? AppTheme.muted
                        : !available
                        ? AppTheme.red
                        : lowStock
                        ? const Color(0xFFB45309)
                        : AppTheme.muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        money.format(product.salePrice),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppTheme.navy,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          fontFeatures: AppTheme.tabularNumbers,
                        ),
                      ),
                    ),
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: available
                            ? AppTheme.green.withValues(alpha: 0.14)
                            : AppTheme.surfaceBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.add_rounded,
                        size: 18,
                        color: available ? AppTheme.green : AppTheme.muted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        showCheckmark: false,
      ),
    );
  }
}

class _CartItemTile extends StatelessWidget {
  const _CartItemTile({
    required this.entry,
    required this.onDecrease,
    required this.onIncrease,
    required this.onTapQuantity,
  });

  final _CartEntry entry;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;
  final VoidCallback onTapQuantity;

  @override
  Widget build(BuildContext context) {
    final product = entry.record.product;
    final isService = product.itemType == 'jasa';
    final money = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.softFill,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppTheme.cardBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: isService
                  ? const Color(0xFFFEF3C7)
                  : const Color(0xFFE6F0FA),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(
              isService ? Icons.print_rounded : Icons.shopping_bag_outlined,
              size: 16,
              color: isService ? AppTheme.gold : AppTheme.brandBlue,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: AppTheme.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${money.format(product.salePrice)} × ${entry.quantity} = ${money.format(product.salePrice * entry.quantity)}',
                  style: const TextStyle(
                    color: AppTheme.brandBlue,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    fontFeatures: AppTheme.tabularNumbers,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.cardBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Kurangi jumlah',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: onDecrease,
                  icon: const Icon(Icons.remove_rounded, size: 17),
                ),
                InkWell(
                  onTap: onTapQuantity,
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Text(
                      '${entry.quantity}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        color: AppTheme.brandBlue,
                        fontFeatures: AppTheme.tabularNumbers,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Tambah jumlah',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: onIncrease,
                  icon: const Icon(Icons.add_rounded, size: 17),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyCart extends StatelessWidget {
  const _EmptyCart();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.shopping_cart_outlined, size: 46, color: AppTheme.muted),
            SizedBox(height: 10),
            Text(
              'Keranjang masih kosong',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
            SizedBox(height: 4),
            Text(
              'Pilih item Jasa atau Barang di katalog untuk memulai.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  const _ReceiptRow({
    required this.label,
    required this.value,
    this.bold = false,
    this.accent,
  });

  final String label;
  final String value;
  final bool bold;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: bold ? AppTheme.ink : AppTheme.muted,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              fontSize: 13,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: accent ?? AppTheme.ink,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            fontSize: bold ? 14 : 13,
            fontFeatures: AppTheme.tabularNumbers,
          ),
        ),
      ],
    );
  }
}

class _PaymentDetails {
  const _PaymentDetails({required this.method, required this.amountTendered});

  final String method;
  final int amountTendered;
}

class _PaymentDialog extends StatefulWidget {
  const _PaymentDialog({required this.total});

  final int total;

  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  String _method = 'Tunai';

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(text: '${widget.total}');
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  int? get _amount =>
      int.tryParse(_amountController.text.replaceAll(RegExp(r'[^0-9]'), ''));

  List<int> get _quickAmounts {
    final presets = <int>[widget.total, 5000, 10000, 20000, 50000, 100000];
    if (widget.total > 100000) {
      final roundedUp = ((widget.total + 49999) ~/ 50000) * 50000;
      presets.add(roundedUp);
    }
    return presets.toSet().toList();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      _PaymentDetails(
        method: _method,
        amountTendered: _method == 'Tunai' ? _amount! : widget.total,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final money = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );
    const methods = [
      ('Tunai', Icons.payments_outlined),
      ('Transfer', Icons.account_balance_outlined),
      ('QRIS', Icons.qr_code_2_rounded),
    ];

    return AlertDialog(
      title: const Text(
        'Pembayaran',
        style: TextStyle(fontWeight: FontWeight.w800),
      ),
      content: SizedBox(
        width: MediaQuery.sizeOf(context).width >= 600 ? 440 : null,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE6F0FA),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppTheme.brandBlue.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Total yang harus dibayar',
                        style: TextStyle(
                          color: AppTheme.muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        money.format(widget.total),
                        style: const TextStyle(
                          color: AppTheme.navy,
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          fontFeatures: AppTheme.tabularNumbers,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Metode Pembayaran',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: AppTheme.ink,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (final (label, icon) in methods) ...[
                      Expanded(
                        child: _MethodButton(
                          label: label,
                          icon: icon,
                          selected: _method == label,
                          onTap: () {
                            setState(() {
                              _method = label;
                              if (label != 'Tunai') {
                                _amountController.text = '${widget.total}';
                              }
                            });
                          },
                        ),
                      ),
                      if (label != 'QRIS') const SizedBox(width: 8),
                    ],
                  ],
                ),
                if (_method == 'Tunai') ...[
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _amountController,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Uang diterima (Rp)',
                      prefixIcon: Icon(Icons.payments_outlined),
                    ),
                    validator: (value) {
                      final amount = value == null
                          ? null
                          : int.tryParse(
                              value.replaceAll(RegExp(r'[^0-9]'), ''),
                            );
                      if (amount == null) return 'Masukkan nominal pembayaran.';
                      if (amount < widget.total) {
                        return 'Uang yang diterima kurang.';
                      }
                      return null;
                    },
                    onFieldSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: 10),
                  ListenableBuilder(
                    listenable: _amountController,
                    builder: (context, _) {
                      final current = _amount;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final nominal in _quickAmounts)
                            ChoiceChip(
                              label: Text(
                                nominal == widget.total
                                    ? 'Uang Pas'
                                    : money.format(nominal),
                              ),
                              selected: current == nominal,
                              showCheckmark: false,
                              onSelected: (_) {
                                _amountController.text = '$nominal';
                                _amountController.selection =
                                    TextSelection.collapsed(
                                      offset: _amountController.text.length,
                                    );
                              },
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 14),
                  ListenableBuilder(
                    listenable: _amountController,
                    builder: (context, _) {
                      final amount = _amount ?? 0;
                      final insufficient = amount < widget.total;
                      final diff = (amount - widget.total).abs();
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: (insufficient ? AppTheme.red : AppTheme.green)
                              .withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: _ReceiptRow(
                          label: insufficient ? 'Uang Kurang' : 'Kembalian',
                          value: money.format(diff),
                          bold: true,
                          accent: insufficient ? AppTheme.red : AppTheme.green,
                        ),
                      );
                    },
                  ),
                ] else
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.softFill,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.cardBorder),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 18,
                            color: AppTheme.brandBlue,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Pastikan pembayaran telah diterima sebelum menyelesaikan transaksi.',
                              style: TextStyle(
                                color: AppTheme.muted,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton.icon(
          onPressed: _submit,
          icon: const Icon(Icons.check_rounded, size: 18),
          label: const Text('Selesaikan Transaksi'),
        ),
      ],
    );
  }
}

class _MethodButton extends StatelessWidget {
  const _MethodButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFFE6F0FA) : AppTheme.softFill,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? AppTheme.brandBlue : AppTheme.cardBorder,
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(
                icon,
                size: 20,
                color: selected ? AppTheme.brandBlue : AppTheme.muted,
              ),
              const SizedBox(height: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? AppTheme.navy : AppTheme.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProductImageOrIcon extends StatelessWidget {
  const _ProductImageOrIcon({
    required this.imagePath,
    required this.fallbackIcon,
    required this.iconColor,
    required this.iconSize,
  });

  final String? imagePath;
  final IconData fallbackIcon;
  final Color iconColor;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final path = imagePath;
    if (path != null && path.isNotEmpty) {
      final file = File(path);
      if (file.existsSync()) {
        return Image.file(
          file,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, _, _) => Center(
            child: Icon(fallbackIcon, size: iconSize, color: iconColor),
          ),
        );
      }
    }
    return Center(
      child: Icon(fallbackIcon, size: iconSize, color: iconColor),
    );
  }
}

class _EditQuantityDialog extends StatefulWidget {
  const _EditQuantityDialog({required this.entry});

  final _CartEntry entry;

  @override
  State<_EditQuantityDialog> createState() => _EditQuantityDialogState();
}

class _EditQuantityDialogState extends State<_EditQuantityDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '${widget.entry.quantity}');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed != null) Navigator.pop(context, parsed);
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.entry.record.product;
    final isService = product.itemType == 'jasa';
    return AlertDialog(
      title: Text(
        'Jumlah ${product.name}',
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Jumlah (${widget.entry.record.unitName})',
              helperText: isService
                  ? 'Item jasa tidak dibatasi stok'
                  : 'Stok tersedia: ${product.stock} ${widget.entry.record.unitName}',
            ),
            onSubmitted: (_) => _submit(),
          ),
          if (isService) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in const [10, 25, 50, 100])
                  ActionChip(
                    label: Text('$preset ${widget.entry.record.unitName}'),
                    onPressed: () => Navigator.pop(context, preset),
                  ),
              ],
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Terapkan')),
      ],
    );
  }
}

class _ReceiptSuccessDialog extends ConsumerStatefulWidget {
  const _ReceiptSuccessDialog({
    required this.receipt,
    required this.items,
    required this.thermalData,
    required this.money,
  });

  final SaleReceipt receipt;
  final List<_CartEntry> items;
  final ThermalReceiptData thermalData;
  final NumberFormat money;

  @override
  ConsumerState<_ReceiptSuccessDialog> createState() =>
      _ReceiptSuccessDialogState();
}

class _ReceiptSuccessDialogState extends ConsumerState<_ReceiptSuccessDialog> {
  bool _printing = false;
  bool _pdfBusy = false;

  bool get _isBusy => _printing || _pdfBusy;

  Future<void> _directPrint(ThermalPrinterSettings settings) async {
    if (_isBusy) return;
    setState(() => _printing = true);
    try {
      await ref
          .read(thermalPrinterServiceProvider)
          .printDirect(widget.thermalData, overrideSettings: settings);
      if (!mounted) return;
      setState(() => _printing = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Struk ${widget.receipt.number} dicetak ke ${settings.targetLabel}.',
            ),
          ),
        );
    } catch (error) {
      if (!mounted) return;
      setState(() => _printing = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              error.toString().replaceFirst('FormatException: ', ''),
            ),
          ),
        );
    }
  }

  Future<void> _runPdfAction(Future<void> Function() action) async {
    if (_isBusy) return;
    setState(() => _pdfBusy = true);
    try {
      await action();
      if (!mounted) return;
      setState(() => _pdfBusy = false);
    } catch (error) {
      if (!mounted) return;
      setState(() => _pdfBusy = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Gagal memproses PDF: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(thermalPrinterSettingsProvider);
    final settings =
        settingsAsync.asData?.value ?? const ThermalPrinterSettings();
    final configured = settings.isConfigured;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: AppTheme.green.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: AppTheme.green,
                    size: 32,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Transaksi Berhasil',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${settings.storeName} • ${widget.receipt.number}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppTheme.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                DateFormat(
                  'dd MMM yyyy, HH:mm',
                  'id_ID',
                ).format(widget.receipt.createdAt),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.muted, fontSize: 11),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.softFill,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final entry in widget.items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                '${entry.quantity}× ${entry.record.product.name}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              widget.money.format(
                                entry.record.product.salePrice * entry.quantity,
                              ),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                fontFeatures: AppTheme.tabularNumbers,
                              ),
                            ),
                          ],
                        ),
                      ),
                    const Divider(height: 18),
                    _ReceiptRow(
                      label: 'Total',
                      value: widget.money.format(widget.receipt.total),
                      bold: true,
                    ),
                    const SizedBox(height: 6),
                    _ReceiptRow(
                      label: 'Pembayaran',
                      value: widget.receipt.paymentMethod,
                    ),
                    const SizedBox(height: 4),
                    _ReceiptRow(
                      label: 'Dibayar',
                      value: widget.money.format(widget.receipt.paid),
                    ),
                    const SizedBox(height: 4),
                    _ReceiptRow(
                      label: 'Kembalian',
                      value: widget.money.format(widget.receipt.change),
                      accent: AppTheme.green,
                      bold: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.tonalIcon(
                onPressed: _isBusy
                    ? null
                    : () => configured
                          ? _directPrint(settings)
                          : ThermalReceiptPrinter.showPrintDialog(
                              context,
                              widget.thermalData,
                            ),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFE6F0FA),
                  foregroundColor: AppTheme.brandBlue,
                ),
                icon: _printing
                    ? const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.print_rounded, size: 19),
                label: Text(
                  _printing
                      ? 'Mencetak struk...'
                      : configured
                      ? 'Cetak Print (${settings.targetLabel})'
                      : 'Cetak Print (Atur Printer)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isBusy
                          ? null
                          : () => _runPdfAction(
                              () => ThermalReceiptPrinter.printReceipt(
                                widget.thermalData,
                                paperSize: settings.paperSize,
                                settings: settings,
                              ),
                            ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 12,
                        ),
                      ),
                      icon: _pdfBusy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.picture_as_pdf_outlined, size: 17),
                      label: const Text(
                        'Cetak PDF',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isBusy
                          ? null
                          : () => _runPdfAction(
                              () => ThermalReceiptPrinter.shareReceipt(
                                widget.thermalData,
                                paperSize: settings.paperSize,
                                settings: settings,
                              ),
                            ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 12,
                        ),
                      ),
                      icon: const Icon(Icons.share_outlined, size: 17),
                      label: const Text(
                        'Bagikan PDF',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.add_shopping_cart_rounded, size: 18),
                label: const Text('Transaksi Baru'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
