import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/database/app_database.dart';
import '../../../core/printing/thermal_receipt_printer.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../products/domain/product_repository.dart';
import '../../products/presentation/product_providers.dart';
import '../domain/transaction_repository.dart';
import 'transaction_providers.dart';

class TransactionsPage extends ConsumerStatefulWidget {
  const TransactionsPage({super.key});

  @override
  ConsumerState<TransactionsPage> createState() => _TransactionsPageState();
}

class _TransactionsPageState extends ConsumerState<TransactionsPage> {
  final _searchController = TextEditingController();
  String _status = 'Semua';
  String _paymentMethod = 'Semua';
  bool _hideAmounts = false;

  TransactionRepository get _repository =>
      ref.read(transactionRepositoryProvider);

  NumberFormat get _money =>
      NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);

  String _displayMoney(int amount) =>
      _hideAmounts ? 'Rp ••••••' : _money.format(amount);

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openDetails(TransactionRecord record) async {
    try {
      final items = await _repository.getItems(record.sale.id);
      if (!mounted) return;
      final user = ref.read(authProvider).user;
      final isOwner = (user?.role.toLowerCase() ?? 'owner') == 'owner';
      final isCompleted = record.sale.status == 'completed';

      final action = await showDialog<_DetailAction>(
        context: context,
        builder: (context) => _TransactionDetailsDialog(
          record: record,
          items: items,
          canModify: isOwner,
          canEditOrCancel: isOwner && isCompleted,
        ),
      );
      if (!mounted || action == null) return;
      switch (action) {
        case _DetailAction.edit:
          await _editSale(record, initialItems: items);
        case _DetailAction.cancel:
          await _cancelSale(record);
        case _DetailAction.delete:
          await _deleteSale(record);
      }
    } catch (error) {
      _showMessage('Gagal membuka rincian transaksi: $error');
    }
  }

  Future<void> _editSale(
    TransactionRecord record, {
    List<SaleItem>? initialItems,
  }) async {
    try {
      final items = initialItems ?? await _repository.getItems(record.sale.id);
      final catalog = await ref
          .read(productRepositoryProvider)
          .watchProducts(search: '', includeInactive: true)
          .first;
      if (!mounted) return;

      final payload = await showDialog<_EditSalePayload>(
        context: context,
        builder: (context) => _EditTransactionDialog(
          record: record,
          items: items,
          catalog: catalog,
        ),
      );
      if (payload == null || !mounted) return;

      final actor = await ref.read(authProvider.notifier).ensureActiveUser();
      await _repository.updateSale(
        saleId: record.sale.id,
        actorId: actor.id,
        lines: payload.lines,
        paymentMethod: payload.paymentMethod,
        amountTendered: payload.amountTendered,
      );
      _showMessage('Transaksi ${record.sale.number} berhasil diperbarui.');
    } catch (error) {
      _showMessage(error.toString().replaceFirst('FormatException: ', ''));
    }
  }

  Future<void> _cancelSale(TransactionRecord record) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => _CancelSaleDialog(saleNumber: record.sale.number),
    );
    if (reason == null || !mounted) return;

    try {
      final actor = await ref.read(authProvider.notifier).ensureActiveUser();
      await _repository.cancelSale(
        saleId: record.sale.id,
        actorId: actor.id,
        reason: reason,
      );
      _showMessage('Transaksi dibatalkan dan stok telah dikembalikan.');
    } catch (error) {
      _showMessage(error.toString().replaceFirst('FormatException: ', ''));
    }
  }

  Future<void> _deleteSale(TransactionRecord record) async {
    final isCompleted = record.sale.status == 'completed';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'Hapus Riwayat Transaksi',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Hapus permanen transaksi ${record.sale.number}?',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              isCompleted
                  ? 'Transaksi ini akan dihapus dari riwayat dan stok barang yang terjual akan dikembalikan secara otomatis.'
                  : 'Riwayat transaksi yang sudah dibatalkan ini akan dihapus permanen.',
              style: const TextStyle(color: AppTheme.muted, fontSize: 13),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.red),
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: const Text('Hapus Permanen'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final actor = await ref.read(authProvider.notifier).ensureActiveUser();
      await _repository.deleteSale(saleId: record.sale.id, actorId: actor.id);
      _showMessage('Riwayat transaksi ${record.sale.number} telah dihapus.');
    } catch (error) {
      _showMessage(error.toString().replaceFirst('FormatException: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final transactions = _repository.watchTransactions(
      search: _searchController.text,
      status: _status,
    );
    return Scaffold(
      body: StreamBuilder<List<TransactionRecord>>(
        stream: transactions,
        builder: (context, snapshot) {
          final allRecords = snapshot.data ?? const <TransactionRecord>[];
          final records = allRecords.where((record) {
            if (_paymentMethod != 'Semua' &&
                record.sale.paymentMethod != _paymentMethod) {
              return false;
            }
            return true;
          }).toList();

          final completedSales = records
              .where((r) => r.sale.status == 'completed')
              .toList();
          final cancelledCount = records
              .where((r) => r.sale.status == 'voided')
              .length;
          final totalRevenue = completedSales.fold<int>(
            0,
            (sum, r) => sum + r.sale.total,
          );
          final averageSale = completedSales.isEmpty
              ? 0
              : (totalRevenue / completedSales.length).round();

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
                        MediaQuery.paddingOf(context).top + 18,
                        wide ? 28 : 18,
                        86,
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
                              Icons.receipt_long_rounded,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Riwayat Transaksi',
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
                                  'Rincian, edit & hapus transaksi penjualan',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Overlapping Floating Summary Card matching Beranda
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        wide ? 28 : 16,
                        MediaQuery.paddingOf(context).top + 78,
                        wide ? 28 : 16,
                        0,
                      ),
                      child: _FloatingTransactionSummaryCard(
                        revenueText: _displayMoney(totalRevenue),
                        averageText: _displayMoney(averageSale),
                        completedCount: completedSales.length,
                        cancelledCount: cancelledCount,
                        hideAmounts: _hideAmounts,
                        onToggleHide: () =>
                            setState(() => _hideAmounts = !_hideAmounts),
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
                    TextField(
                      controller: _searchController,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _searchController.text.isEmpty
                            ? null
                            : IconButton(
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() {});
                                },
                                icon: const Icon(Icons.close_rounded),
                              ),
                        hintText: 'Cari nomor transaksi...',
                      ),
                    ),
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final status in const [
                            'Semua',
                            'Selesai',
                            'Dibatalkan',
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(status),
                                selected: _status == status,
                                showCheckmark: false,
                                onSelected: (_) =>
                                    setState(() => _status = status),
                              ),
                            ),
                          const SizedBox(width: 6),
                          for (final method in const [
                            'Semua',
                            'Tunai',
                            'Transfer',
                            'QRIS',
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: FilterChip(
                                label: Text(
                                  method == 'Semua' ? 'Semua Metode' : method,
                                ),
                                selected: _paymentMethod == method,
                                showCheckmark: false,
                                onSelected: (_) =>
                                    setState(() => _paymentMethod = method),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (snapshot.hasError)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'Gagal memuat transaksi: ${snapshot.error}',
                          ),
                        ),
                      )
                    else if (!snapshot.hasData)
                      const Padding(
                        padding: EdgeInsets.all(40),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (records.isEmpty)
                      const _EmptyTransactions()
                    else
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            for (
                              var index = 0;
                              index < records.length;
                              index++
                            ) ...[
                              _TransactionTile(
                                record: records[index],
                                amountText: _displayMoney(
                                  records[index].sale.total,
                                ),
                                onOpenDetails: () =>
                                    _openDetails(records[index]),
                                onEdit: () => _editSale(records[index]),
                                onCancel: () => _cancelSale(records[index]),
                                onDelete: () => _deleteSale(records[index]),
                              ),
                              if (index < records.length - 1)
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

class _FloatingTransactionSummaryCard extends StatelessWidget {
  const _FloatingTransactionSummaryCard({
    required this.revenueText,
    required this.averageText,
    required this.completedCount,
    required this.cancelledCount,
    required this.hideAmounts,
    required this.onToggleHide,
  });

  final String revenueText;
  final String averageText;
  final int completedCount;
  final int cancelledCount;
  final bool hideAmounts;
  final VoidCallback onToggleHide;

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
                  'Total Omzet (Selesai)',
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
              revenueText,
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
                  child: _SummaryMiniItem(
                    label: 'Selesai',
                    value: '$completedCount',
                    sub: 'transaksi',
                    color: AppTheme.green,
                  ),
                ),
              ),
              Container(width: 1, height: 34, color: AppTheme.cardBorder),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: _SummaryMiniItem(
                    label: 'Rata-rata',
                    value: averageText,
                    sub: 'per struk',
                    color: AppTheme.brandBlue,
                  ),
                ),
              ),
              Container(width: 1, height: 34, color: AppTheme.cardBorder),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: _SummaryMiniItem(
                    label: 'Dibatalkan',
                    value: '$cancelledCount',
                    sub: 'transaksi',
                    color: cancelledCount > 0 ? AppTheme.red : AppTheme.muted,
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

class _SummaryMiniItem extends StatelessWidget {
  const _SummaryMiniItem({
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

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({
    required this.record,
    required this.amountText,
    required this.onOpenDetails,
    required this.onEdit,
    required this.onCancel,
    required this.onDelete,
  });

  final TransactionRecord record;
  final String amountText;
  final VoidCallback onOpenDetails;
  final VoidCallback onEdit;
  final VoidCallback onCancel;
  final VoidCallback onDelete;

  IconData _methodIcon(String method) {
    return switch (method) {
      'Transfer' => Icons.account_balance_outlined,
      'QRIS' => Icons.qr_code_2_rounded,
      _ => Icons.payments_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    final sale = record.sale;
    final isCancelled = sale.status == 'voided';
    return InkWell(
      onTap: onOpenDetails,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 8, 13),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: isCancelled
                    ? AppTheme.red.withValues(alpha: 0.1)
                    : const Color(0xFFE6F0FA),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                isCancelled
                    ? Icons.block_rounded
                    : _methodIcon(sale.paymentMethod),
                color: isCancelled ? AppTheme.red : AppTheme.brandBlue,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    sale.number,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      color: AppTheme.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _StatusBadge(cancelled: isCancelled),
                      Text(
                        '${DateFormat('dd MMM, HH:mm', 'id_ID').format(sale.createdAt)} • ${sale.paymentMethod}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppTheme.muted,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  amountText,
                  style: TextStyle(
                    color: isCancelled ? AppTheme.muted : AppTheme.navy,
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                    decoration: isCancelled ? TextDecoration.lineThrough : null,
                    fontFeatures: AppTheme.tabularNumbers,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Rincian',
                  style: TextStyle(
                    color: AppTheme.brandBlue,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            PopupMenuButton<String>(
              tooltip: 'Menu transaksi',
              onSelected: (value) {
                switch (value) {
                  case 'details':
                    onOpenDetails();
                  case 'edit':
                    onEdit();
                  case 'cancel':
                    onCancel();
                  case 'delete':
                    onDelete();
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'details',
                  child: Row(
                    children: [
                      Icon(Icons.receipt_long_outlined, size: 18),
                      SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'Rincian Transaksi',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!isCancelled)
                  const PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(
                          Icons.edit_outlined,
                          size: 18,
                          color: AppTheme.brandBlue,
                        ),
                        SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            'Edit Transaksi',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (!isCancelled)
                  const PopupMenuItem(
                    value: 'cancel',
                    child: Row(
                      children: [
                        Icon(
                          Icons.block_rounded,
                          size: 18,
                          color: AppTheme.amber,
                        ),
                        SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            'Batalkan Transaksi',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: 'delete',
                  child: Row(
                    children: [
                      Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: AppTheme.red,
                      ),
                      SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'Hapus Riwayat',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: AppTheme.red),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.cancelled});

  final bool cancelled;

  @override
  Widget build(BuildContext context) {
    final color = cancelled ? AppTheme.red : AppTheme.green;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        cancelled ? 'Dibatalkan' : 'Selesai',
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _EmptyTransactions extends StatelessWidget {
  const _EmptyTransactions();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 48, horizontal: 20),
        child: Column(
          children: [
            Icon(Icons.receipt_long_outlined, size: 46, color: AppTheme.muted),
            SizedBox(height: 10),
            Text(
              'Belum ada transaksi',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
            SizedBox(height: 4),
            Text(
              'Transaksi yang selesai akan tercatat otomatis di sini.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.muted, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

enum _DetailAction { edit, cancel, delete }

class _TransactionDetailsDialog extends StatelessWidget {
  const _TransactionDetailsDialog({
    required this.record,
    required this.items,
    required this.canModify,
    required this.canEditOrCancel,
  });

  final TransactionRecord record;
  final List<SaleItem> items;
  final bool canModify;
  final bool canEditOrCancel;

  @override
  Widget build(BuildContext context) {
    final sale = record.sale;
    final money = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );
    final totalProfit = items.fold<int>(
      0,
      (sum, item) => sum + (item.lineTotal - item.totalCost),
    );

    final thermalData = ThermalReceiptData(
      number: sale.number,
      createdAt: sale.createdAt,
      cashierName: record.cashierName,
      paymentMethod: sale.paymentMethod,
      subtotal: sale.subtotal,
      total: sale.total,
      paid: sale.paid,
      change: sale.change,
      items: items
          .map(
            (item) => ThermalReceiptItem(
              name: item.productName,
              quantity: item.quantity,
              unitPrice: item.unitPrice,
              lineTotal: item.lineTotal,
            ),
          )
          .toList(),
    );

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 480,
          maxHeight: MediaQuery.sizeOf(context).height * 0.82,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Rincian Transaksi',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  _StatusBadge(cancelled: sale.status == 'voided'),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                sale.number,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${DateFormat('dd MMM yyyy, HH:mm', 'id_ID').format(sale.createdAt)} • Kasir: ${record.cashierName}',
                style: const TextStyle(color: AppTheme.muted, fontSize: 12),
              ),
              const Divider(height: 20),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const Divider(height: 14),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.productName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                'SKU ${item.sku}  •  ${item.quantity} × ${money.format(item.unitPrice)}',
                                style: const TextStyle(
                                  color: AppTheme.muted,
                                  fontSize: 12,
                                  fontFeatures: AppTheme.tabularNumbers,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          money.format(item.lineTotal),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontFeatures: AppTheme.tabularNumbers,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              const Divider(height: 18),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.softFill,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.cardBorder),
                ),
                child: Column(
                  children: [
                    _DetailRow(
                      label: 'Subtotal (${items.length} item)',
                      value: money.format(sale.subtotal),
                    ),
                    _DetailRow(
                      label: 'Total Tagihan',
                      value: money.format(sale.total),
                      bold: true,
                    ),
                    _DetailRow(
                      label: 'Metode Pembayaran',
                      value: sale.paymentMethod,
                    ),
                    _DetailRow(
                      label: 'Dibayar',
                      value: money.format(sale.paid),
                    ),
                    _DetailRow(
                      label: 'Kembalian',
                      value: money.format(sale.change),
                    ),
                    if (sale.status == 'completed')
                      _DetailRow(
                        label: 'Estimasi Laba',
                        value: money.format(totalProfit),
                        accent: AppTheme.green,
                      ),
                  ],
                ),
              ),
              if (sale.status == 'voided') ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.red.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'Alasan dibatalkan: ${sale.cancellationReason ?? '-'}',
                    style: const TextStyle(
                      color: AppTheme.red,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => ThermalReceiptPrinter.showPrintDialog(
                      context,
                      thermalData,
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    icon: const Icon(Icons.print_rounded, size: 16),
                    label: const Text('Cetak Struk'),
                  ),
                  if (canEditOrCancel)
                    OutlinedButton.icon(
                      onPressed: () =>
                          Navigator.pop(context, _DetailAction.edit),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Edit'),
                    ),
                  if (canEditOrCancel)
                    OutlinedButton.icon(
                      onPressed: () =>
                          Navigator.pop(context, _DetailAction.cancel),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFB45309),
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      icon: const Icon(Icons.block_rounded, size: 16),
                      label: const Text('Batalkan'),
                    ),
                  if (canModify)
                    OutlinedButton.icon(
                      onPressed: () =>
                          Navigator.pop(context, _DetailAction.delete),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.red,
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      icon: const Icon(Icons.delete_outline_rounded, size: 16),
                      label: const Text('Hapus'),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Tutup'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditSalePayload {
  const _EditSalePayload({
    required this.lines,
    required this.paymentMethod,
    required this.amountTendered,
  });

  final List<EditedSaleLine> lines;
  final String paymentMethod;
  final int amountTendered;
}

class _EditableLine {
  _EditableLine({
    required this.productId,
    required this.productName,
    required this.unitPrice,
    required this.quantity,
  });

  final String productId;
  final String productName;
  final int unitPrice;
  int quantity;
}

class _EditTransactionDialog extends StatefulWidget {
  const _EditTransactionDialog({
    required this.record,
    required this.items,
    required this.catalog,
  });

  final TransactionRecord record;
  final List<SaleItem> items;
  final List<ProductRecord> catalog;

  @override
  State<_EditTransactionDialog> createState() => _EditTransactionDialogState();
}

class _EditTransactionDialogState extends State<_EditTransactionDialog> {
  final _formKey = GlobalKey<FormState>();
  late final List<_EditableLine> _lines;
  late final TextEditingController _amountController;
  late String _paymentMethod;

  NumberFormat get _money =>
      NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);

  int get _total => _lines.fold<int>(
    0,
    (sum, line) => sum + (line.unitPrice * line.quantity),
  );

  int? get _amount =>
      int.tryParse(_amountController.text.replaceAll(RegExp(r'[^0-9]'), ''));

  @override
  void initState() {
    super.initState();
    _lines = widget.items
        .map(
          (item) => _EditableLine(
            productId: item.productId,
            productName: item.productName,
            unitPrice: item.unitPrice,
            quantity: item.quantity,
          ),
        )
        .toList();
    _paymentMethod = widget.record.sale.paymentMethod;
    _amountController = TextEditingController(
      text: '${widget.record.sale.paid}',
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  void _syncPaidIfNeeded(int previousTotal) {
    final nextTotal = _total;
    if (_paymentMethod != 'Tunai' || (_amount ?? 0) == previousTotal) {
      _amountController.text = '$nextTotal';
    }
  }

  void _changeQty(int index, int nextQty) {
    if (nextQty <= 0) {
      if (_lines.length <= 1) return;
      final prevTotal = _total;
      setState(() {
        _lines.removeAt(index);
        _syncPaidIfNeeded(prevTotal);
      });
      return;
    }
    final prevTotal = _total;
    setState(() {
      _lines[index].quantity = nextQty;
      _syncPaidIfNeeded(prevTotal);
    });
  }

  void _addCatalogItem(ProductRecord record) {
    final prevTotal = _total;
    final existingIdx = _lines.indexWhere(
      (line) => line.productId == record.product.id,
    );
    setState(() {
      if (existingIdx >= 0) {
        _lines[existingIdx].quantity += 1;
      } else {
        _lines.add(
          _EditableLine(
            productId: record.product.id,
            productName: record.product.name,
            unitPrice: record.product.salePrice,
            quantity: 1,
          ),
        );
      }
      _syncPaidIfNeeded(prevTotal);
    });
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      _EditSalePayload(
        lines: _lines
            .map(
              (line) => EditedSaleLine(
                productId: line.productId,
                quantity: line.quantity,
              ),
            )
            .toList(),
        paymentMethod: _paymentMethod,
        amountTendered: _paymentMethod == 'Tunai' ? _amount! : _total,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeCatalog = widget.catalog
        .where((r) => r.product.active)
        .toList();

    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Edit Transaksi',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          ),
          Text(
            widget.record.sale.number,
            style: const TextStyle(fontSize: 12, color: AppTheme.muted),
          ),
        ],
      ),
      content: SizedBox(
        width: MediaQuery.sizeOf(context).width >= 600 ? 480 : null,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Daftar Item',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    if (activeCatalog.isNotEmpty)
                      PopupMenuButton<ProductRecord>(
                        tooltip: 'Tambah item ke transaksi',
                        onSelected: _addCatalogItem,
                        itemBuilder: (context) => [
                          for (final item in activeCatalog)
                            PopupMenuItem(
                              value: item,
                              child: Text(
                                '${item.product.name} (${_money.format(item.product.salePrice)})',
                              ),
                            ),
                        ],
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.add_circle_outline_rounded,
                                size: 17,
                                color: AppTheme.brandBlue,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Tambah Item',
                                style: TextStyle(
                                  color: AppTheme.brandBlue,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                for (var index = 0; index < _lines.length; index++) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.softFill,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.cardBorder),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _lines[index].productName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                '${_money.format(_lines[index].unitPrice)} × ${_lines[index].quantity} = ${_money.format(_lines[index].unitPrice * _lines[index].quantity)}',
                                style: const TextStyle(
                                  color: AppTheme.brandBlue,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: AppTheme.tabularNumbers,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed:
                              _lines.length <= 1 && _lines[index].quantity <= 1
                              ? null
                              : () => _changeQty(
                                  index,
                                  _lines[index].quantity - 1,
                                ),
                          icon: Icon(
                            _lines[index].quantity == 1 && _lines.length > 1
                                ? Icons.delete_outline_rounded
                                : Icons.remove_circle_outline_rounded,
                            size: 19,
                            color:
                                _lines[index].quantity == 1 && _lines.length > 1
                                ? AppTheme.red
                                : AppTheme.ink,
                          ),
                        ),
                        Text(
                          '${_lines[index].quantity}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontFeatures: AppTheme.tabularNumbers,
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: () =>
                              _changeQty(index, _lines[index].quantity + 1),
                          icon: const Icon(
                            Icons.add_circle_outline_rounded,
                            size: 19,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _paymentMethod,
                  decoration: const InputDecoration(
                    labelText: 'Metode Pembayaran',
                  ),
                  items: const [
                    DropdownMenuItem(value: 'Tunai', child: Text('Tunai')),
                    DropdownMenuItem(
                      value: 'Transfer',
                      child: Text('Transfer'),
                    ),
                    DropdownMenuItem(value: 'QRIS', child: Text('QRIS')),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      _paymentMethod = value;
                      if (value != 'Tunai') {
                        _amountController.text = '$_total';
                      }
                    });
                  },
                ),
                if (_paymentMethod == 'Tunai') ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _amountController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Uang diterima (Rp)',
                    ),
                    validator: (value) {
                      final amount = value == null
                          ? null
                          : int.tryParse(
                              value.replaceAll(RegExp(r'[^0-9]'), ''),
                            );
                      if (amount == null) return 'Masukkan nominal pembayaran.';
                      if (amount < _total) {
                        return 'Uang diterima kurang dari total.';
                      }
                      return null;
                    },
                  ),
                ],
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE6F0FA),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: ListenableBuilder(
                    listenable: _amountController,
                    builder: (context, _) {
                      final paid = _paymentMethod == 'Tunai'
                          ? (_amount ?? 0)
                          : _total;
                      final change = paid >= _total ? paid - _total : 0;
                      return Column(
                        children: [
                          _DetailRow(
                            label: 'Total Baru',
                            value: _money.format(_total),
                            bold: true,
                          ),
                          _DetailRow(
                            label: 'Kembalian',
                            value: _money.format(change),
                            accent: AppTheme.green,
                          ),
                        ],
                      );
                    },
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
          icon: const Icon(Icons.save_outlined, size: 18),
          label: const Text('Simpan Perubahan'),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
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
      ),
    );
  }
}

class _CancelSaleDialog extends StatefulWidget {
  const _CancelSaleDialog({required this.saleNumber});

  final String saleNumber;

  @override
  State<_CancelSaleDialog> createState() => _CancelSaleDialogState();
}

class _CancelSaleDialogState extends State<_CancelSaleDialog> {
  final _formKey = GlobalKey<FormState>();
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, _controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Batalkan Transaksi',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                ),
                const SizedBox(height: 6),
                Text(
                  'Nomor ${widget.saleNumber}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.brandBlue,
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _controller,
                  autofocus: true,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Alasan pembatalan',
                    hintText: 'Contoh: salah input barang',
                  ),
                  validator: (value) {
                    if (value == null || value.trim().length < 4) {
                      return 'Alasan pembatalan minimal 4 karakter.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                const Text(
                  'Stok barang dikembalikan otomatis dan alasan tercatat. Riwayat transaksi tetap tersimpan.',
                  style: TextStyle(color: AppTheme.muted, fontSize: 12),
                ),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Kembali'),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.amber,
                      ),
                      onPressed: _submit,
                      child: const Text('Batalkan Transaksi'),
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
