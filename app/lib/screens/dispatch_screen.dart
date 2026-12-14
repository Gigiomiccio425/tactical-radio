import 'package:collection/collection.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../models/incident.dart';
import '../models/member.dart';
import '../state/radio_controller.dart';
import '../widgets/connection_badge.dart';
import '../widgets/member_avatar.dart';
import '../widgets/member_sheet.dart';
import '../widgets/status_pill.dart';
import 'direct_chat_screen.dart';

class DispatchScreen extends StatefulWidget {
  const DispatchScreen({super.key});

  @override
  State<DispatchScreen> createState() => _DispatchScreenState();
}

class _DispatchScreenState extends State<DispatchScreen> {
  final MapController _map = MapController();
  bool _showIncidents = true;

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  void _fitAll(RadioController controller) {
    final points = <LatLng>[
      if (controller.ownLocation != null) controller.ownLocation!,
      ...controller.members
          .where((member) => member.location != null)
          .map((member) => member.location!),
      ...controller.activeIncidents
          .where((incident) => incident.point != null)
          .map((incident) => incident.point!),
    ];
    if (points.isEmpty) {
      return;
    }
    _map.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(points),
        padding: const EdgeInsets.all(46),
        maxZoom: 15,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final units = controller.allMembers
        .where((member) => member.deviceId != controller.myId)
        .toList()
      ..sort((a, b) {
        if (a.online != b.online) {
          return a.online ? -1 : 1;
        }
        return a.callsign.compareTo(b.callsign);
      });
    final incidents = controller.activeIncidents;
    final assignedCount = units
        .where((member) => controller.openIncidentsForDevice(member.deviceId).isNotEmpty)
        .length;
    final initialCenter =
        controller.ownLocation ??
        (incidents.firstWhereOrNull((incident) => incident.point != null)
                ?.point) ??
        (units.firstWhereOrNull((member) => member.location != null)?.location) ??
        const LatLng(42.5, 12.5);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'DISPATCH · CENTRALE',
                      style: TacType.mono(
                        size: 8,
                        weight: FontWeight.w700,
                        color: TacColors.action,
                        letterSpacing: 1.6,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text('Centrale operativa', style: TacType.display(size: 26)),
                  ],
                ),
              ),
              ConnectionBadge(
                state: controller.relayState,
                authenticated: controller.authenticated,
                compact: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: _ActionButton(
                  icon: Icons.person_search_rounded,
                  label: 'CONTATTI',
                  onTap: () => _openContacts(context, controller),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: _ActionButton(
                  icon: Icons.campaign_rounded,
                  label: 'BROADCAST',
                  onTap: () => _openBroadcast(context, controller),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                flex: 1,
                child: _ActionButton(
                  icon: Icons.add_rounded,
                  label: 'NUOVA',
                  primary: true,
                  onTap: () => _openCreateIncident(context),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 7),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(
                  color: TacColors.primary,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${units.where((m) => m.online).length} UNITÀ ONLINE · '
                  '$assignedCount IN CAMPO · ${incidents.length} CHIAMATE',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TacType.mono(
                    size: 7,
                    weight: FontWeight.w700,
                    color: TacColors.muted,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 7),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              height: 190,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: FlutterMap(
                      mapController: _map,
                      options: MapOptions(
                        initialCenter: initialCenter,
                        initialZoom: 14,
                        minZoom: 3,
                        maxZoom: 19,
                        backgroundColor: TacColors.bgDeep,
                        interactionOptions: const InteractionOptions(
                          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                        ),
                      ),
                      children: [
                        if (!controller.previewMode)
                          TileLayer(
                            urlTemplate:
                                'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png',
                            subdomains: const ['a', 'b', 'c', 'd'],
                            userAgentPackageName:
                                'com.tacticalradio.tactical_radio',
                          ),
                        MarkerLayer(
                          markers: [
                            if (controller.ownLocation != null)
                              Marker(
                                point: controller.ownLocation!,
                                width: 34,
                                height: 34,
                                child: const _OwnMarker(),
                              ),
                            ...units
                                .where((member) => member.location != null)
                                .map(
                                  (member) => Marker(
                                    point: member.location!,
                                    width: 82,
                                    height: 58,
                                    child: _UnitMarker(
                                      member: member,
                                      assigned: controller
                                          .openIncidentsForDevice(member.deviceId)
                                          .isNotEmpty,
                                      onTap: () => showMemberSheet(
                                        context,
                                        controller,
                                        member,
                                      ),
                                    ),
                                  ),
                                ),
                            ...incidents
                                .where((incident) => incident.point != null)
                                .map(
                                  (incident) => Marker(
                                    point: incident.point!,
                                    width: 56,
                                    height: 56,
                                    child: _IncidentMarker(
                                      incident: incident,
                                      onTap: () => showIncidentSheet(
                                        context,
                                        incident.id,
                                      ),
                                    ),
                                  ),
                                ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: TacColors.surface.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: TacColors.line),
                      ),
                      child: Text(
                        'LIVE',
                        style: TacType.mono(
                          size: 7,
                          weight: FontWeight.w700,
                          color: TacColors.primary,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 8,
                    top: 8,
                    child: GestureDetector(
                      onTap: () => _fitAll(controller),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: TacColors.surface.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: TacColors.line),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.zoom_out_map_rounded,
                              size: 12,
                              color: TacColors.text,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'VEDI TUTTE',
                              style: TacType.mono(
                                size: 6.5,
                                weight: FontWeight.w700,
                                color: TacColors.text,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 8,
                    bottom: 6,
                    child: Text(
                      '© OpenStreetMap · CARTO',
                      style: TacType.mono(
                        size: 5.5,
                        color: TacColors.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 9),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            height: 38,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: TacColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: TacColors.line),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _Segment(
                    label: 'CHIAMATE ${incidents.length}',
                    active: _showIncidents,
                    onTap: () => setState(() => _showIncidents = true),
                  ),
                ),
                Expanded(
                  child: _Segment(
                    label: 'UNITÀ ${units.length}',
                    active: !_showIncidents,
                    onTap: () => setState(() => _showIncidents = false),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: _showIncidents
              ? _IncidentList(
                  incidents: incidents,
                  controller: controller,
                  onOpen: (incident) =>
                      showIncidentSheet(context, incident.id),
                  onCreate: () => _openCreateIncident(context),
                )
              : _UnitList(
                  units: units,
                  controller: controller,
                  onChat: (member) => _openDirect(context, member.deviceId),
                  onInfo: (member) =>
                      showMemberSheet(context, controller, member),
                ),
        ),
      ],
    );
  }
}

void _openCreateIncident(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: TacColors.surface,
    builder: (_) => const _CreateIncidentSheet(),
  );
}

void showIncidentSheet(
  BuildContext context,
  String incidentId, {
  bool readOnly = false,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: TacColors.surface,
    builder: (_) => _IncidentSheet(
      incidentId: incidentId,
      readOnly: readOnly,
    ),
  );
}

void _openDirect(BuildContext context, String peerId) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => DirectChatScreen(peerId: peerId),
    ),
  );
}

void _openContacts(BuildContext context, RadioController controller) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: TacColors.surface,
    builder: (sheetContext) => _ContactsSheet(controller: controller),
  );
}

Future<void> _openBroadcast(
  BuildContext context,
  RadioController controller,
) async {
  final text = TextEditingController();
  final message = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('COMUNICAZIONE A TUTTE LE UNITÀ'),
      content: TextField(
        controller: text,
        autofocus: true,
        maxLines: 3,
        maxLength: 240,
        style: TacType.body(size: 13.5),
        decoration: const InputDecoration(
          hintText: 'Es. Tutte le unità, passare su canale 2.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('ANNULLA'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(text.text.trim()),
          child: const Text('INVIA'),
        ),
      ],
    ),
  );
  text.dispose();
  if (message == null || message.isEmpty) {
    return;
  }
  final sent = await controller.broadcastDispatch(message);
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          sent ? 'Comunicazione inviata a tutte le unità.' : 'Invio non riuscito.',
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 36,
        decoration: BoxDecoration(
          color: primary ? TacColors.action : TacColors.surface,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: primary ? TacColors.action : TacColors.line,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 14,
              color: primary ? Colors.white : TacColors.text,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TacType.mono(
                  size: 6.8,
                  weight: FontWeight.w700,
                  color: primary ? Colors.white : TacColors.text,
                  letterSpacing: 0.3,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? TacColors.text : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          label,
          style: TacType.mono(
            size: 7.5,
            weight: FontWeight.w700,
            color: active ? TacColors.bg : TacColors.muted,
            letterSpacing: 0.4,
          ),
        ),
      ),
    );
  }
}

class _OwnMarker extends StatelessWidget {
  const _OwnMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: TacColors.primary,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: const [
          BoxShadow(color: Color(0x441E6B54), blurRadius: 10),
        ],
      ),
      child: const Icon(Icons.navigation_rounded, size: 14, color: Colors.white),
    );
  }
}

class _UnitMarker extends StatelessWidget {
  const _UnitMarker({
    required this.member,
    required this.assigned,
    required this.onTap,
  });

  final Member member;
  final bool assigned;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: TacColors.surface,
              shape: BoxShape.circle,
              border: Border.all(
                color: assigned ? TacColors.action : member.status.color,
                width: 2,
              ),
              boxShadow: const [
                BoxShadow(color: Color(0x3317211C), blurRadius: 8),
              ],
            ),
            child: Text(
              initials(member.callsign),
              style: TacType.mono(
                size: 8,
                weight: FontWeight.w700,
                color: member.status.color,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: TacColors.surface.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              member.callsign,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TacType.mono(
                size: 5.8,
                weight: FontWeight.w700,
                color: TacColors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _IncidentMarker extends StatelessWidget {
  const _IncidentMarker({required this.incident, required this.onTap});

  final Incident incident;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Center(
        child: Container(
          width: 42,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: incident.priority.color,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: [
              BoxShadow(
                color: incident.priority.color.withValues(alpha: 0.4),
                blurRadius: 12,
              ),
            ],
          ),
          child: Text(
            incident.priority.code,
            style: TacType.mono(
              size: 10,
              weight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

class _IncidentList extends StatelessWidget {
  const _IncidentList({
    required this.incidents,
    required this.controller,
    required this.onOpen,
    required this.onCreate,
  });

  final List<Incident> incidents;
  final RadioController controller;
  final ValueChanged<Incident> onOpen;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    if (incidents.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: TacColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: TacColors.line),
            ),
            child: Column(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: TacColors.primaryContainer,
                    borderRadius: BorderRadius.circular(17),
                  ),
                  child: const Icon(
                    Icons.support_agent_rounded,
                    color: TacColors.primary,
                    size: 26,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Nessuna chiamata attiva',
                  style: TacType.display(size: 18),
                ),
                const SizedBox(height: 4),
                Text(
                  'La centrale è pronta. Apri una chiamata per assegnare '
                  'unità, inviare coordinate e parlare con gli operatori.',
                  textAlign: TextAlign.center,
                  style: TacType.body(size: 11, color: TacColors.muted),
                ),
                const SizedBox(height: 12),
                _ActionButton(
                  icon: Icons.add_rounded,
                  label: 'NUOVA CHIAMATA',
                  primary: true,
                  onTap: onCreate,
                ),
              ],
            ),
          ),
        ],
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      itemCount: incidents.length,
      separatorBuilder: (_, _) => const SizedBox(height: 7),
      itemBuilder: (context, index) {
        final incident = incidents[index];
        final assigned = controller.members
            .where(
              (member) =>
                  incident.assignedDeviceIds.contains(member.deviceId),
            )
            .toList();
        return GestureDetector(
          onTap: () => onOpen(incident),
          child: Container(
            decoration: BoxDecoration(
              color: TacColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: TacColors.line),
            ),
            child: Row(
              children: [
                Container(
                  width: 5,
                  height: 78,
                  decoration: BoxDecoration(
                    color: incident.priority.color,
                    borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(15),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              incident.id,
                              style: TacType.mono(
                                size: 7,
                                weight: FontWeight.w700,
                                color: incident.priority.color,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${incident.category.label} · '
                              'APERTA ${formatClock(incident.createdAt)}',
                              style: TacType.mono(
                                size: 6.5,
                                color: TacColors.dim,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          incident.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TacType.display(size: 14),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            const Icon(
                              Icons.place_outlined,
                              size: 10,
                              color: TacColors.muted,
                            ),
                            const SizedBox(width: 2),
                            Expanded(
                              child: Text(
                                incident.location,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TacType.mono(
                                  size: 6.5,
                                  color: TacColors.muted,
                                ),
                              ),
                            ),
                            if (assigned.isNotEmpty)
                              Text(
                                assigned.map((m) => m.callsign).join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TacType.mono(
                                  size: 6.5,
                                  weight: FontWeight.w700,
                                  color: TacColors.primary,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: incident.status.color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    incident.status.label,
                    style: TacType.mono(
                      size: 6,
                      weight: FontWeight.w700,
                      color: incident.status.color,
                    ),
                  ),
                ),
                const SizedBox(width: 9),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _UnitList extends StatelessWidget {
  const _UnitList({
    required this.units,
    required this.controller,
    required this.onChat,
    required this.onInfo,
  });

  final List<Member> units;
  final RadioController controller;
  final ValueChanged<Member> onChat;
  final ValueChanged<Member> onInfo;

  @override
  Widget build(BuildContext context) {
    if (units.isEmpty) {
      return const Center(
        child: Text(
          'Nessuna unità sul relay.',
          style: TextStyle(color: TacColors.muted, fontSize: 12),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      itemCount: units.length,
      separatorBuilder: (_, _) => const SizedBox(height: 7),
      itemBuilder: (context, index) {
        final member = units[index];
        final open = controller.openIncidentsForDevice(member.deviceId);
        final incident = open.isEmpty ? null : open.first;
        return GestureDetector(
          onTap: () => onInfo(member),
          child: Opacity(
            opacity: member.online ? 1 : 0.62,
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
              decoration: BoxDecoration(
                color: TacColors.surface,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: TacColors.line),
              ),
              child: Row(
                children: [
                  MemberAvatar(member: member, size: 36),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                member.callsign,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TacType.display(size: 14),
                              ),
                            ),
                            if (member.isCommander || member.isDispatcher) ...[
                              const SizedBox(width: 4),
                              Text(
                                member.isCommander ? 'CMD' : 'DSP',
                                style: TacType.mono(
                                  size: 6,
                                  weight: FontWeight.w700,
                                  color: member.isCommander
                                      ? TacColors.amber
                                      : TacColors.blue,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: member.online
                                    ? member.status.color
                                    : TacColors.dim,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              member.online
                                  ? '${member.status.code} · ${member.status.label}'
                                  : 'OFFLINE · ${relativeTime(member.lastSeenAt).toUpperCase()}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TacType.mono(
                                size: 6.5,
                                color: member.online
                                    ? member.status.color
                                    : TacColors.dim,
                              ),
                            ),
                          ],
                        ),
                        if (incident != null) ...[
                          const SizedBox(height: 3),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: incident.priority.color.withValues(
                                alpha: 0.12,
                              ),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '${incident.id} · ${incident.title}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TacType.mono(
                                size: 6,
                                weight: FontWeight.w700,
                                color: incident.priority.color,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        formatDistance(controller.ownLocation, member.location),
                        style: TacType.mono(
                          size: 6.5,
                          weight: FontWeight.w700,
                          color: TacColors.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        member.battery == null ? '—' : '${member.battery}%',
                        style: TacType.mono(
                          size: 6.5,
                          color: TacColors.dim,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          _RowIcon(
                            icon: Icons.forum_rounded,
                            onTap: () => onChat(member),
                          ),
                          const SizedBox(width: 4),
                          _RowIcon(
                            icon: Icons.mic_rounded,
                            color: TacColors.action,
                            onTap: () => onChat(member),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RowIcon extends StatelessWidget {
  const _RowIcon({
    required this.icon,
    required this.onTap,
    this.color = TacColors.text,
  });

  final IconData icon;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: TacColors.surface2,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: TacColors.line),
        ),
        child: Icon(icon, size: 13, color: color),
      ),
    );
  }
}

class _CreateIncidentSheet extends StatefulWidget {
  const _CreateIncidentSheet();

  @override
  State<_CreateIncidentSheet> createState() => _CreateIncidentSheetState();
}

class _CreateIncidentSheetState extends State<_CreateIncidentSheet> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _location = TextEditingController();
  final TextEditingController _summary = TextEditingController();
  IncidentCategory _category = IncidentCategory.medical;
  IncidentPriority _priority = IncidentPriority.p2;
  bool _useLocation = false;
  bool _sending = false;

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    _summary.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_title.text.trim().length < 2 || _sending) {
      return;
    }
    final controller = context.read<RadioController>();
    setState(() => _sending = true);
    final point = _useLocation ? controller.ownLocation : null;
    final locationText = _location.text.trim();
    final sent = await controller.createIncident(
      title: _title.text,
      category: _category,
      priority: _priority,
      summary: _summary.text,
      point: point,
      locationLabel: locationText.isNotEmpty
          ? locationText
          : (point != null ? 'Posizione centrale' : null),
    );
    if (!mounted) {
      return;
    }
    setState(() => _sending = false);
    if (sent) {
      Navigator.of(context).pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chiamata non aperta. Controlla il relay.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final desiredHeight = screenHeight * 0.86;
    final maxHeight = screenHeight - keyboard - 12;
    final sheetHeight = desiredHeight > maxHeight
        ? maxHeight
        : desiredHeight;
    final hasLocation = context.watch<RadioController>().ownLocation != null;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SizedBox(
        height: sheetHeight,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                children: [
                  Text(
                    'NUOVA CHIAMATA',
                    style: TacType.mono(
                      size: 8,
                      weight: FontWeight.w700,
                      color: TacColors.action,
                      letterSpacing: 1.4,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Apri una chiamata',
                          style: TacType.display(size: 23),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                  TextField(
                    controller: _title,
                    autofocus: true,
                    maxLength: 120,
                    style: TacType.body(size: 14),
                    decoration: const InputDecoration(
                      labelText: 'Titolo',
                      hintText: 'Es. Incidente stradale',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _location,
                    maxLength: 120,
                    style: TacType.body(size: 13),
                    decoration: const InputDecoration(
                      labelText: 'Luogo / indirizzo',
                      hintText: 'Via, civico o riferimento',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('TIPO', style: TacType.label(size: 8)),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: [
                      for (final category in IncidentCategory.values)
                        _SelectChip(
                          label: category.label,
                          icon: category.icon,
                          active: _category == category,
                          onTap: () => setState(() => _category = category),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text('PRIORITÀ', style: TacType.label(size: 8)),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      for (final priority in IncidentPriority.values) ...[
                        Expanded(
                          child: _PriorityChip(
                            priority: priority,
                            active: _priority == priority,
                            onTap: () => setState(() => _priority = priority),
                          ),
                        ),
                        if (priority != IncidentPriority.values.last)
                          const SizedBox(width: 5),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _summary,
                    maxLines: 2,
                    maxLength: 1000,
                    style: TacType.body(size: 13),
                    decoration: const InputDecoration(
                      labelText: 'Dettagli per le unità',
                      hintText: 'Persone coinvolte, accessi, rischi…',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 4),
                  SwitchListTile.adaptive(
                    value: _useLocation && hasLocation,
                    onChanged: hasLocation
                        ? (value) => setState(() => _useLocation = value)
                        : null,
                    contentPadding: EdgeInsets.zero,
                    activeTrackColor: TacColors.primary,
                    title: Text(
                      hasLocation
                          ? 'Usa la posizione attuale'
                          : 'Posizione non disponibile',
                      style: TacType.body(size: 12, weight: FontWeight.w500),
                    ),
                    subtitle: hasLocation
                        ? Text(
                            'Attivala solo se la chiamata è qui.',
                            style: TacType.mono(
                              size: 7,
                              color: TacColors.muted,
                            ),
                          )
                        : null,
                  ),
                ],
              ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(18, 10, 18, 12 + safeBottom),
              decoration: const BoxDecoration(
                color: TacColors.surface,
                border: Border(top: BorderSide(color: TacColors.line)),
              ),
              child: GestureDetector(
                onTap: _submit,
                child: Container(
                  height: 50,
                  decoration: BoxDecoration(
                    color: TacColors.action.withValues(
                      alpha: _sending ? 0.5 : 1,
                    ),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_sending)
                        const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      else
                        const Icon(
                          Icons.add_alert_rounded,
                          size: 18,
                          color: Colors.white,
                        ),
                      const SizedBox(width: 7),
                      Text(
                        _sending ? 'APERTURA…' : 'APRI CHIAMATA',
                        style: TacType.mono(
                          size: 9,
                          weight: FontWeight.w700,
                          color: Colors.white,
                          letterSpacing: 0.7,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SelectChip extends StatelessWidget {
  const _SelectChip({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
        decoration: BoxDecoration(
          color: active ? TacColors.secondaryContainer : TacColors.surface2,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: active ? TacColors.action : TacColors.line,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: active ? TacColors.action : TacColors.muted,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TacType.mono(
                size: 7,
                weight: FontWeight.w700,
                color: active ? TacColors.onSecondaryContainer : TacColors.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PriorityChip extends StatelessWidget {
  const _PriorityChip({
    required this.priority,
    required this.active,
    required this.onTap,
  });

  final IncidentPriority priority;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active
              ? priority.color.withValues(alpha: 0.12)
              : TacColors.surface2,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active ? priority.color : TacColors.line,
          ),
        ),
        child: Text(
          priority.code,
          style: TacType.mono(
            size: 9,
            weight: FontWeight.w700,
            color: active ? priority.color : TacColors.muted,
          ),
        ),
      ),
    );
  }
}

class _IncidentSheet extends StatefulWidget {
  const _IncidentSheet({required this.incidentId, this.readOnly = false});

  final String incidentId;
  final bool readOnly;

  @override
  State<_IncidentSheet> createState() => _IncidentSheetState();
}

class _IncidentSheetState extends State<_IncidentSheet> {
  final TextEditingController _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _sendNote(RadioController controller) async {
    final text = _note.text.trim();
    if (text.isEmpty) {
      return;
    }
    final sent = await controller.addIncidentNote(widget.incidentId, text);
    if (sent) {
      _note.clear();
    }
  }

  Future<void> _sendCoordinates(RadioController controller) async {
    final incident = controller.findIncident(widget.incidentId);
    if (incident == null) {
      return;
    }
    final count = await controller.sendIncidentCoordinates(incident);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          count > 0
              ? 'Coordinate inviate a $count unità.'
              : 'Nessuna unità ha ricevuto le coordinate.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final incident = controller.findIncident(widget.incidentId);
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final desiredHeight = screenHeight * 0.86;
    final maxHeight = screenHeight - bottom - 12;
    final sheetHeight = desiredHeight > maxHeight
        ? maxHeight
        : desiredHeight;
    if (incident == null) {
      return const SafeArea(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Chiamata non disponibile.'),
        ),
      );
    }
    final assigned = controller.members
        .where((member) => incident.assignedDeviceIds.contains(member.deviceId))
        .toList();
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SizedBox(
        height: sheetHeight,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: incident.priority.color,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          incident.priority.code,
                          style: TacType.mono(
                            size: 8,
                            weight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        incident.id,
                        style: TacType.mono(
                          size: 8,
                          weight: FontWeight.w700,
                          color: TacColors.muted,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: incident.status.color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          incident.status.label,
                          style: TacType.mono(
                            size: 7,
                            weight: FontWeight.w700,
                            color: incident.status.color,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                  Text(
                    incident.title,
                    style: TacType.display(size: 22),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${incident.category.label} · ${incident.location} · '
                    'APERTA ${formatClock(incident.createdAt)}',
                    style: TacType.mono(
                      size: 7,
                      color: TacColors.muted,
                    ),
                  ),
                  if (incident.summary?.isNotEmpty == true) ...[
                    const SizedBox(height: 10),
                    Text(
                      incident.summary!,
                      style: TacType.body(
                        size: 12,
                        color: TacColors.text,
                        height: 1.45,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Text(
                        'UNITÀ ASSEGNATE · ${assigned.length}',
                        style: TacType.label(size: 7.5),
                      ),
                      const Spacer(),
                      if (!widget.readOnly)
                        TextButton.icon(
                          onPressed: () => showModalBottomSheet<void>(
                            context: context,
                            isScrollControlled: true,
                            useSafeArea: true,
                            backgroundColor: TacColors.surface,
                            builder: (_) => _AssignSheet(
                              incidentId: incident.id,
                            ),
                          ),
                          icon: const Icon(Icons.group_add_rounded, size: 15),
                          label: Text(
                            'GESTISCI',
                            style: TacType.mono(
                              size: 7,
                              weight: FontWeight.w700,
                              color: TacColors.primary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (assigned.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: TacColors.surface2,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: TacColors.line),
                      ),
                      child: Text(
                        'Nessuna unità assegnata. Apri GESTISCI per inviare la chiamata.',
                        style: TacType.body(size: 10.5, color: TacColors.muted),
                      ),
                    )
                  else
                    for (final member in assigned)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: TacColors.surface2,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: TacColors.line),
                          ),
                          child: Row(
                            children: [
                              MemberAvatar(member: member, size: 30),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      member.callsign,
                                      style: TacType.display(size: 12.5),
                                    ),
                                    Text(
                                      '${member.status.code} · '
                                      '${member.online ? member.status.label : 'OFFLINE'}',
                                      style: TacType.mono(
                                        size: 6.5,
                                        color: member.online
                                            ? member.status.color
                                            : TacColors.dim,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              _RowIcon(
                                icon: Icons.forum_rounded,
                                onTap: () => _openDirect(context, member.deviceId),
                              ),
                              const SizedBox(width: 4),
                              _RowIcon(
                                icon: Icons.mic_rounded,
                                color: TacColors.action,
                                onTap: () => _openDirect(context, member.deviceId),
                              ),
                            ],
                          ),
                        ),
                      ),
                  if (!widget.readOnly) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (final priority in IncidentPriority.values) ...[
                          Expanded(
                            child: _PriorityChip(
                              priority: priority,
                              active: incident.priority == priority,
                              onTap: () => controller.setIncidentPriority(
                                incident.id,
                                priority,
                              ),
                            ),
                          ),
                          if (priority != IncidentPriority.values.last)
                            const SizedBox(width: 4),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        for (final status in IncidentStatus.values)
                          _SelectChip(
                            label: status.label,
                            icon: Icons.circle,
                            active: incident.status == status,
                            onTap: () => controller.changeIncidentStatus(
                              incident.id,
                              status,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (incident.point != null)
                      _ActionButton(
                        icon: Icons.send_rounded,
                        label: 'INVIA COORDINATE ALLE UNITÀ',
                        onTap: () => _sendCoordinates(controller),
                      ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Text(
                        'CRONOLOGIA · ${incident.notes.length}',
                        style: TacType.label(size: 7.5),
                      ),
                      const Spacer(),
                      Text(
                        'CREATA DA ${incident.createdByCallsign}',
                        style: TacType.mono(
                          size: 6,
                          color: TacColors.dim,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (incident.notes.isEmpty)
                    Text(
                      'Nessuna nota. Aggiungi aggiornamenti per le unità.',
                      style: TacType.body(size: 10.5, color: TacColors.muted),
                    )
                  else
                    for (final note in incident.notes.reversed) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 5,
                            height: 5,
                            margin: const EdgeInsets.only(top: 5),
                            decoration: const BoxDecoration(
                              color: TacColors.action,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  note.text,
                                  style: TacType.body(size: 11.5),
                                ),
                                Text(
                                  '${note.authorCallsign} · '
                                  '${formatClock(note.at)}',
                                  style: TacType.mono(
                                    size: 6,
                                    color: TacColors.dim,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                    ],
                ],
              ),
            ),
            if (!widget.readOnly)
              Container(
                padding: EdgeInsets.fromLTRB(18, 8, 18, 12 + safeBottom),
                decoration: const BoxDecoration(
                  color: TacColors.surface,
                  border: Border(top: BorderSide(color: TacColors.line)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _note,
                        maxLines: 1,
                        maxLength: 500,
                        style: TacType.body(size: 12.5),
                        onSubmitted: (_) => _sendNote(controller),
                        decoration: const InputDecoration(
                          hintText: 'Aggiungi nota alla cronologia…',
                          isDense: true,
                          counterText: '',
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    _RowIcon(
                      icon: Icons.send_rounded,
                      color: TacColors.action,
                      onTap: () => _sendNote(controller),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AssignSheet extends StatefulWidget {
  const _AssignSheet({required this.incidentId});

  final String incidentId;

  @override
  State<_AssignSheet> createState() => _AssignSheetState();
}

class _AssignSheetState extends State<_AssignSheet> {
  final Set<String> _selected = <String>{};
  bool _initialized = false;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final incident = controller.findIncident(widget.incidentId);
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    if (!_initialized && incident != null) {
      _selected.addAll(incident.assignedDeviceIds);
      _initialized = true;
    }
    final units = controller.allMembers
        .where((member) => member.deviceId != controller.myId)
        .toList()
      ..sort((a, b) {
        if (a.online != b.online) return a.online ? -1 : 1;
        return a.callsign.compareTo(b.callsign);
      });
    return SizedBox(
      height: 560,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ASSEGNA UNITÀ',
                        style: TacType.mono(
                          size: 8,
                          weight: FontWeight.w700,
                          color: TacColors.action,
                          letterSpacing: 1.2,
                        ),
                      ),
                      Text(
                        incident == null ? 'Chiamata' : incident.id,
                        style: TacType.display(size: 20),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
          ),
          Expanded(
            child: units.isEmpty
                ? const Center(
                    child: Text(
                      'Nessuna unità disponibile.',
                      style: TextStyle(color: TacColors.muted),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    itemCount: units.length,
                    itemBuilder: (context, index) {
                      final member = units[index];
                      final checked = _selected.contains(member.deviceId);
                      return GestureDetector(
                        onTap: () => setState(() {
                          if (checked) {
                            _selected.remove(member.deviceId);
                          } else {
                            _selected.add(member.deviceId);
                          }
                        }),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: checked
                                ? TacColors.secondaryContainer
                                : TacColors.surface2,
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: checked
                                  ? TacColors.action
                                  : TacColors.line,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                checked
                                    ? Icons.check_circle_rounded
                                    : Icons.circle_outlined,
                                size: 18,
                                color: checked
                                    ? TacColors.action
                                    : TacColors.dim,
                              ),
                              const SizedBox(width: 8),
                              MemberAvatar(member: member, size: 30),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      member.callsign,
                                      style: TacType.display(size: 13),
                                    ),
                                    Text(
                                      member.online
                                          ? '${member.status.code} · ${member.status.label}'
                                          : 'OFFLINE',
                                      style: TacType.mono(
                                        size: 6.5,
                                        color: member.online
                                            ? member.status.color
                                            : TacColors.dim,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(18, 12, 18, 18 + safeBottom),
            child: GestureDetector(
              onTap: () async {
                final navigator = Navigator.of(context);
                final sent = await controller.assignIncident(
                  widget.incidentId,
                  _selected.toList(),
                );
                if (sent && navigator.mounted) {
                  navigator.pop();
                }
              },
              child: Container(
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: TacColors.action,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Text(
                  'SALVA ASSEGNAZIONE · ${_selected.length}',
                  style: TacType.mono(
                    size: 8.5,
                    weight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactsSheet extends StatelessWidget {
  const _ContactsSheet({required this.controller});

  final RadioController controller;

  @override
  Widget build(BuildContext context) {
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final members = controller.allMembers
        .where((member) => member.deviceId != controller.myId)
        .toList()
      ..sort((a, b) {
        if (a.online != b.online) return a.online ? -1 : 1;
        return a.callsign.compareTo(b.callsign);
      });
    return SizedBox(
      height: 600,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'RUBRICA OPERATORI',
                        style: TacType.mono(
                          size: 8,
                          weight: FontWeight.w700,
                          color: TacColors.action,
                          letterSpacing: 1.2,
                        ),
                      ),
                      Text('Contatti', style: TacType.display(size: 22)),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: EdgeInsets.fromLTRB(18, 4, 18, 18 + safeBottom),
              itemCount: members.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (context, index) {
                final member = members[index];
                return GestureDetector(
                  onTap: () {
                    final navigator = Navigator.of(context);
                    navigator.pop();
                    navigator.push(
                      MaterialPageRoute<void>(
                        builder: (_) => DirectChatScreen(
                          peerId: member.deviceId,
                        ),
                      ),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: TacColors.surface2,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: TacColors.line),
                    ),
                    child: Row(
                      children: [
                        MemberAvatar(member: member, size: 34),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                member.callsign,
                                style: TacType.display(size: 13.5),
                              ),
                              Text(
                                '${member.roleLabel} · '
                                '${member.online ? member.status.label : 'OFFLINE'}',
                                style: TacType.mono(
                                  size: 6.5,
                                  color: member.online
                                      ? member.status.color
                                      : TacColors.dim,
                                ),
                              ),
                            ],
                          ),
                        ),
                        StatusPill(status: member.status),
                        const SizedBox(width: 5),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 17,
                          color: TacColors.muted,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
