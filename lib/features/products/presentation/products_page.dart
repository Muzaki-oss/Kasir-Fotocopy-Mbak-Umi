import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/database/app_database.dart';
import '../../../core/media/product_image_storage.dart';
import '../../../core/scanner/barcode_scanner_dialog.dart';
import '../../auth/presentation/auth_controller.dart';
import '../domain/product_draft.dart';
import '../domain/product_repository.dart';
import 'product_providers.dart';

class ProductsPage extends ConsumerStatefulWidget {
  const ProductsPage({this.autoOpenScanner = false, super.key});

  final bool autoOpenScanner;

  @override
  ConsumerState<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends ConsumerState<ProductsPage> {
  final _searchController = TextEditingController();
  List<Category> _categories = [];
  List<Unit> _units = [];
  String? _selectedType; // null = Semua, 'jasa' = Jasa, 'barang' = Barang
  String? _selectedCategory;
  bool _lowStockOnly = false;
  bool _includeInactive = false;
  bool _hideAmounts = false;
  bool _loading = true;
  bool _didAutoScan = false;
  String? _loadError;

  ProductRepository get _repository => ref.read(productRepositoryProvider);

  NumberFormat get _money =>
      NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);

  String _displayMoney(int amount) =>
      _hideAmounts ? 'Rp ••••••' : _money.format(amount);

  @override
  void initState() {
    super.initState();
    _loadOptions();
  }

  @override
  void didUpdateWidget(covariant ProductsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.autoOpenScanner && !oldWidget.autoOpenScanner && !_loading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scanProductForInput();
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    try {
      await _repository.ensureDefaults();
      final categories = await _repository.getCategories();
      final units = await _repository.getUnits();
      if (!mounted) return;
      setState(() {
        _categories = categories;
        _units = units;
        _loading = false;
        _loadError = null;
      });
      if (widget.autoOpenScanner && !_didAutoScan) {
        _didAutoScan = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _scanProductForInput();
        });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'Gagal memuat data: $error';
      });
    }
  }

  Future<void> _scanProductForInput() async {
    if (_loading) return;
    final code = await showBarcodeScannerDialog(
      context,
      title: 'Scan Input / Cek Barang',
      subtitle: 'Scan barcode untuk tambah barang baru atau kelola stok',
    );
    if (code == null || !mounted) return;

    final all = await _repository
        .watchProducts(search: '', includeInactive: true)
        .first;
    if (!mounted) return;

    final normalized = code.trim();
    final existing = all.where((record) {
      final p = record.product;
      return p.barcode == normalized ||
          p.sku.toUpperCase() == normalized.toUpperCase();
    }).firstOrNull;

    if (existing == null) {
      await _editProduct(initialBarcode: normalized, initialType: 'barang');
      return;
    }

    final action = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'Barang Ditemukan',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              existing.product.name,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
            const SizedBox(height: 4),
            Text(
              'SKU ${existing.product.sku}  •  Harga ${_money.format(existing.product.salePrice)}',
              style: const TextStyle(color: AppTheme.muted, fontSize: 12.5),
            ),
            if (existing.product.itemType != 'jasa')
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Stok saat ini: ${existing.product.stock} ${existing.unitName}',
                  style: const TextStyle(
                    color: AppTheme.brandBlue,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup'),
          ),
          if (existing.product.itemType != 'jasa')
            OutlinedButton.icon(
              onPressed: () => Navigator.pop(context, 'stock'),
              icon: const Icon(Icons.tune_rounded, size: 17),
              label: const Text('Sesuaikan Stok'),
            ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, 'edit'),
            icon: const Icon(Icons.edit_outlined, size: 17),
            label: const Text('Ubah Data'),
          ),
        ],
      ),
    );

    if (!mounted || action == null) return;
    if (action == 'stock') {
      await _adjustStock(existing);
    } else if (action == 'edit') {
      await _editProduct(record: existing);
    }
  }

  Future<void> _createCategory() async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => const _CreateCategoryDialog(),
    );
    if (name == null || !mounted) return;

    try {
      await _repository.createCategory(name);
      await _loadOptions();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kategori berhasil ditambahkan.')),
        );
      }
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _editProduct({
    ProductRecord? record,
    String? initialBarcode,
    String? initialType,
  }) async {
    if (_categories.isEmpty || _units.isEmpty) return;
    final draft = await showDialog<ProductDraft>(
      context: context,
      builder: (context) => _ProductFormDialog(
        product: record?.product,
        initialType: initialType ?? _selectedType ?? 'barang',
        initialBarcode: initialBarcode,
        categories: _categories,
        units: _units,
      ),
    );
    if (draft == null) return;

    try {
      await _repository.save(draft);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              record == null
                  ? '${draft.isService ? 'Jasa' : 'Barang'} berhasil ditambahkan.'
                  : 'Perubahan berhasil disimpan.',
            ),
          ),
        );
      }
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _adjustStock(ProductRecord record) async {
    final adjustment = await showDialog<_StockAdjustmentInput>(
      context: context,
      builder: (context) => _StockAdjustmentDialog(record: record),
    );
    if (adjustment == null || !mounted) return;

    try {
      final user = await ref.read(authProvider.notifier).ensureActiveUser();
      await _repository.adjustStock(
        productId: record.product.id,
        quantityChange: adjustment.delta,
        reason: adjustment.reason,
        actorId: user.id,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Stok ${record.product.name} diperbarui (${adjustment.delta > 0 ? '+${adjustment.delta}' : '${adjustment.delta}'}).',
            ),
          ),
        );
      }
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _toggleActive(ProductRecord record) async {
    final nextActive = !record.product.active;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(nextActive ? 'Aktifkan Item' : 'Nonaktifkan Item'),
        content: Text(
          nextActive
              ? 'Aktifkan kembali ${record.product.name}?'
              : '${record.product.name} tidak akan ditampilkan pada katalog kasir. Data riwayat tetap tersimpan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(nextActive ? 'Aktifkan' : 'Nonaktifkan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _repository.setActive(record.product.id, nextActive);
    } catch (error) {
      _showError(error);
    }
  }

  void _showError(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(error.toString().replaceFirst('FormatException: ', '')),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final compact = MediaQuery.sizeOf(context).width < 650;
    final stream = _repository.watchProducts(
      search: _searchController.text,
      includeInactive: _includeInactive,
    );
    return Scaffold(
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
          ? Center(child: Text(_loadError!))
          : StreamBuilder<List<ProductRecord>>(
              stream: stream,
              builder: (context, snapshot) {
                final allProducts = snapshot.data ?? const <ProductRecord>[];
                final activeProducts = allProducts
                    .where((r) => r.product.active)
                    .toList();
                final activeServices = activeProducts
                    .where((r) => r.product.itemType == 'jasa')
                    .toList();
                final activeGoods = activeProducts
                    .where((r) => r.product.itemType != 'jasa')
                    .toList();
                final lowStockCount = activeGoods
                    .where((r) => r.product.stock <= r.product.minimumStock)
                    .length;
                final inventoryValue = activeGoods.fold<int>(
                  0,
                  (sum, r) => sum + (r.product.stock * r.product.costPrice),
                );

                final filtered = allProducts.where((record) {
                  if (_selectedType != null &&
                      record.product.itemType != _selectedType) {
                    return false;
                  }
                  if (_selectedCategory != null &&
                      record.categoryName != _selectedCategory) {
                    return false;
                  }
                  if (_lowStockOnly &&
                      (record.product.itemType == 'jasa' ||
                          record.product.stock > record.product.minimumStock)) {
                    return false;
                  }
                  return true;
                }).toList();

                return CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          // BRImo-inspired curved blue top header
                          Container(
                            width: double.infinity,
                            padding: EdgeInsets.fromLTRB(
                              wide ? 28 : 18,
                              MediaQuery.paddingOf(context).top + 16,
                              wide ? 28 : 18,
                              88,
                            ),
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [AppTheme.brandBlue, AppTheme.blue],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.vertical(
                                bottom: Radius.circular(28),
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(13),
                                  ),
                                  child: const Icon(
                                    Icons.inventory_2_rounded,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Produk & Stok',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 19,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Katalog Barang & Jasa Fotocopy',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: Colors.white.withValues(
                                            alpha: 0.85,
                                          ),
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Scan barang',
                                  onPressed: _scanProductForInput,
                                  style: IconButton.styleFrom(
                                    backgroundColor: Colors.white.withValues(
                                      alpha: 0.16,
                                    ),
                                    foregroundColor: Colors.white,
                                  ),
                                  icon: const Icon(
                                    Icons.qr_code_scanner_rounded,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                IconButton(
                                  tooltip: 'Tambah kategori',
                                  onPressed: _createCategory,
                                  style: IconButton.styleFrom(
                                    backgroundColor: Colors.white.withValues(
                                      alpha: 0.16,
                                    ),
                                    foregroundColor: Colors.white,
                                  ),
                                  icon: const Icon(
                                    Icons.create_new_folder_outlined,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                if (compact)
                                  IconButton(
                                    tooltip: 'Tambah barang/jasa',
                                    onPressed: () => _editProduct(),
                                    style: IconButton.styleFrom(
                                      backgroundColor: Colors.white,
                                      foregroundColor: AppTheme.brandBlue,
                                    ),
                                    icon: const Icon(Icons.add_rounded),
                                  )
                                else
                                  FilledButton.icon(
                                    onPressed: () => _editProduct(),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: Colors.white,
                                      foregroundColor: AppTheme.brandBlue,
                                      minimumSize: const Size(0, 40),
                                    ),
                                    icon: const Icon(
                                      Icons.add_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Tambah Item'),
                                  ),
                              ],
                            ),
                          ),
                          // Overlapping Floating Inventory Summary Card matching Beranda
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              wide ? 28 : 16,
                              MediaQuery.paddingOf(context).top + 78,
                              wide ? 28 : 16,
                              0,
                            ),
                            child: _FloatingInventorySummaryCard(
                              inventoryValueText: _displayMoney(inventoryValue),
                              servicesCount: activeServices.length,
                              goodsCount: activeGoods.length,
                              lowStockCount: lowStockCount,
                              lowStockActive: _lowStockOnly,
                              hideAmounts: _hideAmounts,
                              onToggleHide: () =>
                                  setState(() => _hideAmounts = !_hideAmounts),
                              onToggleLowStock: () => setState(
                                () => _lowStockOnly = !_lowStockOnly,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        wide ? 28 : 16,
                        18,
                        wide ? 28 : 16,
                        24,
                      ),
                      sliver: SliverList(
                        delegate: SliverChildListDelegate([
                          // Barang & Jasa segmented switcher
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
                                  child: _TypeSwitchButton(
                                    label: 'Semua (${allProducts.length})',
                                    selected: _selectedType == null,
                                    activeColor: AppTheme.navy,
                                    onTap: () =>
                                        setState(() => _selectedType = null),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: _TypeSwitchButton(
                                    label: 'Jasa (${activeServices.length})',
                                    selected: _selectedType == 'jasa',
                                    activeColor: AppTheme.gold,
                                    onTap: () =>
                                        setState(() => _selectedType = 'jasa'),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: _TypeSwitchButton(
                                    label: 'Barang (${activeGoods.length})',
                                    selected: _selectedType == 'barang',
                                    activeColor: AppTheme.brandBlue,
                                    onTap: () => setState(
                                      () => _selectedType = 'barang',
                                    ),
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
                                  onChanged: (_) => setState(() {}),
                                  decoration: InputDecoration(
                                    prefixIcon: const Icon(
                                      Icons.search_rounded,
                                    ),
                                    suffixIcon: _searchController.text.isEmpty
                                        ? null
                                        : IconButton(
                                            onPressed: () {
                                              _searchController.clear();
                                              setState(() {});
                                            },
                                            icon: const Icon(
                                              Icons.close_rounded,
                                            ),
                                          ),
                                    hintText:
                                        'Cari nama barang/jasa, SKU, atau barcode...',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton.tonalIcon(
                                onPressed: _scanProductForInput,
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFFE6F0FA),
                                  foregroundColor: AppTheme.brandBlue,
                                  minimumSize: const Size(0, 48),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.qr_code_scanner_rounded,
                                  size: 19,
                                ),
                                label: const Text('Scan'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                ChoiceChip(
                                  label: const Text('Semua Kategori'),
                                  selected: _selectedCategory == null,
                                  showCheckmark: false,
                                  onSelected: (_) =>
                                      setState(() => _selectedCategory = null),
                                ),
                                for (final category in _categories)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 8),
                                    child: ChoiceChip(
                                      label: Text(category.name),
                                      selected:
                                          _selectedCategory == category.name,
                                      showCheckmark: false,
                                      onSelected: (_) => setState(
                                        () => _selectedCategory =
                                            _selectedCategory == category.name
                                            ? null
                                            : category.name,
                                      ),
                                    ),
                                  ),
                                const SizedBox(width: 12),
                                FilterChip(
                                  selected: _lowStockOnly,
                                  onSelected: (value) =>
                                      setState(() => _lowStockOnly = value),
                                  label: const Text('Stok menipis'),
                                ),
                                const SizedBox(width: 8),
                                FilterChip(
                                  selected: _includeInactive,
                                  onSelected: (value) =>
                                      setState(() => _includeInactive = value),
                                  label: const Text('Tampilkan nonaktif'),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          if (snapshot.hasError)
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(20),
                                child: Text(
                                  'Gagal memuat produk: ${snapshot.error}',
                                ),
                              ),
                            )
                          else if (!snapshot.hasData)
                            const Padding(
                              padding: EdgeInsets.all(40),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          else if (filtered.isEmpty)
                            _EmptyProducts(
                              onAddProduct: () => _editProduct(),
                              onScanInput: _scanProductForInput,
                            )
                          else
                            Card(
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                children: [
                                  for (
                                    var index = 0;
                                    index < filtered.length;
                                    index++
                                  ) ...[
                                    _ProductTile(
                                      record: filtered[index],
                                      money: _money,
                                      onAdjustStock: () =>
                                          _adjustStock(filtered[index]),
                                      onEdit: () =>
                                          _editProduct(record: filtered[index]),
                                      onToggleActive: () =>
                                          _toggleActive(filtered[index]),
                                    ),
                                    if (index != filtered.length - 1)
                                      const Divider(height: 1, indent: 18),
                                  ],
                                ],
                              ),
                            ),
                        ]),
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }
}

class _FloatingInventorySummaryCard extends StatelessWidget {
  const _FloatingInventorySummaryCard({
    required this.inventoryValueText,
    required this.servicesCount,
    required this.goodsCount,
    required this.lowStockCount,
    required this.lowStockActive,
    required this.hideAmounts,
    required this.onToggleHide,
    required this.onToggleLowStock,
  });

  final String inventoryValueText;
  final int servicesCount;
  final int goodsCount;
  final int lowStockCount;
  final bool lowStockActive;
  final bool hideAmounts;
  final VoidCallback onToggleHide;
  final VoidCallback onToggleLowStock;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.cardBorder),
        boxShadow: [
          BoxShadow(
            color: AppTheme.brandBlue.withValues(alpha: 0.1),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Nilai Aset Stok Barang',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppTheme.muted,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: onToggleHide,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: Icon(
                    hideAmounts
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    color: AppTheme.muted,
                    size: 20,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              inventoryValueText,
              style: const TextStyle(
                color: AppTheme.navy,
                fontSize: 27,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.5,
                fontFeatures: AppTheme.tabularNumbers,
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: _InventoryMiniMetric(
                    label: 'Layanan Jasa',
                    value: '$servicesCount',
                    sub: 'aktif',
                    color: AppTheme.gold,
                  ),
                ),
              ),
              Container(width: 1, height: 34, color: AppTheme.cardBorder),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: _InventoryMiniMetric(
                    label: 'Produk Barang',
                    value: '$goodsCount',
                    sub: 'aktif',
                    color: AppTheme.brandBlue,
                  ),
                ),
              ),
              Container(width: 1, height: 34, color: AppTheme.cardBorder),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: onToggleLowStock,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: _InventoryMiniMetric(
                      label: 'Stok Menipis',
                      value: '$lowStockCount',
                      sub: lowStockActive ? 'filter aktif' : 'barang',
                      color: lowStockCount > 0
                          ? AppTheme.amber
                          : AppTheme.green,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InventoryMiniMetric extends StatelessWidget {
  const _InventoryMiniMetric({
    required this.label,
    required this.value,
    required this.sub,
    required this.color,
  });

  final String label;
  final String value;
  final String sub;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: AppTheme.muted,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 15,
              fontWeight: FontWeight.w800,
              fontFeatures: AppTheme.tabularNumbers,
            ),
          ),
        ),
        Text(
          sub,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: AppTheme.muted, fontSize: 10.5),
        ),
      ],
    );
  }
}

class _TypeSwitchButton extends StatelessWidget {
  const _TypeSwitchButton({
    required this.label,
    required this.selected,
    required this.activeColor,
    required this.onTap,
  });

  final String label;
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
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected ? Colors.white : AppTheme.muted,
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
            ),
          ),
        ),
      ),
    );
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({
    required this.record,
    required this.money,
    required this.onAdjustStock,
    required this.onEdit,
    required this.onToggleActive,
  });

  final ProductRecord record;
  final NumberFormat money;
  final VoidCallback onAdjustStock;
  final VoidCallback onEdit;
  final VoidCallback onToggleActive;

  @override
  Widget build(BuildContext context) {
    final product = record.product;
    final isService = product.itemType == 'jasa';
    final outOfStock = !isService && product.stock == 0;
    final lowStock = !isService && product.stock <= product.minimumStock;
    final margin = product.salePrice - product.costPrice;
    final stockColor = outOfStock
        ? AppTheme.red
        : lowStock
        ? const Color(0xFFB45309)
        : AppTheme.green;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: !product.active
                  ? AppTheme.surfaceBg
                  : isService
                  ? const Color(0xFFFEF3C7)
                  : const Color(0xFFE6F0FA),
              borderRadius: BorderRadius.circular(12),
            ),
            child: _ProductThumb(
              imagePath: product.imagePath,
              fallbackIcon: isService
                  ? Icons.print_rounded
                  : Icons.shopping_bag_outlined,
              iconColor: !product.active
                  ? AppTheme.muted
                  : isService
                  ? AppTheme.gold
                  : AppTheme.brandBlue,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      product.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                        color: AppTheme.ink,
                      ),
                    ),
                    _Pill(
                      text: isService ? 'JASA' : 'BARANG',
                      color: isService
                          ? const Color(0xFFB45309)
                          : AppTheme.brandBlue,
                      bg: isService
                          ? const Color(0xFFFEF3C7)
                          : const Color(0xFFE6F0FA),
                    ),
                    _Pill(
                      text: record.categoryName,
                      color: AppTheme.navy,
                      bg: AppTheme.surfaceBg,
                    ),
                    if (!product.active)
                      const _Pill(
                        text: 'Nonaktif',
                        color: AppTheme.muted,
                        bg: Color(0xFFF1F5F9),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 14,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'SKU ${product.sku}',
                      style: const TextStyle(
                        color: AppTheme.muted,
                        fontSize: 12,
                      ),
                    ),
                    if (isService)
                      _Pill(
                        text: 'Layanan • per ${record.unitName}',
                        color: AppTheme.green,
                        bg: AppTheme.green.withValues(alpha: 0.12),
                      )
                    else
                      _Pill(
                        text: 'Stok ${product.stock} ${record.unitName}',
                        color: stockColor,
                        bg: stockColor.withValues(alpha: 0.12),
                      ),
                    Text(
                      'Jual ${money.format(product.salePrice)}',
                      style: const TextStyle(
                        color: AppTheme.ink,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                        fontFeatures: AppTheme.tabularNumbers,
                      ),
                    ),
                    Text(
                      'Laba ${money.format(margin)}',
                      style: TextStyle(
                        color: margin >= 0 ? AppTheme.green : AppTheme.red,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                        fontFeatures: AppTheme.tabularNumbers,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (!isService)
            IconButton(
              tooltip: 'Sesuaikan stok',
              onPressed: onAdjustStock,
              icon: const Icon(Icons.tune_rounded, color: AppTheme.brandBlue),
            ),
          PopupMenuButton<String>(
            tooltip: 'Aksi item',
            onSelected: (value) {
              if (value == 'stock') onAdjustStock();
              if (value == 'edit') onEdit();
              if (value == 'toggle') onToggleActive();
            },
            itemBuilder: (context) => [
              if (!isService)
                const PopupMenuItem(
                  value: 'stock',
                  child: Text('Sesuaikan Stok'),
                ),
              const PopupMenuItem(value: 'edit', child: Text('Ubah Item')),
              PopupMenuItem(
                value: 'toggle',
                child: Text(product.active ? 'Nonaktifkan' : 'Aktifkan'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.color, required this.bg});

  final String text;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _EmptyProducts extends StatelessWidget {
  const _EmptyProducts({required this.onAddProduct, required this.onScanInput});

  final VoidCallback onAddProduct;
  final VoidCallback onScanInput;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 44, horizontal: 20),
        child: Column(
          children: [
            const Icon(
              Icons.inventory_2_outlined,
              size: 46,
              color: AppTheme.muted,
            ),
            const SizedBox(height: 12),
            const Text(
              'Belum ada item yang cocok',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
            const SizedBox(height: 4),
            const Text(
              'Tambahkan layanan Jasa (fotocopy/print) atau scan barcode Barang baru.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.muted, fontSize: 13),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: onAddProduct,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Tambah Manual'),
                ),
                OutlinedButton.icon(
                  onPressed: onScanInput,
                  icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                  label: const Text('Scan Barang Baru'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StockAdjustmentInput {
  const _StockAdjustmentInput({required this.delta, required this.reason});

  final int delta;
  final String reason;
}

class _StockAdjustmentDialog extends StatefulWidget {
  const _StockAdjustmentDialog({required this.record});

  final ProductRecord record;

  @override
  State<_StockAdjustmentDialog> createState() => _StockAdjustmentDialogState();
}

class _StockAdjustmentDialogState extends State<_StockAdjustmentDialog> {
  final _formKey = GlobalKey<FormState>();
  final _qtyController = TextEditingController();
  final _reasonController = TextEditingController();
  bool _isAddition = true;

  @override
  void dispose() {
    _qtyController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final qty = int.parse(_qtyController.text.trim());
    final delta = _isAddition ? qty : -qty;
    Navigator.pop(
      context,
      _StockAdjustmentInput(delta: delta, reason: _reasonController.text),
    );
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.record.product;
    return AlertDialog(
      title: const Text(
        'Sesuaikan Stok',
        style: TextStyle(fontWeight: FontWeight.w800),
      ),
      content: SizedBox(
        width: MediaQuery.sizeOf(context).width >= 600 ? 420 : null,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.softFill,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.cardBorder),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          product.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text(
                        'Saat ini: ${product.stock} ${widget.record.unitName}',
                        style: const TextStyle(
                          color: AppTheme.brandBlue,
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: true,
                      icon: Icon(Icons.add_circle_outline, size: 18),
                      label: Text('Tambah Stok'),
                    ),
                    ButtonSegment(
                      value: false,
                      icon: Icon(Icons.remove_circle_outline, size: 18),
                      label: Text('Kurangi Stok'),
                    ),
                  ],
                  selected: {_isAddition},
                  onSelectionChanged: (set) =>
                      setState(() => _isAddition = set.first),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _qtyController,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: _isAddition
                        ? 'Jumlah penambahan (${widget.record.unitName})'
                        : 'Jumlah pengurangan (${widget.record.unitName})',
                  ),
                  validator: (value) {
                    final parsed = int.tryParse(value?.trim() ?? '');
                    if (parsed == null || parsed <= 0) {
                      return 'Masukkan angka lebih dari 0.';
                    }
                    if (!_isAddition && parsed > product.stock) {
                      return 'Melebihi stok saat ini (${product.stock}).';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _reasonController,
                  decoration: const InputDecoration(
                    labelText: 'Alasan penyesuaian',
                    hintText: 'Contoh: Restok supplier, stok opname, rusak',
                  ),
                  validator: (value) {
                    if (value == null || value.trim().length < 3) {
                      return 'Alasan minimal 3 karakter.';
                    }
                    return null;
                  },
                  onFieldSubmitted: (_) => _submit(),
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
        FilledButton(onPressed: _submit, child: const Text('Simpan Stok')),
      ],
    );
  }
}

class _ProductFormDialog extends StatefulWidget {
  const _ProductFormDialog({
    required this.product,
    required this.initialType,
    this.initialBarcode,
    required this.categories,
    required this.units,
  });

  final Product? product;
  final String initialType;
  final String? initialBarcode;
  final List<Category> categories;
  final List<Unit> units;

  @override
  State<_ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends State<_ProductFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _sku;
  late final TextEditingController _barcode;
  late final TextEditingController _name;
  late final TextEditingController _cost;
  late final TextEditingController _price;
  late final TextEditingController _stock;
  late final TextEditingController _minimumStock;
  late final TextEditingController _note;
  late String _itemType;
  late String _categoryId;
  late String _unitId;
  String? _imagePath;
  bool _pickingImage = false;
  String? _error;

  bool get _isService => _itemType == 'jasa';

  @override
  void initState() {
    super.initState();
    final product = widget.product;
    _itemType = product?.itemType ?? widget.initialType;
    _sku = TextEditingController(
      text: product?.sku ?? widget.initialBarcode ?? '',
    );
    _barcode = TextEditingController(
      text: product?.barcode ?? widget.initialBarcode ?? '',
    );
    _name = TextEditingController(text: product?.name ?? '');
    _cost = TextEditingController(text: product?.costPrice.toString() ?? '0');
    _price = TextEditingController(text: product?.salePrice.toString() ?? '');
    _stock = TextEditingController(text: product?.stock.toString() ?? '0');
    _minimumStock = TextEditingController(
      text: product?.minimumStock.toString() ?? '0',
    );
    _note = TextEditingController(text: product?.note ?? '');
    _categoryId = product?.categoryId ?? widget.categories.first.id;
    _unitId = product?.unitId ?? widget.units.first.id;
    _imagePath = product?.imagePath;
  }

  @override
  void dispose() {
    _sku.dispose();
    _barcode.dispose();
    _name.dispose();
    _cost.dispose();
    _price.dispose();
    _stock.dispose();
    _minimumStock.dispose();
    _note.dispose();
    super.dispose();
  }

  int? _parseInteger(String value) => int.tryParse(value.trim());

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Wajib diisi.' : null;

  String? _nonNegativeInteger(String? value) {
    final number = value == null ? null : _parseInteger(value);
    return number == null || number < 0 ? 'Masukkan angka 0 atau lebih.' : null;
  }

  Future<void> _pickImage(ImageSource source) async {
    if (_pickingImage) return;
    setState(() => _pickingImage = true);
    try {
      final savedPath = await ProductImageStorage.pickAndSave(source);
      if (!mounted) return;
      setState(() {
        if (savedPath != null) _imagePath = savedPath;
        _pickingImage = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _pickingImage = false;
        _error = 'Gagal memilih gambar: $error';
      });
    }
  }

  Future<void> _scanBarcodeField() async {
    final code = await showBarcodeScannerDialog(
      context,
      title: 'Scan Barcode Barang',
      subtitle: 'Kode akan mengisi kolom Barcode secara otomatis',
    );
    if (code == null || !mounted) return;
    setState(() {
      _barcode.text = code;
      if (_sku.text.trim().isEmpty) {
        _sku.text = code;
      }
    });
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    try {
      final draft = ProductDraft(
        id: widget.product?.id,
        sku: _sku.text,
        barcode: _isService ? null : _barcode.text,
        name: _name.text,
        itemType: _itemType,
        categoryId: _categoryId,
        unitId: _unitId,
        costPrice: _parseInteger(_cost.text)!,
        salePrice: _parseInteger(_price.text)!,
        stock: _isService
            ? 0
            : (widget.product?.stock ?? _parseInteger(_stock.text)!),
        minimumStock: _isService ? 0 : _parseInteger(_minimumStock.text)!,
        imagePath: _imagePath,
        note: _note.text,
      );
      draft.validate();
      Navigator.pop(context, draft);
    } on FormatException catch (error) {
      setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dialogWidth = MediaQuery.sizeOf(context).width >= 600 ? 520.0 : null;
    return AlertDialog(
      title: Text(
        widget.product == null ? 'Tambah Barang / Jasa' : 'Ubah Barang / Jasa',
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      content: SizedBox(
        width: dialogWidth,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'jasa',
                      icon: Icon(Icons.print_rounded, size: 18),
                      label: Text('Jasa'),
                    ),
                    ButtonSegment(
                      value: 'barang',
                      icon: Icon(Icons.shopping_bag_outlined, size: 18),
                      label: Text('Barang'),
                    ),
                  ],
                  selected: {_itemType},
                  onSelectionChanged: (selected) =>
                      setState(() => _itemType = selected.first),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.softFill,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.cardBorder),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.cardBorder),
                        ),
                        child: _ProductThumb(
                          imagePath: _imagePath,
                          fallbackIcon: Icons.add_photo_alternate_outlined,
                          iconColor: AppTheme.muted,
                          iconSize: 28,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Foto Barang (Opsional)',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: AppTheme.ink,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (ProductImageStorage.supportsCamera)
                                  OutlinedButton.icon(
                                    onPressed: _pickingImage
                                        ? null
                                        : () => _pickImage(ImageSource.camera),
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(0, 34),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.camera_alt_outlined,
                                      size: 15,
                                    ),
                                    label: const Text(
                                      'Kamera',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                  ),
                                OutlinedButton.icon(
                                  onPressed: _pickingImage
                                      ? null
                                      : () => _pickImage(ImageSource.gallery),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 34),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.photo_library_outlined,
                                    size: 15,
                                  ),
                                  label: Text(
                                    ProductImageStorage.supportsCamera
                                        ? 'Galeri'
                                        : 'Pilih Gambar',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                                if (_imagePath != null)
                                  TextButton(
                                    onPressed: () =>
                                        setState(() => _imagePath = null),
                                    style: TextButton.styleFrom(
                                      foregroundColor: AppTheme.red,
                                      minimumSize: const Size(0, 34),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                    ),
                                    child: const Text(
                                      'Hapus',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (_isService)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF3C7).withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 16,
                            color: Color(0xFFB45309),
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Item Jasa tidak dibatasi stok dan selalu tersedia di kasir.',
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(0xFF92400E),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                _field(
                  _name,
                  _isService
                      ? 'Nama jasa (cth: Fotocopy A4 B/W)'
                      : 'Nama barang (cth: Pulpen Pilot)',
                  autofocus: widget.initialBarcode != null,
                  validator: _required,
                ),
                _field(
                  _sku,
                  _isService ? 'Kode / SKU (cth: FC-A4)' : 'SKU / kode barang',
                  textCapitalization: TextCapitalization.characters,
                  validator: _required,
                ),
                if (!_isService)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: TextFormField(
                      controller: _barcode,
                      decoration: InputDecoration(
                        labelText: 'Barcode (opsional)',
                        suffixIcon: IconButton(
                          tooltip: 'Scan barcode dengan kamera',
                          onPressed: _scanBarcodeField,
                          icon: const Icon(
                            Icons.qr_code_scanner_rounded,
                            color: AppTheme.brandBlue,
                          ),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _categoryId,
                        decoration: const InputDecoration(
                          labelText: 'Kategori',
                        ),
                        items: widget.categories
                            .map(
                              (category) => DropdownMenuItem(
                                value: category.id,
                                child: Text(category.name),
                              ),
                            )
                            .toList(),
                        onChanged: (value) =>
                            setState(() => _categoryId = value!),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _unitId,
                        decoration: const InputDecoration(labelText: 'Satuan'),
                        items: widget.units
                            .map(
                              (unit) => DropdownMenuItem(
                                value: unit.id,
                                child: Text(unit.name),
                              ),
                            )
                            .toList(),
                        onChanged: (value) => setState(() => _unitId = value!),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: _field(
                        _cost,
                        _isService ? 'Modal / HPP (Rp)' : 'Harga beli (Rp)',
                        keyboardType: TextInputType.number,
                        validator: _nonNegativeInteger,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _field(
                        _price,
                        'Harga jual (Rp)',
                        keyboardType: TextInputType.number,
                        validator: _nonNegativeInteger,
                      ),
                    ),
                  ],
                ),
                if (!_isService)
                  Row(
                    children: [
                      Expanded(
                        child: _field(
                          _stock,
                          widget.product == null
                              ? 'Stok awal'
                              : 'Stok saat ini',
                          keyboardType: TextInputType.number,
                          readOnly: widget.product != null,
                          validator: _nonNegativeInteger,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _field(
                          _minimumStock,
                          'Batas stok menipis',
                          keyboardType: TextInputType.number,
                          validator: _nonNegativeInteger,
                        ),
                      ),
                    ],
                  ),
                _field(_note, 'Catatan (opsional)', maxLines: 2),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _error!,
                        style: const TextStyle(color: AppTheme.red),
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
        FilledButton(onPressed: _submit, child: const Text('Simpan')),
      ],
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    TextCapitalization textCapitalization = TextCapitalization.none,
    int maxLines = 1,
    bool readOnly = false,
    bool autofocus = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TextFormField(
        controller: controller,
        autofocus: autofocus,
        validator: validator,
        keyboardType: keyboardType,
        textCapitalization: textCapitalization,
        maxLines: maxLines,
        readOnly: readOnly,
        decoration: InputDecoration(labelText: label),
      ),
    );
  }
}

class _ProductThumb extends StatelessWidget {
  const _ProductThumb({
    required this.imagePath,
    required this.fallbackIcon,
    required this.iconColor,
    this.iconSize = 21,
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
            child: Icon(fallbackIcon, color: iconColor, size: iconSize),
          ),
        );
      }
    }
    return Center(
      child: Icon(fallbackIcon, color: iconColor, size: iconSize),
    );
  }
}

class _CreateCategoryDialog extends StatefulWidget {
  const _CreateCategoryDialog();

  @override
  State<_CreateCategoryDialog> createState() => _CreateCategoryDialogState();
}

class _CreateCategoryDialogState extends State<_CreateCategoryDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        'Tambah Kategori',
        style: TextStyle(fontWeight: FontWeight.w800),
      ),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(
          labelText: 'Nama kategori',
          hintText: 'Contoh: Fotocopy, Print, Jilid, ATK',
        ),
        onSubmitted: (value) => Navigator.pop(context, value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
