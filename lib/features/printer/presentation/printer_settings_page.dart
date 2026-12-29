import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../data/esc_pos_receipt_builder.dart';
import '../data/thermal_printer_service.dart';
import '../domain/thermal_printer_models.dart';
import 'printer_providers.dart';

class PrinterSettingsPage extends ConsumerStatefulWidget {
  const PrinterSettingsPage({super.key});

  @override
  ConsumerState<PrinterSettingsPage> createState() =>
      _PrinterSettingsPageState();
}

class _PrinterSettingsPageState extends ConsumerState<PrinterSettingsPage> {
  final _ipController = TextEditingController();
  final _portController = TextEditingController(text: '9100');
  final _networkNameController = TextEditingController();
  final _storeNameController = TextEditingController();
  final _storeSubtitleController = TextEditingController();
  final _storeAddressController = TextEditingController();
  final _footerNoteController = TextEditingController();

  ThermalPrinterSettings _draft = const ThermalPrinterSettings();
  List<DiscoveredBluetoothPrinter> _btPrinters = const [];
  List<DiscoveredSystemPrinter> _systemPrinters = const [];
  bool _loadingInitial = true;
  bool _scanning = false;
  bool _testing = false;
  bool _saving = false;
  String? _scanError;

  ThermalPrinterService get _service => ref.read(thermalPrinterServiceProvider);

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _ipController.dispose();
    _portController.dispose();
    _networkNameController.dispose();
    _storeNameController.dispose();
    _storeSubtitleController.dispose();
    _storeAddressController.dispose();
    _footerNoteController.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    try {
      final loaded = await _service.loadSettings();
      if (!mounted) return;
      _applySettingsToControllers(loaded);
      setState(() {
        _draft = loaded;
        _loadingInitial = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadingInitial = false);
      _showSnack('Gagal memuat pengaturan printer: $error');
    }
  }

  void _applySettingsToControllers(ThermalPrinterSettings s) {
    _ipController.text = s.networkHost;
    _portController.text = '${s.networkPort}';
    _networkNameController.text =
        s.connectionType == ThermalConnectionType.network ? s.printerName : '';
    _storeNameController.text = s.storeName;
    _storeSubtitleController.text = s.storeSubtitle;
    _storeAddressController.text = s.storeAddress;
    _footerNoteController.text = s.footerNote;
  }

  ThermalPrinterSettings _collectCurrentDraft() {
    final port = int.tryParse(_portController.text.trim()) ?? 9100;
    final printerName = _draft.connectionType == ThermalConnectionType.network
        ? (_networkNameController.text.trim().isEmpty
              ? _ipController.text.trim()
              : _networkNameController.text.trim())
        : _draft.printerName;
    return _draft.copyWith(
      printerName: printerName,
      networkHost: _ipController.text.trim(),
      networkPort: port,
      storeName: _storeNameController.text.trim().isEmpty
          ? 'FOTOCOPY MBAK UMI'
          : _storeNameController.text.trim(),
      storeSubtitle: _storeSubtitleController.text.trim(),
      storeAddress: _storeAddressController.text.trim(),
      footerNote: _footerNoteController.text.trim(),
    );
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _scanBluetooth() async {
    if (_scanning) return;
    setState(() {
      _scanning = true;
      _scanError = null;
    });
    try {
      final devices = await _service.scanPairedBluetoothPrinters();
      if (!mounted) return;
      setState(() {
        _btPrinters = devices;
        _scanning = false;
      });
      if (devices.isEmpty) {
        _showSnack(
          'Belum ada perangkat Bluetooth terpasang. Pair printer di Pengaturan HP terlebih dahulu.',
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _scanning = false;
        _scanError = error.toString().replaceFirst('FormatException: ', '');
      });
    }
  }

  Future<void> _loadSystemPrinters() async {
    if (_scanning) return;
    setState(() {
      _scanning = true;
      _scanError = null;
    });
    try {
      final printers = await _service.listSystemPrinters();
      if (!mounted) return;
      setState(() {
        _systemPrinters = printers;
        _scanning = false;
      });
      if (printers.isEmpty) {
        _showSnack(
          'Tidak ditemukan printer sistem di perangkat ini. Gunakan tab Bluetooth atau Wi-Fi/LAN.',
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _scanning = false;
        _scanError = 'Gagal memuat printer sistem: $error';
      });
    }
  }

  Future<void> _saveSettings() async {
    if (_saving) return;
    final next = _collectCurrentDraft();
    setState(() => _saving = true);
    try {
      await _service.saveSettings(next);
      if (!mounted) return;
      setState(() {
        _draft = next;
        _saving = false;
      });
      _showSnack('Pengaturan printer thermal berhasil disimpan.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showSnack('Gagal menyimpan pengaturan: $error');
    }
  }

  Future<void> _testPrint() async {
    if (_testing) return;
    final next = _collectCurrentDraft();
    if (!next.isConfigured) {
      _showSnack('Pilih printer atau isi alamat IP printer terlebih dahulu.');
      return;
    }
    setState(() => _testing = true);
    try {
      await _service.saveSettings(next);
      await _service.printTestPage(overrideSettings: next);
      if (!mounted) return;
      setState(() {
        _draft = next;
        _testing = false;
      });
      _showSnack('Test print berhasil dikirim ke ${next.targetLabel}.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _testing = false);
      _showSnack(error.toString().replaceFirst('FormatException: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final currentDraft = _collectCurrentDraft();

    final previewSample = ThermalReceiptData(
      number: 'MU-261229-0001',
      createdAt: DateTime(2026, 12, 29, 12, 30),
      cashierName: 'Pemilik',
      paymentMethod: 'Tunai',
      subtotal: 15000,
      total: 15000,
      paid: 20000,
      change: 5000,
      items: const [
        ThermalReceiptItem(
          name: 'Fotocopy A4 B/W',
          quantity: 30,
          unitPrice: 300,
          lineTotal: 9000,
        ),
        ThermalReceiptItem(
          name: 'Jilid Lakban',
          quantity: 1,
          unitPrice: 6000,
          lineTotal: 6000,
        ),
      ],
    );

    return Scaffold(
      body: _loadingInitial
          ? const Center(child: CircularProgressIndicator())
          : CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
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
                            if (!wide)
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: IconButton(
                                  tooltip: 'Kembali ke Kasir',
                                  onPressed: () => context.go('/cashier'),
                                  icon: const Icon(
                                    Icons.arrow_back_rounded,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(13),
                              ),
                              child: const Icon(
                                Icons.print_rounded,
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
                                    'Printer Thermal',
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
                                    'Cetak langsung struk kasir (ESC/POS)',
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
                            const SizedBox(width: 8),
                            FilledButton.icon(
                              onPressed: _testing ? null : _testPrint,
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: AppTheme.brandBlue,
                                minimumSize: const Size(0, 38),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                              ),
                              icon: _testing
                                  ? const SizedBox(
                                      width: 15,
                                      height: 15,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.print_outlined, size: 17),
                              label: Text(
                                _testing ? 'Mencetak...' : 'Uji Cetak',
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          wide ? 28 : 16,
                          MediaQuery.paddingOf(context).top + 78,
                          wide ? 28 : 16,
                          0,
                        ),
                        child: _PrinterStatusFloatingCard(
                          settings: currentDraft,
                          onSave: _saving ? null : _saveSettings,
                          saving: _saving,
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
                    28,
                  ),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      // Connection Type Card
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                '1. Koneksi Printer Thermal',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.ink,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: AppTheme.softFill,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: AppTheme.cardBorder,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    for (final type
                                        in ThermalConnectionType.values)
                                      Expanded(
                                        child: _ConnectionTab(
                                          type: type,
                                          selected:
                                              _draft.connectionType == type,
                                          onTap: () => setState(() {
                                            _scanError = null;
                                            _draft = _draft.copyWith(
                                              connectionType: type,
                                            );
                                          }),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 16),
                              if (_draft.connectionType ==
                                  ThermalConnectionType.bluetooth)
                                _buildBluetoothSection()
                              else if (_draft.connectionType ==
                                  ThermalConnectionType.network)
                                _buildNetworkSection()
                              else
                                _buildSystemSection(),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Paper Size & Print Behavior Card
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                '2. Ukuran Kertas & Perilaku Cetak',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.ink,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  for (final size
                                      in ThermalPaperSize.values) ...[
                                    Expanded(
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(14),
                                        onTap: () => setState(
                                          () => _draft = _draft.copyWith(
                                            paperSize: size,
                                          ),
                                        ),
                                        child: Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: _draft.paperSize == size
                                                ? const Color(0xFFE6F0FA)
                                                : AppTheme.softFill,
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                            border: Border.all(
                                              color: _draft.paperSize == size
                                                  ? AppTheme.brandBlue
                                                  : AppTheme.cardBorder,
                                              width: _draft.paperSize == size
                                                  ? 1.8
                                                  : 1,
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                size.label,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 15,
                                                  color:
                                                      _draft.paperSize == size
                                                      ? AppTheme.brandBlue
                                                      : AppTheme.ink,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                size.description,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  color: AppTheme.muted,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (size == ThermalPaperSize.mm58)
                                      const SizedBox(width: 10),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 12),
                              SwitchListTile.adaptive(
                                contentPadding: EdgeInsets.zero,
                                value: _draft.autoCut,
                                onChanged: (val) => setState(
                                  () => _draft = _draft.copyWith(autoCut: val),
                                ),
                                title: const Text(
                                  'Potong Kertas Otomatis (Auto-Cut)',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                  ),
                                ),
                                subtitle: const Text(
                                  'Aktifkan jika printer kasir mendukung pemotong kertas otomatis',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.muted,
                                  ),
                                ),
                              ),
                              const Divider(height: 10),
                              SwitchListTile.adaptive(
                                contentPadding: EdgeInsets.zero,
                                value: _draft.openCashDrawer,
                                onChanged: (val) => setState(
                                  () => _draft = _draft.copyWith(
                                    openCashDrawer: val,
                                  ),
                                ),
                                title: const Text(
                                  'Buka Laci Kasir (Cash Drawer)',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                  ),
                                ),
                                subtitle: const Text(
                                  'Kirim sinyal RJ-11 untuk membuka laci uang saat mencetak',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.muted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Store Header / Footer + Live Thermal Preview
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final twoCols = constraints.maxWidth >= 840;
                          final formCard = Card(
                            child: Padding(
                              padding: const EdgeInsets.all(18),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Text(
                                    '3. Header & Catatan Kaki Struk',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextField(
                                    controller: _storeNameController,
                                    onChanged: (_) => setState(() {}),
                                    decoration: const InputDecoration(
                                      labelText: 'Nama Toko di Struk',
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextField(
                                    controller: _storeSubtitleController,
                                    onChanged: (_) => setState(() {}),
                                    decoration: const InputDecoration(
                                      labelText: 'Subjudul / Layanan',
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextField(
                                    controller: _storeAddressController,
                                    onChanged: (_) => setState(() {}),
                                    decoration: const InputDecoration(
                                      labelText: 'Alamat / No. WA (Opsional)',
                                      hintText:
                                          'Contoh: Jl. Merdeka No. 12 • WA 0812...',
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextField(
                                    controller: _footerNoteController,
                                    onChanged: (_) => setState(() {}),
                                    decoration: const InputDecoration(
                                      labelText: 'Pesan Penutup Struk',
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  FilledButton.icon(
                                    onPressed: _saving ? null : _saveSettings,
                                    icon: const Icon(
                                      Icons.save_outlined,
                                      size: 18,
                                    ),
                                    label: Text(
                                      _saving
                                          ? 'Menyimpan...'
                                          : 'Simpan Pengaturan Printer',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );

                          final previewCard = Card(
                            child: Padding(
                              padding: const EdgeInsets.all(18),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      const Expanded(
                                        child: Text(
                                          'Pratinjau Struk Thermal',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w800,
                                            color: AppTheme.ink,
                                          ),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFE6F0FA),
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                        ),
                                        child: Text(
                                          currentDraft.paperSize.label,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: AppTheme.brandBlue,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFFBEB),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: AppTheme.cardBorder,
                                      ),
                                    ),
                                    child: SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: Text(
                                        EscPosReceiptBuilder.buildTextPreview(
                                          previewSample,
                                          settings: currentDraft,
                                        ),
                                        style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 11.5,
                                          height: 1.38,
                                          color: AppTheme.ink,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );

                          if (!twoCols) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                formCard,
                                const SizedBox(height: 16),
                                previewCard,
                              ],
                            );
                          }
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 3, child: formCard),
                              const SizedBox(width: 16),
                              Expanded(flex: 2, child: previewCard),
                            ],
                          );
                        },
                      ),
                    ]),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildBluetoothSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFE6F0FA),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.bluetooth_rounded,
                color: AppTheme.brandBlue,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  !kIsWeb && Platform.isWindows
                      ? 'Pada Windows, printer USB/Bluetooth yang sudah terpasang drivernya dapat langsung dicetak lewat tab "Printer Sistem". Untuk Bluetooth langsung tanpa driver, pastikan printer sudah di-Pair di Windows.'
                      : 'Pastikan printer Bluetooth (RPP02N, Eppos, Iware, Kassen, Xprinter, dll.) sudah di-Pair di Pengaturan Bluetooth perangkat terlebih dahulu.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.navy,
                    fontWeight: FontWeight.w600,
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
              child: FilledButton.tonalIcon(
                onPressed: _scanning ? null : _scanBluetooth,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFE6F0FA),
                  foregroundColor: AppTheme.brandBlue,
                ),
                icon: _scanning
                    ? const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.bluetooth_searching_rounded, size: 19),
                label: Text(
                  _scanning
                      ? 'Mencari printer...'
                      : 'Muat Daftar Printer Bluetooth',
                ),
              ),
            ),
          ],
        ),
        if (_scanError != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppTheme.red.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              _scanError!,
              style: const TextStyle(
                color: AppTheme.red,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        if (_btPrinters.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (final device in _btPrinters) ...[
            Builder(
              builder: (context) {
                final selected = _draft.bluetoothMac == device.mac;
                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => setState(() {
                    _draft = _draft.copyWith(
                      connectionType: ThermalConnectionType.bluetooth,
                      printerName: device.name,
                      bluetoothMac: device.mac,
                    );
                  }),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? const Color(0xFFE6F0FA)
                          : AppTheme.softFill,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selected
                            ? AppTheme.brandBlue
                            : AppTheme.cardBorder,
                        width: selected ? 1.8 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.print_rounded,
                          color: selected ? AppTheme.brandBlue : AppTheme.muted,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                device.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                device.mac,
                                style: const TextStyle(
                                  color: AppTheme.muted,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (selected)
                          const Icon(
                            Icons.check_circle_rounded,
                            color: AppTheme.green,
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildNetworkSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Masukkan alamat IP printer thermal LAN/Wi-Fi pada jaringan yang sama (umumnya port 9100).',
          style: TextStyle(fontSize: 12.5, color: AppTheme.muted),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: TextField(
                controller: _ipController,
                onChanged: (_) => setState(() {}),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Alamat IP Printer',
                  hintText: '192.168.1.100',
                  prefixIcon: Icon(Icons.wifi_rounded),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 1,
              child: TextField(
                controller: _portController,
                onChanged: (_) => setState(() {}),
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Port'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _networkNameController,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Nama Label Printer (Opsional)',
            hintText: 'Contoh: Printer Kasir Meja 1',
          ),
        ),
      ],
    );
  }

  Widget _buildSystemSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Pilih printer USB atau printer kasir yang sudah terinstal di Windows/sistem.',
          style: TextStyle(fontSize: 12.5, color: AppTheme.muted),
        ),
        const SizedBox(height: 12),
        FilledButton.tonalIcon(
          onPressed: _scanning ? null : _loadSystemPrinters,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFE6F0FA),
            foregroundColor: AppTheme.brandBlue,
          ),
          icon: _scanning
              ? const SizedBox(
                  width: 17,
                  height: 17,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.usb_rounded, size: 19),
          label: Text(
            _scanning ? 'Memuat printer...' : 'Muat Daftar Printer Sistem',
          ),
        ),
        if (_systemPrinters.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (final p in _systemPrinters) ...[
            Builder(
              builder: (context) {
                final selected = _draft.systemPrinterUrl == p.url;
                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => setState(() {
                    _draft = _draft.copyWith(
                      connectionType: ThermalConnectionType.system,
                      printerName: p.name,
                      systemPrinterUrl: p.url,
                    );
                  }),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? const Color(0xFFE6F0FA)
                          : AppTheme.softFill,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selected
                            ? AppTheme.brandBlue
                            : AppTheme.cardBorder,
                        width: selected ? 1.8 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.print_rounded,
                          color: selected ? AppTheme.brandBlue : AppTheme.muted,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                p.isDefault
                                    ? 'Default sistem • ${p.isAvailable ? 'Siap' : 'Offline'}'
                                    : (p.isAvailable ? 'Siap' : 'Offline'),
                                style: const TextStyle(
                                  color: AppTheme.muted,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (selected)
                          const Icon(
                            Icons.check_circle_rounded,
                            color: AppTheme.green,
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ],
    );
  }
}

class _PrinterStatusFloatingCard extends StatelessWidget {
  const _PrinterStatusFloatingCard({
    required this.settings,
    required this.onSave,
    required this.saving,
  });

  final ThermalPrinterSettings settings;
  final VoidCallback? onSave;
  final bool saving;

  @override
  Widget build(BuildContext context) {
    final configured = settings.isConfigured;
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
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: configured
                  ? AppTheme.green.withValues(alpha: 0.12)
                  : const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              configured ? Icons.print_rounded : Icons.print_disabled_outlined,
              color: configured ? AppTheme.green : const Color(0xFFB45309),
              size: 25,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  configured ? settings.targetLabel : 'Printer Belum Dipilih',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15.5,
                    color: AppTheme.navy,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${settings.connectionType.label} • ${settings.paperSize.label}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: AppTheme.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: onSave,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            child: Text(saving ? '...' : 'Simpan'),
          ),
        ],
      ),
    );
  }
}

class _ConnectionTab extends StatelessWidget {
  const _ConnectionTab({
    required this.type,
    required this.selected,
    required this.onTap,
  });

  final ThermalConnectionType type;
  final bool selected;
  final VoidCallback onTap;

  IconData get _icon => switch (type) {
    ThermalConnectionType.bluetooth => Icons.bluetooth_rounded,
    ThermalConnectionType.network => Icons.wifi_rounded,
    ThermalConnectionType.system => Icons.usb_rounded,
  };

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppTheme.brandBlue : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                _icon,
                size: 16,
                color: selected ? Colors.white : AppTheme.muted,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  type.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? Colors.white : AppTheme.muted,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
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
