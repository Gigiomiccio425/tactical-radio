import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_pcm_sound/flutter_pcm_sound.dart';
import 'package:just_audio/just_audio.dart';
import 'package:record/record.dart' hide IosAudioCategory;

import 'pcm_mixer.dart';
import 'radio_sfx.dart';

class AudioService {
  static const int sampleRate = 16000;
  static const int frameBytes = 1280; // 40 ms mono PCM16

  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _siren = AudioPlayer();
  final List<int> _micBuffer = <int>[];
  final List<Uint8List> _playbackQueue = <Uint8List>[];
  final Map<String, _MixSource> _sources = <String, _MixSource>{};

  StreamSubscription<Uint8List>? _micSubscription;
  Timer? _mixTimer;
  bool _initialized = false;
  bool _capturing = false;
  bool _sirenLoaded = false;
  bool _muted = false;
  double _volume = 1;
  double _squelch = 0;

  Future<void> init() async {
    if (_initialized) {
      return;
    }
    // Lasciamo gestire la sessione audio all'app: il plugin `record` non deve
    // riconfigurare la categoria/modalità.
    await _recorder.ios?.manageAudioSession(false);
    // Il motore PCM parte in categoria playback: quando non si trasmette
    // l'app è un ricevitore multimediale, non una chiamata. Il volume resta
    // quello media e l'audio delle altre app continua a suonare.
    await FlutterPcmSound.setup(
      sampleRate: sampleRate,
      channelCount: 1,
      iosAudioCategory: IosAudioCategory.playback,
      iosAllowBackgroundAudio: true,
    );
    await _configurePlaybackSession();
    final session = await AudioSession.instance;
    await session.setActive(true);
    await FlutterPcmSound.setFeedThreshold(1600);
    FlutterPcmSound.setFeedCallback(_onFeed);
    FlutterPcmSound.start();
    _initialized = true;
  }

  /// Sessione da ricevitore multimediale: categoria playback su iOS, usage
  /// media e focus "transient may duck" su Android. Non interrompe le altre
  /// app e non attiva il volume/indicatore da chiamata.
  Future<void> _configurePlaybackSession() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(
        AudioSessionConfiguration(
          avAudioSessionCategory: AVAudioSessionCategory.playback,
          avAudioSessionCategoryOptions:
              AVAudioSessionCategoryOptions.mixWithOthers |
              AVAudioSessionCategoryOptions.allowBluetoothA2dp,
          avAudioSessionMode: AVAudioSessionMode.defaultMode,
          androidAudioAttributes: const AndroidAudioAttributes(
            contentType: AndroidAudioContentType.music,
            flags: AndroidAudioFlags.none,
            usage: AndroidAudioUsage.media,
          ),
          androidAudioFocusGainType:
              AndroidAudioFocusGainType.gainTransientMayDuck,
          androidWillPauseWhenDucked: false,
        ),
      );
    } catch (error) {
      debugPrint('Sessione audio di riproduzione non applicata: $error');
    }
  }

  /// Sessione per il PTT: playAndRecord serve al microfono, ma resta in
  /// modalità default (niente voice/video chat), esce dall'altoparlante e
  /// lascia suonare le altre app.
  Future<void> _configureCaptureSession() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(
        AudioSessionConfiguration(
          avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
          avAudioSessionCategoryOptions:
              AVAudioSessionCategoryOptions.defaultToSpeaker |
              AVAudioSessionCategoryOptions.mixWithOthers |
              AVAudioSessionCategoryOptions.allowBluetoothA2dp,
          avAudioSessionMode: AVAudioSessionMode.defaultMode,
          androidAudioAttributes: const AndroidAudioAttributes(
            contentType: AndroidAudioContentType.music,
            flags: AndroidAudioFlags.none,
            usage: AndroidAudioUsage.media,
          ),
          androidAudioFocusGainType:
              AndroidAudioFocusGainType.gainTransientMayDuck,
          androidWillPauseWhenDucked: false,
        ),
      );
    } catch (error) {
      debugPrint('Sessione audio di cattura non applicata: $error');
    }
  }

  /// Applica subito i controlli del frontale radio: mute, volume e squelch.
  void configureOutput({bool? muted, double? volume, double? squelch}) {
    _muted = muted ?? _muted;
    _volume = (volume ?? _volume).clamp(0.0, 1.0);
    _squelch = (squelch ?? _squelch).clamp(0.0, 1.0);
    if (_muted) {
      _sources.clear();
    }
  }

  bool get muted => _muted;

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
    // Passa alla sessione di cattura prima di aprire il microfono: il plugin
    // `record` non deve gestire la sessione né rubare il focus audio.
    await _configureCaptureSession();
    final stream = await _recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: sampleRate,
        numChannels: 1,
        autoGain: true,
        echoCancel: true,
        noiseSuppress: true,
        streamBufferSize: frameBytes,
        // `record` non deve richiedere il focus audio: ci pensa audio_session
        // con un focus temporaneo che al massimo abbassa le altre app.
        audioInterruption: AudioInterruptionMode.none,
        // Niente HFP/auricolare da chiamata: solo uscita multimediale A2DP.
        iosConfig: IosRecordConfig(
          categoryOptions: [
            IosAudioCategoryOption.defaultToSpeaker,
            IosAudioCategoryOption.allowBluetoothA2DP,
            IosAudioCategoryOption.mixWithOthers,
          ],
        ),
        // Sorgente microfono normale: niente modalità comunicazione Android.
        androidConfig: AndroidRecordConfig(
          audioSource: AndroidAudioSource.mic,
          audioManagerMode: AudioManagerMode.modeNormal,
          manageBluetooth: false,
          speakerphone: false,
        ),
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
    // Torna alla sessione multimediale dopo la registrazione, così il
    // playback non resta nella categoria da chiamata.
    await _configurePlaybackSession();
  }

  /// Riproduce un effetto radio (sidetone PTT, roger beep, chirp canale).
  /// I toni sono brevi e vengono accodati direttamente al motore PCM.
  Future<void> playSfx(RadioSfx effect) async {
    if (!_initialized || _muted) {
      return;
    }
    final pcm = RadioSfxSynth.build(effect);
    if (pcm.isEmpty) {
      return;
    }
    try {
      await FlutterPcmSound.feed(PcmArrayInt16.fromList(pcm16ToSamples(pcm)));
    } catch (error) {
      debugPrint('Effetto radio non riprodotto: $error');
    }
  }

  /// Accoda l'audio di un operatore. Ogni sorgente ha il proprio buffer: il
  /// mixer li somma a intervalli di 40 ms, così più persone possono parlare
  /// contemporaneamente senza che un flusso cancelli l'altro.
  void enqueuePlayback(Uint8List pcm, {String source = 'remote'}) {
    if (pcm.isEmpty || _muted) {
      return;
    }
    // Squelch: sotto la soglia il frame è rumore di fondo e non si apre
    // l'altoparlante. Lo squelch a 0 lascia passare tutto (monitor aperto).
    if (_squelch > 0 && estimateLevel(pcm) < _squelch) {
      return;
    }
    final buffer = _sources.putIfAbsent(source, _MixSource.new);
    buffer.lastAt = DateTime.now();
    buffer.frames.add(pcm);
    while (buffer.frames.length > 8) {
      buffer.frames.removeAt(0);
    }
    _startMixer();
  }

  void _startMixer() {
    if (_mixTimer != null) {
      return;
    }
    _mixTimer = Timer.periodic(
      const Duration(milliseconds: 40),
      (_) => _mixTick(),
    );
  }

  void _mixTick() {
    if (!_initialized || _sources.isEmpty) {
      if (_sources.isEmpty) {
        _mixTimer?.cancel();
        _mixTimer = null;
      }
      return;
    }
    final now = DateTime.now();
    final frames = <Uint8List>[];
    for (final entry in _sources.entries.toList()) {
      final buffer = entry.value;
      final stale =
          now.difference(buffer.lastAt) > const Duration(milliseconds: 700);
      if (buffer.frames.isNotEmpty) {
        frames.add(buffer.frames.removeAt(0));
      } else if (!stale) {
        // Mantiene l'allineamento del frame con le altre sorgenti attive.
        frames.add(Uint8List(frameBytes));
      } else {
        _sources.remove(entry.key);
      }
    }
    if (frames.isEmpty) {
      return;
    }
    unawaited(
      _feedMixed(_applyGain(PcmMixer.mix(frames, frameBytes: frameBytes))),
    );
  }

  Uint8List _applyGain(Uint8List pcm) {
    if (_volume >= 0.999 || pcm.isEmpty) {
      return pcm;
    }
    final data = ByteData.sublistView(pcm);
    final out = Uint8List(pcm.length);
    final outData = ByteData.sublistView(out);
    final count = pcm.length ~/ 2;
    for (var i = 0; i < count; i++) {
      final sample = (data.getInt16(i * 2, Endian.little) * _volume).round();
      outData.setInt16(
        i * 2,
        sample.clamp(-32768, 32767),
        Endian.little,
      );
    }
    return out;
  }

  Future<void> _feedMixed(Uint8List pcm) async {
    if (!_initialized || pcm.isEmpty || _muted) {
      return;
    }
    try {
      await FlutterPcmSound.feed(PcmArrayInt16.fromList(pcm16ToSamples(pcm)));
    } catch (error) {
      debugPrint('Mixaggio PCM fallito: $error');
    }
  }

  void clearPlayback() {
    _playbackQueue.clear();
    _sources.clear();
    _mixTimer?.cancel();
    _mixTimer = null;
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
    _mixTimer?.cancel();
    _mixTimer = null;
    _sources.clear();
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

class _MixSource {
  final List<Uint8List> frames = <Uint8List>[];
  DateTime lastAt = DateTime.now();
}
