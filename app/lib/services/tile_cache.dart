import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;

/// Cache su disco delle tessere mappa. In modalità offline non viene fatta
/// alcuna richiesta di rete: si usano solo i file già salvati.
class TacticalTileProvider extends TileProvider {
  TacticalTileProvider({
    required this.cacheDirectory,
    required this.offline,
    this.userAgentPackageName = 'com.tacticalradio.tactical_radio',
    this.timeout = const Duration(seconds: 12),
  });

  final Directory cacheDirectory;
  final bool offline;
  final String userAgentPackageName;
  final Duration timeout;
  final http.Client _client = http.Client();

  @override
  bool get supportsCancelLoading => false;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    return TacticalTileImage(
      url: getTileUrl(coordinates, options),
      cacheDirectory: cacheDirectory,
      offline: offline,
      userAgentPackageName: userAgentPackageName,
      timeout: timeout,
    );
  }

  /// Scarica una tessera nella cache (usato dal comando "salva area").
  Future<bool> prefetch(String url) async {
    if (offline) {
      return _fileFor(url).existsSync();
    }
    try {
      await _bytesFor(url);
      return true;
    } catch (error) {
      debugPrint('Tessera non scaricata: $error');
      return false;
    }
  }

  Future<Uint8List> _bytesFor(String url) async {
    final file = _fileFor(url);
    if (await file.exists()) {
      final cached = await file.readAsBytes();
      if (cached.isNotEmpty) {
        return cached;
      }
    }
    if (offline) {
      throw StateError('Tessera non disponibile offline');
    }
    final response = await _client
        .get(
          Uri.parse(url),
          headers: {
            'User-Agent': userAgentPackageName,
            'Accept': 'image/png,image/*;q=0.8',
          },
        )
        .timeout(timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException('Tessera ${response.statusCode}: $url');
    }
    final bytes = response.bodyBytes;
    if (bytes.isEmpty) {
      throw StateError('Tessera vuota: $url');
    }
    await _writeTile(file, bytes);
    return bytes;
  }

  File _fileFor(String url) =>
      File('${cacheDirectory.path}/${_cacheKey(url)}.tile');

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }
}

class TacticalTileImage extends ImageProvider<TacticalTileImage> {
  const TacticalTileImage({
    required this.url,
    required this.cacheDirectory,
    required this.offline,
    required this.userAgentPackageName,
    required this.timeout,
  });

  final String url;
  final Directory cacheDirectory;
  final bool offline;
  final String userAgentPackageName;
  final Duration timeout;

  @override
  Future<TacticalTileImage> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<TacticalTileImage>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    TacticalTileImage key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _loadAsync(key, decode),
      scale: 1,
      debugLabel: 'tactical-tile',
    );
  }

  Future<ui.Codec> _loadAsync(
    TacticalTileImage key,
    ImageDecoderCallback decode,
  ) async {
    final provider = _SharedTileLoader(
      cacheDirectory: key.cacheDirectory,
      offline: key.offline,
      userAgentPackageName: key.userAgentPackageName,
      timeout: key.timeout,
    );
    final bytes = await provider.load(key.url);
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    return decode(buffer);
  }

  @override
  bool operator ==(Object other) {
    return other is TacticalTileImage &&
        other.url == url &&
        other.cacheDirectory.path == cacheDirectory.path &&
        other.offline == offline;
  }

  @override
  int get hashCode => Object.hash(url, cacheDirectory.path, offline);

  @override
  String toString() => 'TacticalTileImage($url, offline: $offline)';
}

/// Condivide un solo client HTTP e la stessa logica di cache tra le immagini.
class _SharedTileLoader {
  _SharedTileLoader({
    required this.cacheDirectory,
    required this.offline,
    required this.userAgentPackageName,
    required this.timeout,
  });

  static final Map<String, Future<Uint8List>> _inFlight = {};
  static final http.Client _client = http.Client();

  final Directory cacheDirectory;
  final bool offline;
  final String userAgentPackageName;
  final Duration timeout;

  Future<Uint8List> load(String url) async {
    final file = File('${cacheDirectory.path}/${_cacheKey(url)}.tile');
    if (file.existsSync()) {
      final cached = await file.readAsBytes();
      if (cached.isNotEmpty) {
        return cached;
      }
    }
    if (offline) {
      return Future<Uint8List>.error(StateError('offline'));
    }
    return _inFlight.putIfAbsent(url, () async {
      try {
        final response = await _client
            .get(
              Uri.parse(url),
              headers: {
                'User-Agent': userAgentPackageName,
                'Accept': 'image/png,image/*;q=0.8',
              },
            )
            .timeout(timeout);
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw HttpException('Tessera ${response.statusCode}');
        }
        final bytes = response.bodyBytes;
        await _writeTile(file, bytes);
        return bytes;
      } finally {
        _inFlight.remove(url);
      }
    });
  }
}

/// Scrittura atomica: un crash non deve lasciare una tessera troncata
/// che poi verrebbe servita per sempre dalla cache offline.
Future<void> _writeTile(File file, Uint8List bytes) async {
  await file.parent.create(recursive: true);
  final temporary = File('${file.path}.part');
  await temporary.writeAsBytes(bytes, flush: true);
  await temporary.rename(file.path);
}

/// Hash stabile e corto dell'URL, usato come nome file.
String _cacheKey(String url) {
  var hash = 0x811c9dc5;
  for (final code in url.codeUnits) {
    hash ^= code;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  var hash2 = 0x1000193;
  for (var i = url.length - 1; i >= 0; i--) {
    hash2 ^= url.codeUnitAt(i);
    hash2 = (hash2 * 0x85ebca6b) & 0xFFFFFFFF;
  }
  return '${hash.toRadixString(16).padLeft(8, '0')}'
      '${hash2.toRadixString(16).padLeft(8, '0')}';
}
