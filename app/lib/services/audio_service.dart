import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_pcm_sound/flutter_pcm_sound.dart';
import 'package:just_audio/just_audio.dart';
import 'package:record/record.dart' hide IosAudioCategory;

class AudioService {
  static const int sampleRate = 16000;
  static const int frameBytes = 1280; // 40 ms mono PCM16
  static const int _maxPlaybackFrames = 100;

  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _siren = AudioPlayer();
  final List<int> _micBuffer = <int>[];
  final List<Uint8List> _playbackQueue = <Uint8List>[];

  StreamSubscription<Uint8List>? _micSubscription;
  bool _initialized = false;
  bool _capturing = false;
  bool _sirenLoaded = false;

  Future<void> init() async {
    if (_initialized) {
      return;
    }
    final session = await AudioSession.instance;
    await session.configure(
      AudioSessionConfiguration(
        avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
        avAudioSessionCategoryOptions: AVAudioSessionCategoryOptions.allowBluetooth |
            AVAudioSessionCategoryOptions.defaultToSpeaker,
        avAudioSessionMode: AVAudioSessionMode.voiceChat,
        androidAudioAttributes: const AndroidAudioAttributes(
          contentType: AndroidAudioContentType.speech,
          flags: AndroidAudioFlags.none,
          usage: AndroidAudioUsage.voiceCommunication,
        ),
        androidAudioFocusGainType: AndroidAudioFocusGainType.gainTransient,
        androidWillPauseWhenDucked: true,
      ),
    );
    await session.setActive(true);
    await FlutterPcmSound.setup(
      sampleRate: sampleRate,
      channelCount: 1,
      iosAudioCategory: IosAudioCategory.playAndRecord,
      iosAllowBackgroundAudio: true,
    );
    await FlutterPcmSound.setFeedThreshold(1600);
    FlutterPcmSound.setFeedCallback(_onFeed);
    FlutterPcmSound.start();
    _initialized = true;
  }

  Future<bool> ensureMicPermission() async {
    try {
      return await _recorder.hasPermission();
    } catch (error) {
      debugPrint('Permesso microfono non disponibile: $error');
      return false;
    }
  }

  Future<void> startCapture({
    required void Function(Uint8List pcm) onFrame,
    required void Function(double level) onLevel,
  }) async {
    if (_capturing || !_initialized) {
      return;
    }
    if (!await ensureMicPermission()) {
      throw StateError('Permesso microfono negato');
    }
    _micBuffer.clear();
    _capturing = true;
    final stream = await _recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: sampleRate,
        numChannels: 1,
        autoGain: true,
        echoCancel: true,
        noiseSuppress: true,
        streamBufferSize: frameBytes,
      ),
    );
    _micSubscription = stream.listen((chunk) {
      if (!_capturing) {
        return;
      }
      _micBuffer.addAll(chunk);
      while (_micBuffer.length >= frameBytes) {
        final frame = Uint8List.fromList(_micBuffer.sublist(0, frameBytes));
        _micBuffer.removeRange(0, frameBytes);
        onLevel(estimateLevel(frame));
        onFrame(frame);
      }
    });
  }

  Future<void> stopCapture() async {
    _capturing = false;
    _micBuffer.clear();
    final subscription = _micSubscription;
    _micSubscription = null;
    if (subscription != null) {
      await subscription.cancel();
    }
    try {
      await _recorder.stop();
    } catch (_) {
      /* recorder may already be stopped */
    }
  }

  void enqueuePlayback(Uint8List pcm) {
    if (pcm.isEmpty) {
      return;
    }
    _playbackQueue.add(pcm);
    while (_playbackQueue.length > _maxPlaybackFrames) {
      _playbackQueue.removeAt(0);
    }
  }

  void clearPlayback() {
    _playbackQueue.clear();
  }

  Future<void> startSiren() async {
    try {
      if (!_sirenLoaded) {
        await _siren.setAsset('assets/audio/siren.wav');
        await _siren.setLoopMode(LoopMode.one);
        _sirenLoaded = true;
      }
      if (!_siren.playing) {
        await _siren.play();
      }
    } catch (error) {
      debugPrint('Sirena non disponibile: $error');
    }
  }

  Future<void> stopSiren() async {
    try {
      await _siren.stop();
    } catch (_) {
      /* ignore */
    }
  }

  Future<void> dispose() async {
    await stopCapture();
    await stopSiren();
    await _siren.dispose();
    await _recorder.dispose();
    if (_initialized) {
      try {
        FlutterPcmSound.setFeedCallback(null);
      } catch (_) {
        /* ignore */
      }
    }
  }

  void _onFeed(int remainingFrames) {
    unawaited(_feed(remainingFrames));
  }

  Future<void> _feed(int remainingFrames) async {
    if (!_initialized || _playbackQueue.isEmpty) {
      return;
    }
    var fed = 0;
    while (_playbackQueue.isNotEmpty && fed < 2) {
      final bytes = _playbackQueue.removeAt(0);
      final samples = pcm16ToSamples(bytes);
      if (samples.isEmpty) {
        continue;
      }
      try {
        await FlutterPcmSound.feed(PcmArrayInt16.fromList(samples));
        fed += 1;
      } catch (error) {
        debugPrint('Playback PCM fallito: $error');
        break;
      }
    }
  }

  static double estimateLevel(Uint8List pcm) {
    if (pcm.length < 2) {
      return 0;
    }
    final data = ByteData.sublistView(pcm);
    final count = pcm.length ~/ 2;
    var sumSquares = 0.0;
    for (var i = 0; i < count; i++) {
      final sample = data.getInt16(i * 2, Endian.little) / 32768.0;
      sumSquares += sample * sample;
    }
    return sqrt(sumSquares / count).clamp(0.0, 1.0);
  }

  static List<int> pcm16ToSamples(Uint8List pcm) {
    final data = ByteData.sublistView(pcm);
    final count = pcm.length ~/ 2;
    return List<int>.generate(
      count,
      (index) => data.getInt16(index * 2, Endian.little),
    );
  }
}
