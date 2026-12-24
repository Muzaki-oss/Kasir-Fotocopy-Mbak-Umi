import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_theme.dart';
import '../domain/financial_report.dart';

class FinancialOverviewCharts extends StatefulWidget {
  const FinancialOverviewCharts({
    required this.report,
    required this.hideAmounts,
    super.key,
  });

  final FinancialReportData report;
  final bool hideAmounts;

  @override
  State<FinancialOverviewCharts> createState() =>
      _FinancialOverviewChartsState();
}

class _FinancialOverviewChartsState extends State<FinancialOverviewCharts> {
  int? _selectedIndex;
  bool _expanded = true;

  NumberFormat get _money =>
      NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);

  String _formatMoney(int value) =>
      widget.hideAmounts ? 'Rp ••••••' : _money.format(value);

  String _compactMoney(int value) {
    if (widget.hideAmounts) return '•••';
    final abs = value.abs();
    final sign = value < 0 ? '-' : '';
    if (abs >= 1000000) {
      final jt = abs / 1000000;
      return '$sign${jt.toStringAsFixed(jt >= 10 ? 0 : 1)}jt';
    }
    if (abs >= 1000) {
      final rb = abs / 1000;
      return '$sign${rb.toStringAsFixed(rb >= 10 ? 0 : 1)}rb';
    }
    return '$sign$abs';
  }

  @override
  void didUpdateWidget(covariant FinancialOverviewCharts oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.report.dailySeries.length !=
        widget.report.dailySeries.length) {
      _selectedIndex = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final series = widget.report.dailySeries;
    final visibleSeries = series.length > 10
        ? series.sublist(series.length - 10)
        : series;
    final activeIdx =
        _selectedIndex != null && _selectedIndex! < visibleSeries.length
        ? _selectedIndex!
        : (visibleSeries.isEmpty ? null : visibleSeries.length - 1);
    final selectedPoint = activeIdx == null ? null : visibleSeries[activeIdx];

    final maxVal = visibleSeries.fold<int>(
      1,
      (m, pt) => math.max(m, math.max(pt.revenue, pt.profit.abs())),
    );

    final totalRev = widget.report.totalRevenue;
    final servicesPct = totalRev > 0
        ? (widget.report.servicesRevenue / totalRev).clamp(0.0, 1.0)
        : 0.0;
    final goodsPct = totalRev > 0
        ? (widget.report.goodsRevenue / totalRev).clamp(0.0, 1.0)
        : 0.0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() => _expanded = !_expanded),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE6F0FA),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.bar_chart_rounded,
                      color: AppTheme.brandBlue,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Grafik Pemantauan Keuangan',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.ink,
                          ),
                        ),
                        Text(
                          'Tren omzet & laba serta komposisi penjualan',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: AppTheme.muted),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: AppTheme.muted,
                  ),
                ],
              ),
            ),
            if (_expanded) ...[
              const SizedBox(height: 14),
              // Legend + Selected day callout
              Wrap(
                spacing: 14,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const _LegendDot(color: AppTheme.brandBlue, label: 'Omzet'),
                  const _LegendDot(color: AppTheme.green, label: 'Laba'),
                  if (selectedPoint != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.softFill,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppTheme.cardBorder),
                      ),
                      child: Text(
                        '${DateFormat('dd MMM', 'id_ID').format(selectedPoint.date)}: '
                        'Omzet ${_formatMoney(selectedPoint.revenue)} • '
                        'Laba ${_formatMoney(selectedPoint.profit)} (${selectedPoint.transactionCount} trx)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.navy,
                          fontFeatures: AppTheme.tabularNumbers,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              if (visibleSeries.isEmpty)
                Container(
                  height: 110,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppTheme.softFill,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.cardBorder),
                  ),
                  child: const Text(
                    'Belum ada data penjualan selesai pada periode ini.',
                    style: TextStyle(color: AppTheme.muted, fontSize: 12.5),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
                  decoration: BoxDecoration(
                    color: AppTheme.softFill,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.cardBorder),
                  ),
                  child: SizedBox(
                    height: 158,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Left Y-axis labels
                        SizedBox(
                          width: 46,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 24),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  _compactMoney(maxVal),
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: AppTheme.muted,
                                    fontFeatures: AppTheme.tabularNumbers,
                                  ),
                                ),
                                Text(
                                  _compactMoney((maxVal / 2).round()),
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: AppTheme.muted,
                                    fontFeatures: AppTheme.tabularNumbers,
                                  ),
                                ),
                                const Text(
                                  '0',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: AppTheme.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Bars area
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              const labelHeight = 24.0;
                              final chartHeight = math.max(
                                40.0,
                                constraints.maxHeight - labelHeight,
                              );
                              return Stack(
                                children: [
                                  // Subtle horizontal gridlines
                                  Positioned.fill(
                                    bottom: labelHeight,
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: const [
                                        Divider(height: 1),
                                        Divider(height: 1),
                                        Divider(height: 1),
                                      ],
                                    ),
                                  ),
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      for (
                                        var i = 0;
                                        i < visibleSeries.length;
                                        i++
                                      )
                                        Expanded(
                                          child: _DayBarGroup(
                                            point: visibleSeries[i],
                                            maxVal: maxVal,
                                            chartHeight: chartHeight,
                                            selected: activeIdx == i,
                                            onTap: () => setState(
                                              () => _selectedIndex = i,
                                            ),
                                          ),
                                        ),
                                    ],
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
              const SizedBox(height: 14),
              // Goods vs Services split + Payment methods summary
              Row(
                children: [
                  Expanded(
                    child: _MiniBreakdownBox(
                      title: 'Jasa vs Barang',
                      leftLabel:
                          'Jasa ${(servicesPct * 100).toStringAsFixed(0)}%',
                      leftValue: _formatMoney(widget.report.servicesRevenue),
                      leftColor: AppTheme.gold,
                      rightLabel:
                          'Barang ${(goodsPct * 100).toStringAsFixed(0)}%',
                      rightValue: _formatMoney(widget.report.goodsRevenue),
                      rightColor: AppTheme.brandBlue,
                      leftRatio: servicesPct,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in [
                    ('Tunai', AppTheme.green),
                    ('Transfer', AppTheme.brandBlue),
                    ('QRIS', AppTheme.sky),
                  ])
                    Builder(
                      builder: (context) {
                        final info =
                            widget.report.paymentBreakdown[entry.$1] ??
                            PaymentMethodSummary(
                              method: entry.$1,
                              count: 0,
                              total: 0,
                            );
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: entry.$2.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${entry.$1} (${info.count}): ${_formatMoney(info.total)}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: entry.$2 == AppTheme.sky
                                  ? AppTheme.brandBlue
                                  : entry.$2,
                              fontFeatures: AppTheme.tabularNumbers,
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DayBarGroup extends StatelessWidget {
  const _DayBarGroup({
    required this.point,
    required this.maxVal,
    required this.chartHeight,
    required this.selected,
    required this.onTap,
  });

  final DailyFinancialPoint point;
  final int maxVal;
  final double chartHeight;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final revRatio = maxVal > 0
        ? (point.revenue / maxVal).clamp(0.0, 1.0)
        : 0.0;
    final profitRatio = maxVal > 0
        ? (math.max(0, point.profit) / maxVal).clamp(0.0, 1.0)
        : 0.0;

    final revH = point.revenue > 0
        ? math.max(5.0, chartHeight * revRatio)
        : 2.0;
    final profitH = point.profit > 0
        ? math.max(5.0, chartHeight * profitRatio)
        : 2.0;

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.brandBlue.withValues(alpha: 0.08)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            SizedBox(
              height: chartHeight,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    width: 8,
                    height: revH,
                    decoration: BoxDecoration(
                      color: AppTheme.brandBlue,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    width: 8,
                    height: profitH,
                    decoration: BoxDecoration(
                      color: AppTheme.green,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(4),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 18,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  DateFormat('dd/MM').format(point.date),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected ? AppTheme.brandBlue : AppTheme.muted,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: AppTheme.ink,
          ),
        ),
      ],
    );
  }
}

class _MiniBreakdownBox extends StatelessWidget {
  const _MiniBreakdownBox({
    required this.title,
    required this.leftLabel,
    required this.leftValue,
    required this.leftColor,
    required this.rightLabel,
    required this.rightValue,
    required this.rightColor,
    required this.leftRatio,
  });

  final String title;
  final String leftLabel;
  final String leftValue;
  final Color leftColor;
  final String rightLabel;
  final String rightValue;
  final Color rightColor;
  final double leftRatio;

  @override
  Widget build(BuildContext context) {
    final leftFlex = (leftRatio * 100).round().clamp(0, 100);
    final rightFlex = 100 - leftFlex;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.softFill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      leftLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFFB45309),
                      ),
                    ),
                    Text(
                      leftValue,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ink,
                        fontFeatures: AppTheme.tabularNumbers,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      rightLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: rightColor,
                      ),
                    ),
                    Text(
                      rightValue,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ink,
                        fontFeatures: AppTheme.tabularNumbers,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 8,
              child: leftFlex == 0 && rightFlex == 0
                  ? ColoredBox(color: AppTheme.cardBorder)
                  : Row(
                      children: [
                        if (leftFlex > 0)
                          Expanded(
                            flex: leftFlex,
                            child: ColoredBox(color: leftColor),
                          ),
                        if (rightFlex > 0)
                          Expanded(
                            flex: rightFlex,
                            child: ColoredBox(color: rightColor),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
