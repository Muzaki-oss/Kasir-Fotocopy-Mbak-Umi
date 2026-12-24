import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../app/theme/app_theme.dart';

bool get _supportsMobileCamera =>
    !kIsWeb &&
    !Platform.environment.containsKey('FLUTTER_TEST') &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

Future<String?> showBarcodeScannerDialog(
  BuildContext context, {
  String title = 'Scan Barcode Barang',
  String? subtitle,
}) {
  if (_supportsMobileCamera) {
    return Navigator.of(context, rootNavigator: true).push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) =>
            MobileCameraScannerPage(title: title, subtitle: subtitle),
      ),
    );
  }

  return showDialog<String>(
    context: context,
    builder: (_) => DesktopBarcodeInputDialog(title: title, subtitle: subtitle),
  );
}

/// Full-screen camera barcode scanner for Android & iOS.
///
/// Uses a full-screen [Scaffold] + [Expanded] rather than [AlertDialog] because
/// [MobileScanner] internally uses [LayoutBuilder], which throws if placed
/// inside [AlertDialog]'s [IntrinsicWidth].
class MobileCameraScannerPage extends StatefulWidget {
  const MobileCameraScannerPage({
    required this.title,
    this.subtitle,
    super.key,
  });

  final String title;
  final String? subtitle;

  @override
  State<MobileCameraScannerPage> createState() =>
      _MobileCameraScannerPageState();
}

class _MobileCameraScannerPageState extends State<MobileCameraScannerPage>
    with WidgetsBindingObserver {
  final _manualController = TextEditingController();
  late final MobileScannerController _controller;
  StreamSubscription<BarcodeCapture>? _subscription;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = MobileScannerController(
      // Let MobileScanner sequentially attach -> clear debug session -> start camera
      autoStart: true,
      detectionSpeed: DetectionSpeed.noDuplicates,
      facing: CameraFacing.back,
    );
    _subscription = _controller.barcodes.listen(_handleBarcode);
  }

  Future<void> _retryStartCamera() async {
    if (!mounted ||
        _controller.value.isStarting ||
        _controller.value.isRunning) {
      return;
    }
    try {
      await _controller.start();
    } catch (_) {
      // Error state is exposed via _controller.value.error and errorBuilder.
    }
  }

  void _handleBarcode(BarcodeCapture capture) {
    if (_completed) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue?.trim();
      if (raw != null && raw.isNotEmpty) {
        _complete(raw);
        return;
      }
    }
  }

  void _complete(String rawCode) {
    final trimmed = rawCode.trim();
    if (_completed || trimmed.isEmpty || !mounted) return;
    _completed = true;
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(trimmed);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_controller.value.hasCameraPermission) {
      return;
    }
    switch (state) {
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        return;
      case AppLifecycleState.resumed:
        if (!_controller.value.isStarting && !_controller.value.isRunning) {
          unawaited(_retryStartCamera());
        }
      case AppLifecycleState.inactive:
        if (_controller.value.isRunning) {
          unawaited(_controller.stop());
        }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_subscription?.cancel());
    _manualController.dispose();
    unawaited(_controller.dispose());
    super.dispose();
  }

  String _friendlyErrorMessage(MobileScannerException error) {
    return switch (error.errorCode) {
      MobileScannerErrorCode.permissionDenied =>
        'Izin kamera ditolak. Berikan izin Kamera untuk Mbak Umi POS pada Pengaturan HP, lalu ketuk Coba Lagi.',
      MobileScannerErrorCode.unsupported =>
        'Perangkat ini tidak mendukung pemindaian kamera. Gunakan input manual di bawah.',
      _ =>
        'Kamera belum dapat dibuka (${error.errorDetails?.message ?? error.errorCode.name}). Pastikan kamera tidak sedang dipakai aplikasi lain.',
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: AppTheme.navy,
        foregroundColor: Colors.white,
        shape: const Border(),
        leading: IconButton(
          tooltip: 'Tutup scanner',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close_rounded),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 16.5,
              ),
            ),
            if (widget.subtitle != null)
              Text(
                widget.subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.78),
                  fontSize: 11.5,
                ),
              ),
          ],
        ),
        actions: [
          ValueListenableBuilder<MobileScannerState>(
            valueListenable: _controller,
            builder: (context, state, _) {
              final torchOn = state.torchState == TorchState.on;
              final torchAvailable =
                  state.isInitialized &&
                  state.isRunning &&
                  state.torchState != TorchState.unavailable;
              return IconButton(
                tooltip: 'Lampu flash / senter',
                onPressed: torchAvailable
                    ? () => _controller.toggleTorch()
                    : null,
                icon: Icon(
                  torchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                  color: torchOn ? AppTheme.gold : Colors.white,
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'Ganti kamera',
            onPressed: () => _controller.switchCamera(),
            icon: const Icon(Icons.cameraswitch_rounded, color: Colors.white),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(
                  controller: _controller,
                  tapToFocus: true,
                  placeholderBuilder: (context) => Container(
                    color: Colors.black,
                    alignment: Alignment.center,
                    child: const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: Colors.white),
                        SizedBox(height: 14),
                        Text(
                          'Membuka kamera...',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  errorBuilder: (context, error) => Container(
                    color: AppTheme.navy,
                    padding: const EdgeInsets.all(24),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.no_photography_outlined,
                            color: AppTheme.gold,
                            size: 30,
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'Kamera Tidak Dapat Diakses',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _friendlyErrorMessage(error),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: _retryStartCamera,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.gold,
                            foregroundColor: AppTheme.navy,
                          ),
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Coba Buka Kamera Lagi'),
                        ),
                      ],
                    ),
                  ),
                ),
                // Viewfinder target frame (IgnorePointer so tap-to-focus still works)
                IgnorePointer(
                  child: Center(
                    child: Container(
                      width: 250,
                      height: 160,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppTheme.gold, width: 3),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.25),
                            blurRadius: 12,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 16,
                  left: 20,
                  right: 20,
                  child: IgnorePointer(
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.62),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'Arahkan ke barcode barang • Ketuk layar untuk fokus',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Bottom manual input fallback card
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _manualController,
                      textInputAction: TextInputAction.done,
                      onSubmitted: _complete,
                      decoration: const InputDecoration(
                        labelText: 'Kode Barcode / SKU',
                        hintText: 'Atau ketik kode manual...',
                        prefixIcon: Icon(Icons.qr_code_2_rounded),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: () => _complete(_manualController.text),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(88, 48),
                    ),
                    child: const Text('Gunakan'),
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

/// Compact keyboard-wedge / manual barcode scanner dialog for Windows Desktop & tests.
class DesktopBarcodeInputDialog extends StatefulWidget {
  const DesktopBarcodeInputDialog({
    required this.title,
    this.subtitle,
    super.key,
  });

  final String title;
  final String? subtitle;

  @override
  State<DesktopBarcodeInputDialog> createState() =>
      _DesktopBarcodeInputDialogState();
}

class _DesktopBarcodeInputDialogState extends State<DesktopBarcodeInputDialog> {
  final _manualController = TextEditingController();
  bool _completed = false;

  @override
  void dispose() {
    _manualController.dispose();
    super.dispose();
  }

  void _complete(String rawCode) {
    final trimmed = rawCode.trim();
    if (_completed || trimmed.isEmpty) return;
    _completed = true;
    Navigator.of(context).pop(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE6F0FA),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      Icons.qr_code_scanner_rounded,
                      color: AppTheme.brandBlue,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16.5,
                          ),
                        ),
                        if (widget.subtitle != null)
                          Text(
                            widget.subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppTheme.muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFE6F0FA),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.barcode_reader,
                      color: AppTheme.brandBlue,
                      size: 26,
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Arahkan scanner barcode USB/wireless atau ketik kode barcode/SKU lalu tekan Enter.',
                        style: TextStyle(
                          color: AppTheme.navy,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _manualController,
                autofocus: true,
                textInputAction: TextInputAction.done,
                onSubmitted: _complete,
                decoration: InputDecoration(
                  labelText: 'Kode Barcode / SKU',
                  hintText: 'Scan atau ketik kode secara manual...',
                  prefixIcon: const Icon(Icons.qr_code_2_rounded),
                  suffixIcon: IconButton(
                    tooltip: 'Gunakan kode',
                    onPressed: () => _complete(_manualController.text),
                    icon: const Icon(
                      Icons.arrow_forward_rounded,
                      color: AppTheme.brandBlue,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Batal'),
                  ),
                  FilledButton.icon(
                    onPressed: () => _complete(_manualController.text),
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Gunakan Kode'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
