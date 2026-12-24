import 'dart:io';

import 'package:path_provider/path_provider.dart';

class DatabasePathProvider {
  Future<File> databaseFile() async {
    final Directory directory = Platform.isWindows
        ? await getApplicationSupportDirectory()
        : await getApplicationDocumentsDirectory();
    await directory.create(recursive: true);
    return File('${directory.path}${Platform.pathSeparator}mba_umi_pos.sqlite');
  }
}
