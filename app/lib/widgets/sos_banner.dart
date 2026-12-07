import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../state/radio_controller.dart';
import 'tactical_button.dart';

class SosBanner extends StatelessWidget {
  const SosBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<RadioController>(
      builder: (context, controller, _) {
        final event = controller.activeSos;
        if (event == null) {
          return const SizedBox.shrink();
        }
        final mine = event.deviceId == controller.myId;
        final acknowledged = controller.myId != null &&
            event.acknowledgedBy.contains(controller.myId);
        return Container(
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: TacColors.red.withValues(alpha: 0.10),
            border: Border.all(color: TacColors.red.withValues(alpha: 0.7)),
            boxShadow: [
              BoxShadow(
                color: TacColors.red.withValues(alpha: 0.12),
                blurRadius: 18,
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.sos_rounded, color: TacColors.red, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'SOS · ${event.callsign}',
                      style: TacType.display(
                        size: 18,
                        letterSpacing: 1.2,
                        color: TacColors.red,
                      ),
                    ),
                  ),
                  Text(
                    formatClock(event.createdAt),
                    style: TacType.mono(size: 9, color: TacColors.muted),
                  ),
                ],
              ),
              if (event.message != null && event.message!.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  event.message!,
                  style: TacType.body(size: 12.5, color: TacColors.text),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: 5),
              Row(
                children: [
                  Text(
                    event.point == null
                        ? 'POSIZIONE NON DISPONIBILE'
                        : '${event.point!.latitude.toStringAsFixed(5)}, ${event.point!.longitude.toStringAsFixed(5)}',
                    style: TacType.mono(
                      size: 8.5,
                      color: event.point == null ? TacColors.amber : TacColors.muted,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'ACK ${event.acknowledgedBy.length}',
                    style: TacType.mono(size: 8.5, color: TacColors.muted),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (!mine && !acknowledged)
                    TacticalButton(
                      label: 'Ack',
                      icon: Icons.check_rounded,
                      compact: true,
                      onPressed: controller.acknowledgeSos,
                    ),
                  TacticalButton(
                    label: 'Sms',
                    icon: Icons.sms_outlined,
                    compact: true,
                    onPressed: () => controller.openSosSms(),
                  ),
                  if (!controller.sirenMuted)
                    TacticalButton(
                      label: 'Silenzia',
                      icon: Icons.volume_off_outlined,
                      compact: true,
                      onPressed: controller.silenceSiren,
                    ),
                  if (mine || controller.isCommander)
                    TacticalButton(
                      label: 'Chiudi',
                      icon: Icons.close_rounded,
                      compact: true,
                      variant: TacticalButtonVariant.danger,
                      onPressed: controller.resolveSos,
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
