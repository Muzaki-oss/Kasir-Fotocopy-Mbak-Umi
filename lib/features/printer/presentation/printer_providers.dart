import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../data/thermal_printer_service.dart';
import '../domain/thermal_printer_models.dart';

final thermalPrinterServiceProvider = Provider<ThermalPrinterService>((ref) {
  return ThermalPrinterService(ref.watch(appDatabaseProvider));
});

final thermalPrinterSettingsProvider = StreamProvider<ThermalPrinterSettings>((
  ref,
) {
  return ref.watch(thermalPrinterServiceProvider).watchSettings();
});
