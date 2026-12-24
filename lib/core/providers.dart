import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'database/app_database.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final database = AppDatabase(openAppDatabase());
  ref.onDispose(database.closeDatabase);
  return database;
});
