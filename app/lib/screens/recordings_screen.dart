import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../services/recording_service.dart';
import '../state/radio_controller.dart';
import '../widgets/empty_state.dart';
import '../widgets/notice_banner.dart';
import '../widgets/tactical_background.dart';
import '../widgets/tactical_button.dart';
import '../widgets/tactical_card.dart';
import '../widgets/tac_header.dart';

class RecordingsScreen extends StatefulWidget {
  const RecordingsScreen({super.key});

  @override
  State<RecordingsScreen> createState() => _RecordingsScreenState();
}

class _RecordingsScreenState extends State<RecordingsScreen> {
  final AudioPlayer _player = AudioPlayer();
  late final StreamSubscription<PlayerState> _playerState;
  String? _playingPath;

  @override
  void initState() {
    super.initState();
    _playerState = _player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed && mounted) {
        setState(() => _playingPath = null);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(context.read<RadioController>().loadRecordings());
      }
    });
  }

  @override
  void dispose() {
    unawaited(_playerState.cancel());
    unawaited(_player.dispose());
    super.dispose();
  }

  Future<void> _toggle(RecordingEntry entry) async {
    try {
      if (_playingPath == entry.path) {
        if (_player.playing) {
          await _player.pause();
        } else {
          await _player.play();
        }
        return;
      }
      await _player.stop();
      await _player.setFilePath(entry.path);
      setState(() => _playingPath = entry.path);
      await _player.play();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Riproduzione non riuscita: $error')),
        );
      }
    }
  }

  Future<void> _delete(RecordingEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminare la registrazione?'),
        content: Text(entry.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annulla'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Elimina'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final controller = context.read<RadioController>();
    if (_playingPath == entry.path) {
      await _player.stop();
      if (mounted) {
        setState(() => _playingPath = null);
      }
    }
    await controller.deleteRecording(entry);
  }

  String _duration(int bytes) {
    final dataBytes = (bytes - 44).clamp(0, bytes);
    final seconds = dataBytes ~/ 32000;
    final minutes = seconds ~/ 60;
    final rest = seconds % 60;
    return '$minutes:${rest.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final entries = controller.recordings;
    return TacticalScaffold(
      child: Column(
        children: [
          TacHeader(
            title: 'Registrazioni',
            subtitle: 'Archivio locale · ${entries.length} file',
            showBack: true,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
              children: [
                const NoticeBanner(),
                if (!controller.recordingEnabled)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TacticalCard(
                      padding: const EdgeInsets.all(12),
                      accent: TacColors.amber,
                      child: Row(
                        children: [
                          const Icon(Icons.fiber_manual_record, size: 18, color: TacColors.amber),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              'La registrazione è disattivata. Attivala per salvare TX/RX in WAV.',
                              style: TacType.body(size: 11.5, color: TacColors.muted),
                            ),
                          ),
                          TacticalButton(
                            label: 'Attiva',
                            compact: true,
                            onPressed: () => unawaited(controller.setRecordingEnabled(true)),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (entries.isEmpty)
                  const EmptyState(
                    icon: Icons.graphic_eq_rounded,
                    title: 'Nessuna registrazione',
                    message:
                        'Le sessioni radio registrate compariranno qui, nella memoria privata dell\'app.',
                  )
                else
                  ...entries.map(
                    (entry) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TacticalCard(
                        padding: const EdgeInsets.all(11),
                        accent: _playingPath == entry.path
                            ? TacColors.primary
                            : TacColors.lineHot,
                        child: Row(
                          children: [
                            GestureDetector(
                              onTap: () => _toggle(entry),
                              child: Container(
                                width: 46,
                                height: 46,
                                color: TacColors.primary.withValues(alpha: 0.08),
                                child: Icon(
                                  _playingPath == entry.path && _player.playing
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                  color: TacColors.primary,
                                  size: 24,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    entry.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TacType.mono(
                                      size: 9.5,
                                      weight: FontWeight.w700,
                                      color: TacColors.text,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${formatDateTime(entry.modifiedAt)} · ${formatBytes(entry.sizeBytes)} · ${_duration(entry.sizeBytes)}',
                                    style: TacType.mono(
                                      size: 8,
                                      color: TacColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () => _delete(entry),
                              icon: const Icon(Icons.delete_outline_rounded, size: 19),
                              color: TacColors.dim,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                              tooltip: 'Elimina',
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                Text(
                  'I file restano sul dispositivo e non vengono inviati al relay. Sono WAV mono 16 kHz, 16 bit.',
                  style: TacType.body(size: 10.5, color: TacColors.dim, height: 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
