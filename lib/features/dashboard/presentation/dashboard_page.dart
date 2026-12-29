import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/database/app_database.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/dashboard_providers.dart';

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  DashboardPeriod _period = DashboardPeriod.today;
  bool _hideAmounts = false;

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 11) return 'Selamat Pagi';
    if (hour < 15) return 'Selamat Siang';
    if (hour < 18) return 'Selamat Sore';
    return 'Selamat Malam';
  }

  NumberFormat get _money =>
      NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);

  String _displayMoney(int amount) =>
      _hideAmounts ? 'Rp ••••••' : _money.format(amount);

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final summaryAsync = ref.watch(dashboardSummaryProvider(_period));
    final todayLabel = DateFormat(
      'EEEE, dd MMM yyyy',
      'id_ID',
    ).format(DateTime.now());
    final wide = MediaQuery.sizeOf(context).width >= 900;

    return Scaffold(
      body: CustomScrollView(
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
                        width: 44,
                        height: 44,
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(13),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.14),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.asset(
                            'assets/images/logo_mbak_umi.png',
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$_greeting, ${user?.displayName ?? 'Mbak Umi'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Fotocopy Mbak Umi • $todayLabel',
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
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Pengaturan Printer Thermal',
                        onPressed: () => context.go('/printer'),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.16),
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.print_rounded, size: 19),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.circle,
                              size: 8,
                              color: Color(0xFF4ADE80),
                            ),
                            SizedBox(width: 5),
                            Text(
                              'Lokal',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                // Floating Omzet Summary Card overlapping the curved header
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    wide ? 28 : 16,
                    MediaQuery.paddingOf(context).top + 78,
                    wide ? 28 : 16,
                    0,
                  ),
                  child: summaryAsync.when(
                    loading: () => const Card(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    ),
                    error: (error, _) => Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text('Gagal memuat ringkasan: $error'),
                      ),
                    ),
                    data: (summary) => _FloatingOmzetCard(
                      period: _period,
                      onPeriodChanged: (p) => setState(() => _period = p),
                      revenueText: _displayMoney(summary.revenue),
                      profitText: _displayMoney(summary.estimatedProfit),
                      hideAmounts: _hideAmounts,
                      onToggleHide: () =>
                          setState(() => _hideAmounts = !_hideAmounts),
                      summary: summary,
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
                // BRImo-inspired Quick Actions + Scan Menu
                _QuickMenuCard(
                  onKasirJasa: () => context.go('/cashier?type=jasa'),
                  onKasirBarang: () => context.go('/cashier?type=barang'),
                  onProducts: () => context.go('/products'),
                  onTransactions: () => context.go('/transactions'),
                  onScanKasir: () => context.go('/cashier?scan=1'),
                  onScanInputBarang: () => context.go('/products?scan=1'),
                ),
                const SizedBox(height: 18),
                summaryAsync.when(
                  loading: () => const SizedBox.shrink(),
                  error: (_, _) => const SizedBox.shrink(),
                  data: (summary) => LayoutBuilder(
                    builder: (context, constraints) {
                      final twoCol = constraints.maxWidth >= 860;
                      final recentCard = _RecentTransactionsCard(
                        sales: summary.recentSales,
                        money: _money,
                        hideAmounts: _hideAmounts,
                        onViewAll: () => context.go('/transactions'),
                        onTapSale: () => context.go('/transactions'),
                      );
                      final sideCards = Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _PaymentBreakdownCard(
                            revenue: summary.revenue,
                            byMethod: summary.revenueByPaymentMethod,
                            displayMoney: _displayMoney,
                          ),
                          const SizedBox(height: 16),
                          _LowStockCard(
                            products: summary.lowStockProducts,
                            totalLowStock: summary.lowStockCount,
                            onManageProducts: () => context.go('/products'),
                          ),
                        ],
                      );

                      if (!twoCol) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            recentCard,
                            const SizedBox(height: 16),
                            sideCards,
                          ],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 3, child: recentCard),
                          const SizedBox(width: 16),
                          Expanded(flex: 2, child: sideCards),
                        ],
                      );
                    },
                  ),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingOmzetCard extends StatelessWidget {
  const _FloatingOmzetCard({
    required this.period,
    required this.onPeriodChanged,
    required this.revenueText,
    required this.profitText,
    required this.hideAmounts,
    required this.onToggleHide,
    required this.summary,
  });

  final DashboardPeriod period;
  final ValueChanged<DashboardPeriod> onPeriodChanged;
  final String revenueText;
  final String profitText;
  final bool hideAmounts;
  final VoidCallback onToggleHide;
  final DashboardSummary summary;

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
                  'Omzet Penjualan',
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
                fontSize: 28,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.5,
                fontFeatures: AppTheme.tabularNumbers,
              ),
            ),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final p in DashboardPeriod.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => onPeriodChanged(p),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: period == p
                              ? AppTheme.brandBlue
                              : AppTheme.surfaceBg,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          p.label,
                          style: TextStyle(
                            color: period == p ? Colors.white : AppTheme.muted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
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
                  child: _MiniMetric(
                    label: 'Transaksi',
                    value: '${summary.completedCount}',
                    sub: '${summary.itemsSold} item',
                    color: AppTheme.brandBlue,
                  ),
                ),
              ),
              Container(width: 1, height: 34, color: AppTheme.cardBorder),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: _MiniMetric(
                    label: 'Estimasi Laba',
                    value: profitText,
                    sub:
                        'Margin ${summary.profitMarginPercent.toStringAsFixed(0)}%',
                    color: AppTheme.green,
                  ),
                ),
              ),
              Container(width: 1, height: 34, color: AppTheme.cardBorder),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: _MiniMetric(
                    label: 'Stok Menipis',
                    value: '${summary.lowStockCount}',
                    sub: 'barang',
                    color: summary.lowStockCount > 0
                        ? AppTheme.gold
                        : AppTheme.green,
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

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({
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

class _QuickMenuCard extends StatelessWidget {
  const _QuickMenuCard({
    required this.onKasirJasa,
    required this.onKasirBarang,
    required this.onProducts,
    required this.onTransactions,
    required this.onScanKasir,
    required this.onScanInputBarang,
  });

  final VoidCallback onKasirJasa;
  final VoidCallback onKasirBarang;
  final VoidCallback onProducts;
  final VoidCallback onTransactions;
  final VoidCallback onScanKasir;
  final VoidCallback onScanInputBarang;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 14),
              child: Text(
                'Menu Cepat',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ink,
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: _QuickActionItem(
                    icon: Icons.print_rounded,
                    label: 'Kasir Jasa',
                    subtitle: 'Fotocopy & Print',
                    color: AppTheme.gold,
                    bg: const Color(0xFFFEF3C7),
                    onTap: onKasirJasa,
                  ),
                ),
                Expanded(
                  child: _QuickActionItem(
                    icon: Icons.shopping_bag_rounded,
                    label: 'Kasir Barang',
                    subtitle: 'ATK & Kertas',
                    color: AppTheme.brandBlue,
                    bg: const Color(0xFFE6F0FA),
                    onTap: onKasirBarang,
                  ),
                ),
                Expanded(
                  child: _QuickActionItem(
                    icon: Icons.inventory_2_rounded,
                    label: 'Produk & Stok',
                    subtitle: 'Kelola Katalog',
                    color: AppTheme.green,
                    bg: const Color(0xFFD1FAE5),
                    onTap: onProducts,
                  ),
                ),
                Expanded(
                  child: _QuickActionItem(
                    icon: Icons.receipt_long_rounded,
                    label: 'Riwayat',
                    subtitle: 'Rincian & Edit',
                    color: AppTheme.navy,
                    bg: const Color(0xFFE2E8F0),
                    onTap: onTransactions,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onScanKasir,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.brandBlue,
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    icon: const Icon(Icons.qr_code_scanner_rounded, size: 17),
                    label: const Text(
                      'Scan Pesanan Kasir',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onScanInputBarang,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    icon: const Icon(Icons.barcode_reader, size: 17),
                    label: const Text(
                      'Scan Input Barang',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5),
                    ),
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

class _QuickActionItem extends StatelessWidget {
  const _QuickActionItem({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.color,
    required this.bg,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final Color color;
  final Color bg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Column(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppTheme.ink,
                fontWeight: FontWeight.w700,
                fontSize: 11.5,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppTheme.muted, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentTransactionsCard extends StatelessWidget {
  const _RecentTransactionsCard({
    required this.sales,
    required this.money,
    required this.hideAmounts,
    required this.onViewAll,
    required this.onTapSale,
  });

  final List<Sale> sales;
  final NumberFormat money;
  final bool hideAmounts;
  final VoidCallback onViewAll;
  final VoidCallback onTapSale;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Transaksi Terbaru',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ink,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: onViewAll,
                  child: const Text('Lihat Semua'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (sales.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Column(
                  children: [
                    Icon(
                      Icons.receipt_long_outlined,
                      size: 38,
                      color: AppTheme.muted,
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Belum ada transaksi tercatat',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppTheme.ink,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Pilih Kasir Jasa atau Kasir Barang di atas untuk memulai.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.muted, fontSize: 12),
                    ),
                  ],
                ),
              )
            else
              for (var i = 0; i < sales.length; i++) ...[
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: onTapSale,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: _RecentSaleRow(
                      sale: sales[i],
                      amountText: hideAmounts
                          ? 'Rp ••••'
                          : money.format(sales[i].total),
                    ),
                  ),
                ),
                if (i < sales.length - 1) const Divider(height: 16),
              ],
          ],
        ),
      ),
    );
  }
}

class _RecentSaleRow extends StatelessWidget {
  const _RecentSaleRow({required this.sale, required this.amountText});

  final Sale sale;
  final String amountText;

  @override
  Widget build(BuildContext context) {
    final voided = sale.status == 'voided';
    final statusColor = voided ? AppTheme.red : AppTheme.green;
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(
            voided ? Icons.block_rounded : Icons.check_circle_outline_rounded,
            color: statusColor,
            size: 19,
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
                  fontSize: 13,
                  color: AppTheme.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${DateFormat('dd MMM, HH:mm', 'id_ID').format(sale.createdAt)} • ${sale.paymentMethod}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppTheme.muted, fontSize: 12),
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
                fontWeight: FontWeight.w800,
                fontSize: 14,
                color: voided ? AppTheme.muted : AppTheme.ink,
                decoration: voided ? TextDecoration.lineThrough : null,
                fontFeatures: AppTheme.tabularNumbers,
              ),
            ),
            Text(
              voided ? 'Dibatalkan' : 'Selesai',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: statusColor,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PaymentBreakdownCard extends StatelessWidget {
  const _PaymentBreakdownCard({
    required this.revenue,
    required this.byMethod,
    required this.displayMoney,
  });

  final int revenue;
  final Map<String, int> byMethod;
  final String Function(int amount) displayMoney;

  @override
  Widget build(BuildContext context) {
    final entries = [
      ('Tunai', Icons.payments_outlined, AppTheme.green),
      ('Transfer', Icons.account_balance_outlined, AppTheme.brandBlue),
      ('QRIS', Icons.qr_code_2_rounded, AppTheme.sky),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Metode Pembayaran',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppTheme.ink,
              ),
            ),
            const SizedBox(height: 14),
            for (final (label, icon, color) in entries) ...[
              Builder(
                builder: (context) {
                  final amount = byMethod[label] ?? 0;
                  final progress = revenue > 0 ? amount / revenue : 0.0;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Icon(icon, size: 16, color: color),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                label,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            Text(
                              displayMoney(amount),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                fontFeatures: AppTheme.tabularNumbers,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 7,
                            backgroundColor: AppTheme.surfaceBg,
                            color: color,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LowStockCard extends StatelessWidget {
  const _LowStockCard({
    required this.products,
    required this.totalLowStock,
    required this.onManageProducts,
  });

  final List<Product> products;
  final int totalLowStock;
  final VoidCallback onManageProducts;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Peringatan Stok Barang',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ink,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: onManageProducts,
                  child: const Text('Kelola'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (products.isEmpty)
              const Row(
                children: [
                  Icon(
                    Icons.check_circle_rounded,
                    color: AppTheme.green,
                    size: 20,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Semua stok barang berada di level aman.',
                      style: TextStyle(color: AppTheme.muted, fontSize: 13),
                    ),
                  ),
                ],
              )
            else ...[
              for (var i = 0; i < products.length; i++) ...[
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            products[i].name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            'Min. ${products[i].minimumStock} • SKU ${products[i].sku}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppTheme.muted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color:
                            (products[i].stock == 0
                                    ? AppTheme.red
                                    : AppTheme.amber)
                                .withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        products[i].stock == 0
                            ? 'Habis'
                            : 'Sisa ${products[i].stock}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: products[i].stock == 0
                              ? AppTheme.red
                              : const Color(0xFFB45309),
                        ),
                      ),
                    ),
                  ],
                ),
                if (i < products.length - 1) const Divider(height: 14),
              ],
              if (totalLowStock > products.length)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    '+${totalLowStock - products.length} barang lainnya perlu restok',
                    style: const TextStyle(
                      color: AppTheme.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
