import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../screens/dispatch_screen.dart';
import '../state/radio_controller.dart';

/// Mostra all'unità la chiamata CAD attiva assegnata dalla centrale.
class AssignedIncidentBanner extends StatelessWidget {
  const AssignedIncidentBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<RadioController>(
      builder: (context, controller, _) {
        final myId = controller.myId;
        if (controller.canDispatch || myId == null) {
          return const SizedBox.shrink();
        }
        final open = controller.openIncidentsForDevice(myId);
        if (open.isEmpty) {
          return const SizedBox.shrink();
        }
        final incident = open.first;
        return GestureDetector(
          onTap: () => showIncidentSheet(
            context,
            incident.id,
            readOnly: true,
          ),
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 6, 12, 2),
            padding: const EdgeInsets.fromLTRB(11, 9, 9, 9),
            decoration: BoxDecoration(
              color: TacColors.action.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: TacColors.action.withValues(alpha: 0.55),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: incident.priority.color,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    incident.priority.code,
                    style: TacType.mono(
                      size: 9,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        open.length > 1
                            ? '${open.length} CHIAMATE ASSEGNATE · ${incident.id}'
                            : 'CHIAMATA ASSEGNATA · ${incident.id}',
                        style: TacType.mono(
                          size: 7,
                          weight: FontWeight.w700,
                          color: TacColors.action,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        incident.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TacType.display(size: 13),
                      ),
                      Text(
                        '${incident.status.label} · ${incident.location}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TacType.mono(
                          size: 6.5,
                          color: TacColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: TacColors.action,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
