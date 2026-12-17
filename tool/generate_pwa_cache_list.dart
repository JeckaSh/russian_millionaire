import 'dart:convert';
import 'dart:io';

/// Stamps `build/web/pwa_sw.js` with a deterministic content hash and the full
/// precache manifest of compiled Wasm, CanvasKit, JS, font, and icon assets so
/// Single-Player and Pass-and-Play modes work 100% offline.
Future<void> main(List<String> args) async {
  final buildDirPath = args.isNotEmpty ? args.first : 'build/web';
  final buildDir = Directory(buildDirPath);
  if (!buildDir.existsSync()) {
    stderr.writeln('Directory not found: ${buildDir.path}');
    exitCode = 1;
    return;
  }

  final swFile = File('${buildDir.path}/pwa_sw.js');
  if (!swFile.existsSync()) {
    stderr.writeln('Service worker template not found: ${swFile.path}');
    exitCode = 1;
    return;
  }

  const excludedNames = <String>{
    '.last_build_id',
    'pwa_sw.js',
    'flutter_service_worker.js',
    '.DS_Store',
  };

  final urls = <String>['./'];
  var hashAcc = 0x811c9dc5;

  void mixHash(int byte) {
    hashAcc ^= (byte & 0xff);
    hashAcc = (hashAcc * 0x01000193) & 0xffffffff;
  }

  final entities = buildDir
      .listSync(recursive: true, followLinks: false)
      .whereType<File>()
      .toList();

  final rootNormalized = buildDir.absolute.path.replaceAll('\\', '/');
  final relativePaths = <String>[];

  for (final file in entities) {
    final fullPath = file.absolute.path.replaceAll('\\', '/');
    if (!fullPath.startsWith(rootNormalized)) continue;
    var rel = fullPath.substring(rootNormalized.length);
    while (rel.startsWith('/')) {
      rel = rel.substring(1);
    }
    final baseName = rel.split('/').last;
    if (excludedNames.contains(baseName) || rel.endsWith('.map')) {
      continue;
    }
    relativePaths.add(rel);
  }

  relativePaths.sort();

  for (final rel in relativePaths) {
    urls.add('./$rel');
    for (final codeUnit in utf8.encode(rel)) {
      mixHash(codeUnit);
    }
    final bytes = File('${buildDir.path}/$rel').readAsBytesSync();
    mixHash(bytes.length);
    // Sample head, middle, and tail bytes for fast content-sensitive hashing
    final len = bytes.length;
    final step = len <= 256 ? 1 : (len ~/ 128);
    for (var i = 0; i < len; i += step) {
      mixHash(bytes[i]);
    }
  }

  final versionHex = 'v-${hashAcc.toRadixString(16).padLeft(8, '0')}';
  final formattedList = const JsonEncoder.withIndent('  ').convert(urls);

  var swContent = swFile.readAsStringSync();
  swContent = swContent.replaceAll('__BELY_PWA_CACHE_VERSION__', versionHex);

  final startMarker = '/* __BELY_PWA_PRECACHE_START__ */';
  final endMarker = '/* __BELY_PWA_PRECACHE_END__ */';
  final startIdx = swContent.indexOf(startMarker);
  final endIdx = swContent.indexOf(endMarker);
  if (startIdx != -1 && endIdx != -1 && endIdx > startIdx) {
    swContent = swContent.replaceRange(
      startIdx,
      endIdx + endMarker.length,
      formattedList,
    );
  }

  swFile.writeAsStringSync(swContent);
  stdout.writeln(
    'Stamped ${swFile.path}: ${urls.length} offline PWA assets (version $versionHex).',
  );
}
