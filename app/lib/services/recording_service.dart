import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';

import '../core/format.dart';
import '../services/audio_service.dart';

class RecordingEntry {
  const RecordingEntry({
    required this.path,
    required this.name,
    required this.sizeBytes,
    required this.modifiedAt,
  });

  final String path;
  final String name;
  final int sizeBytes;
  final DateTime modifiedAt;
}

class TrafficRecorder {
  RandomAccessFile? _file;
  File? _recording;
  int _dataBytes = 0;
  DateTime? _lastHeaderUpdate;
  String? currentChannel;

  bool get isRecording => _file != null;

  Future<void> start(String channelName) async {
    if (_file != null) {
      await stop();
    }
    final directory = await getApplicationDocumentsDirectory();
    final folder = Directory('${directory.path}/recordings');
    await folder.create(recursive: true);
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final file = File(
      '${folder.path}/${stamp}_${sanitizeFilePart(channelName)}.wav',
    );
    final raf = await file.open(mode: FileMode.write);
    _file = raf;
    _recording = file;
    _dataBytes = 0;
    _lastHeaderUpdate = DateTime.now();
    currentChannel = channelName;
    await _writeHeader(_dataBytes);
  }

  Future<void> append(Uint8List pcm) async {
    final raf = _file;
    if (raf == null || pcm.isEmpty) {
      return;
    }
    try {
      await raf.setPosition(44 + _dataBytes);
      await raf.writeFrom(pcm);
      _dataBytes += pcm.length;
      final now = DateTime.now();
      if (now.difference(_lastHeaderUpdate ?? now) > const Duration(seconds: 1)) {
        await _writeHeader(_dataBytes);
        _lastHeaderUpdate = now;
      }
    } catch (error) {
      debugPrint('Registrazione interrotta: $error');
      await stop();
    }
  }

  Future<File?> stop() async {
    final raf = _file;
    if (raf == null) {
      return null;
    }
    try {
      await _writeHeader(_dataBytes);
    } catch (_) {
      /* best effort */
    }
    await raf.close();
    final file = _recording;
    _file = null;
    _recording = null;
    _dataBytes = 0;
    currentChannel = null;
    return file;
  }

  Future<List<RecordingEntry>> list() async {
    final directory = await getApplicationDocumentsDirectory();
    final folder = Directory('${directory.path}/recordings');
    if (!await folder.exists()) {
      return const [];
    }
    final entries = <RecordingEntry>[];
    await for (final entity in folder.list()) {
      if (entity is! File || !entity.path.toLowerCase().endsWith('.wav')) {
        continue;
      }
      final stat = await entity.stat();
      entries.add(
        RecordingEntry(
          path: entity.path,
          name: entity.uri.pathSegments.isEmpty
              ? entity.path
              : entity.uri.pathSegments.last,
          sizeBytes: stat.size,
          modifiedAt: stat.modified,
        ),
      );
    }
    entries.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
    return entries;
  }

  Future<void> delete(RecordingEntry entry) async {
    final file = File(entry.path);
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<void> _writeHeader(int dataBytes) async {
    final raf = _file;
    if (raf == null) {
      return;
    }
    final header = _buildHeader(dataBytes);
    await raf.setPosition(0);
    await raf.writeFrom(header);
    await raf.setPosition(44 + dataBytes);
  }

  Uint8List _buildHeader(int dataBytes) {
    final builder = BytesBuilder();
    void ascii(String value) => builder.add(asciiEncode(value));
    void u32(int value) {
      final data = ByteData(4)..setUint32(0, value, Endian.little);
      builder.add(data.buffer.asUint8List());
    }

    void u16(int value) {
      final data = ByteData(2)..setUint16(0, value, Endian.little);
      builder.add(data.buffer.asUint8List());
    }

    ascii('RIFF');
    u32(36 + dataBytes);
    ascii('WAVE');
    ascii('fmt ');
    u32(16);
    u16(1);
    u16(1);
    u32(AudioService.sampleRate);
    u32(AudioService.sampleRate * 2);
    u16(2);
    u16(16);
    ascii('data');
    u32(dataBytes);
    return builder.takeBytes();
  }
}

List<int> asciiEncode(String value) => ascii.encode(value);
