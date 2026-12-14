import 'dart:async';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../models/member.dart';
import '../models/sos_event.dart';
import '../services/tile_cache.dart';
import '../state/radio_controller.dart';
import '../widgets/channel_selector.dart';
import '../widgets/connection_badge.dart';
import '../widgets/member_sheet.dart';
import '../widgets/tactical_button.dart';
import 'direct_chat_screen.dart';
import 'notification_center_screen.dart';
import 'sos_screen.dart';

class _MapStyle {
  const _MapStyle(this.label, this.url, this.subdomains);
  final String label;
  final String url;
  final List<String> subdomains;
}

const Map<String, _MapStyle> _mapStyles = {
  'dark': _MapStyle(
    'SCURA',
    'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}.png',
    ['a', 'b', 'c', 'd'],
  ),
  'satellite': _MapStyle(
    'SAT',
    'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
    [],
  ),
  'topo': _MapStyle(
    'TOPO',
    'https://{s}.tile.opentopomap.org/{z}/{x}/{y}.png',
    ['a', 'b', 'c'],
  ),
};

enum PoiKind {
  point('PUNTO', Icons.place_rounded, TacColors.primary),
  danger('PERICOLO', Icons.warning_amber_rounded, TacColors.red),
  rally('RACCOLTA', Icons.groups_rounded, TacColors.amber),
  vehicle('VEICOLO', Icons.directions_car_filled_rounded, TacColors.blue);

  const PoiKind(this.label, this.icon, this.color);
  final String label;
  final IconData icon;
  final Color color;
}

class _Poi {
  const _Poi({
    required this.id,
    required this.point,
    required this.kind,
    required this.index,
  });
  final String id;
  final LatLng point;
  final PoiKind kind;
  final int index;

  String get label => '${kind.label} $index';
}

class ControlCenterScreen extends StatefulWidget {
  const ControlCenterScreen({
    super.key,
    required this.onOpenChat,
    required this.onOpenOperators,
    required this.onOpenTools,
  });

  final VoidCallback onOpenChat;
  final VoidCallback onOpenOperators;
  final VoidCallback onOpenTools;

  @override
  State<ControlCenterScreen> createState() => _ControlCenterScreenState();
}

class _ControlCenterScreenState extends State<ControlCenterScreen> {
  final MapController _map = MapController();
  late final Future<Directory> _cacheStore = _openCache();
  TacticalTileProvider? _tileProvider;
  String? _signature;
  bool _initialized = false;
  bool _follow = true;
  LatLng? _lastOwn;
  String? _selectedId;
  bool _drawing = false;
  PoiKind _poiKind = PoiKind.point;
  final List<_Poi> _pois = [];
  int _poiSeq = 0;

  static Future<Directory> _openCache() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory('${support.path}/map_tiles_v3');
    await directory.create(recursive: true);
    return directory;
  }

  TacticalTileProvider _providerFor(Directory dir, bool offline) {
    final signature = '${dir.path}|$offline';
    if (_tileProvider == null || _signature != signature) {
      _tileProvider?.dispose();
      _tileProvider = TacticalTileProvider(
        cacheDirectory: dir,
        offline: offline,
      );
      _signature = signature;
    }
    return _tileProvider!;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) {
      return;
    }
    _initialized = true;
    final controller = context.read<RadioController>();
    final own = controller.ownLocation;
    if (own != null) {
      _lastOwn = own;
    }
  }

  @override
  void dispose() {
    _tileProvider?.dispose();
    _map.dispose();
    super.dispose();
  }

  void _centerOn(LatLng? point, {double zoom = 15}) {
    if (point == null) {
      return;
    }
    setState(() => _follow = true);
    _map.move(point, zoom);
  }

  void _syncFollow(LatLng? own) {
    if (own == null || !_follow || own == _lastOwn) {
      return;
    }
    _lastOwn = own;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _map.move(own, 15);
      }
    });
  }

  void _toggleDrawing() {
    setState(() {
      _drawing = !_drawing;
      _selectedId = null;
    });
    if (_drawing) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Tocca la mappa per segnare un ${_poiKind.label.toLowerCase()}.',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _addPoi(LatLng point) {
    _poiSeq += 1;
    final poi = _Poi(
      id: 'poi$_poiSeq',
      point: point,
      kind: _poiKind,
      index: _poiSeq,
    );
    setState(() => _pois.add(poi));
    HapticFeedback.selectionClick();
  }

  Future<void> _sharePoi(_Poi poi) async {
    final controller = context.read<RadioController>();
    final sent = await controller.sendChatMessage(
      '${poi.kind.label} ${poi.index} · ${poi.point.latitude.toStringAsFixed(5)}, '
      '${poi.point.longitude.toStringAsFixed(5)}\n'
      'https://maps.google.com/?q=${poi.point.latitude},${poi.point.longitude}',
    );
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          sent ? '${poi.label} inviato in chat.' : 'Invio non riuscito.',
        ),
      ),
    );
  }

  void _cycleStyle(RadioController controller) {
    final keys = _mapStyles.keys.toList();
    final index = keys.indexOf(controller.mapStyle);
    final next = keys[(index + 1) % keys.length];
    unawaited(controller.setMapStyle(next));
  }

  Future<void> _openNotifications() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NotificationCenterScreen(
          onOpenChannel: (_) => widget.onOpenChat(),
          onOpenMap: () {},
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final members = controller.members
        .where((member) => member.location != null)
        .toList(growable: false);
    final own = controller.ownLocation;
    final sos = controller.activeSos;
    final selected = _selectedId == null
        ? null
        : controller.members.firstWhereOrNull(
            (member) => member.deviceId == _selectedId,
          );
    final style = _mapStyles[controller.mapStyle] ?? _mapStyles['dark']!;
    _syncFollow(own);

    return Stack(
      children: [
        Positioned.fill(
          child: FutureBuilder<Directory>(
            future: _cacheStore,
            builder: (context, snapshot) {
              final dir = snapshot.data;
              final provider = dir == null
                  ? null
                  : _providerFor(dir, controller.offlineMaps);
              return FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter:
                      own ??
                      members.firstOrNull?.location ??
                      const LatLng(42.5, 12.5),
                  initialZoom: own == null ? 6 : 15,
                  minZoom: 3,
                  maxZoom: 19,
                  backgroundColor: TacColors.bgDeep,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                  ),
                  onTap: (_, point) {
                    if (_drawing) {
                      _addPoi(point);
                      return;
                    }
                    if (_selectedId != null) {
                      setState(() => _selectedId = null);
                    }
                  },
                ),
                children: [
                  if (provider != null)
                    TileLayer(
                      key: ValueKey('${style.label}_${controller.offlineMaps}'),
                      urlTemplate: style.url,
                      subdomains: style.subdomains,
                      userAgentPackageName: 'com.tacticalradio.tactical_radio',
                      tileProvider: provider,
                    )
                  else
                    const ColoredBox(color: TacColors.bgDeep),
                  if (own != null)
                    CircleLayer(
                      circles: [
                        CircleMarker(
                          point: own,
                          radius: 60,
                          useRadiusInMeter: true,
                          color: TacColors.primary.withValues(alpha: 0.06),
                          borderColor: TacColors.primary.withValues(alpha: 0.3),
                          borderStrokeWidth: 1,
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      if (own != null)
                        Marker(
                          point: own,
                          width: 54,
                          height: 54,
                          child: const _SelfMarker(),
                        ),
                      ...members
                          .where((member) => member.deviceId != controller.myId)
                          .map(
                            (member) => Marker(
                              point: member.location!,
                              width: 96,
                              height: 70,
                              child: _MemberMarker(
                                member: member,
                                selected: member.deviceId == _selectedId,
                                onTap: () => setState(() {
                                  _selectedId = member.deviceId;
                                  _drawing = false;
                                }),
                              ),
                            ),
                          ),
                      ..._pois.map(
                        (poi) => Marker(
                          point: poi.point,
                          width: 96,
                          height: 64,
                          child: _PoiMarker(
                            poi: poi,
                            onTap: () => _sharePoi(poi),
                            onLongPress: () => setState(
                              () => _pois.removeWhere((p) => p.id == poi.id),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: _Header(
              controller: controller,
              onNotifications: _openNotifications,
              onOpenOperators: widget.onOpenOperators,
              onOpenTools: widget.onOpenTools,
            ),
          ),
        ),
        Positioned(
          top: 126,
          right: 12,
          child: _MapRail(
            drawing: _drawing,
            following: _follow,
            style: style.label,
            onSelect: () => setState(() => _drawing = false),
            onDraw: _toggleDrawing,
            onLocate: () => _centerOn(own ?? members.firstOrNull?.location),
            onLayers: () => _cycleStyle(controller),
          ),
        ),
        if (_drawing)
          Positioned(
            left: 12,
            right: 68,
            bottom: 104,
            child: _DrawPalette(
              selected: _poiKind,
              onSelected: (kind) => setState(() => _poiKind = kind),
              onDone: () => setState(() => _drawing = false),
            ),
          ),
        if (!_drawing && selected != null)
          Positioned(
            left: 12,
            right: 68,
            bottom: 104,
            child: _OperatorCard(
              member: selected,
              controller: controller,
              onClose: () => setState(() => _selectedId = null),
              onChat: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DirectChatScreen(peerId: selected.deviceId),
                ),
              ),
              onInfo: () => showMemberSheet(context, controller, selected),
              onCenter: () => _centerOn(selected.location),
            ),
          ),
        if (!_drawing && selected == null && sos == null)
          Positioned(
            left: 12,
            right: 68,
            bottom: 104,
            child: _HintCard(
              positioned: members.length,
              total: controller.members.length,
              onOpenOperators: widget.onOpenOperators,
              onDraw: _toggleDrawing,
            ),
          ),
        if (sos != null)
          Positioned(
            left: 12,
            right: 68,
            bottom: 104,
            child: _SosCard(
              event: sos,
              controller: controller,
              onOpenMap: () {},
            ),
          ),
        Positioned(
          left: 12,
          right: 12,
          bottom: 14,
          child: _PttBar(controller: controller),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.controller,
    required this.onNotifications,
    required this.onOpenOperators,
    required this.onOpenTools,
  });

  final RadioController controller;
  final VoidCallback onNotifications;
  final VoidCallback onOpenOperators;
  final VoidCallback onOpenTools;

  @override
  Widget build(BuildContext context) {
    final active = controller.activeChannel;
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          decoration: BoxDecoration(
            color: TacColors.surface.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: TacColors.line),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1417211C),
                blurRadius: 20,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: TacColors.secondaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.map_rounded,
                  color: TacColors.action,
                  size: 21,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CENTRO DI CONTROLLO',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TacType.mono(
                        size: 8,
                        weight: FontWeight.w700,
                        color: TacColors.dim,
                        letterSpacing: 1.4,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            active?.name ?? 'Nessun canale',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TacType.display(size: 19),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          active != null && controller.hasChannelKey(active.id)
                              ? Icons.lock_rounded
                              : Icons.lock_open_rounded,
                          size: 13,
                          color: TacColors.muted,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Operatori',
                onPressed: onOpenOperators,
                icon: const Icon(Icons.groups_2_outlined),
                color: TacColors.text,
              ),
              IconButton(
                tooltip: 'Centro notifiche',
                onPressed: onNotifications,
                icon: Badge(
                  isLabelVisible: controller.unreadNotices > 0,
                  backgroundColor: TacColors.action,
                  label: Text('${controller.unreadNotices}'),
                  child: const Icon(Icons.notifications_none_rounded),
                ),
              ),
              IconButton(
                tooltip: 'Strumenti',
                onPressed: onOpenTools,
                icon: const Icon(Icons.tune_rounded),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: controller.channels.isEmpty
                    ? null
                    : () => showChannelPicker(context, controller),
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: TacColors.surface.withValues(alpha: 0.95),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: TacColors.line),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.graphic_eq_rounded,
                        size: 15,
                        color: controller.channelColor(active?.id),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '${active?.name ?? '—'} · ${active?.frequency ?? '---.---'}'
                          ' · ${controller.members.length} OP',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TacType.mono(
                            size: 7.5,
                            weight: FontWeight.w600,
                            color: TacColors.text,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                      const Spacer(),
                      const Icon(
                        Icons.expand_more_rounded,
                        size: 16,
                        color: TacColors.muted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                color: TacColors.surface.withValues(alpha: 0.95),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: TacColors.line),
              ),
              child: ConnectionBadge(
                state: controller.relayState,
                authenticated: controller.authenticated,
                compact: true,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _MapRail extends StatelessWidget {
  const _MapRail({
    required this.drawing,
    required this.following,
    required this.style,
    required this.onSelect,
    required this.onDraw,
    required this.onLocate,
    required this.onLayers,
  });

  final bool drawing;
  final bool following;
  final String style;
  final VoidCallback onSelect;
  final VoidCallback onDraw;
  final VoidCallback onLocate;
  final VoidCallback onLayers;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _RailButton(
          icon: Icons.near_me_outlined,
          active: !drawing,
          onTap: onSelect,
          tooltip: 'Seleziona',
        ),
        const SizedBox(height: 6),
        _RailButton(
          icon: Icons.edit_rounded,
          active: drawing,
          onTap: onDraw,
          tooltip: 'Disegna punto',
        ),
        const SizedBox(height: 6),
        _RailButton(
          icon: Icons.layers_outlined,
          onTap: onLayers,
          tooltip: 'Mappa: $style',
        ),
        const SizedBox(height: 6),
        _RailButton(
          icon: following
              ? Icons.gps_fixed_rounded
              : Icons.gps_not_fixed_rounded,
          active: following,
          onTap: onLocate,
          tooltip: 'Centra su di me',
        ),
      ],
    );
  }
}

class _RailButton extends StatelessWidget {
  const _RailButton({
    required this.icon,
    required this.onTap,
    required this.tooltip,
    this.active = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? TacColors.text : TacColors.surface,
        borderRadius: BorderRadius.circular(12),
        elevation: 2,
        shadowColor: const Color(0x2217211C),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(
              icon,
              size: 19,
              color: active ? TacColors.bg : TacColors.text,
            ),
          ),
        ),
      ),
    );
  }
}

class _SelfMarker extends StatelessWidget {
  const _SelfMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: TacColors.text,
        shape: BoxShape.circle,
        border: Border.all(color: TacColors.surface, width: 3),
        boxShadow: const [
          BoxShadow(color: Color(0x3317211C), blurRadius: 12, spreadRadius: 2),
        ],
      ),
      child: const Icon(
        Icons.navigation_rounded,
        color: TacColors.surface,
        size: 20,
      ),
    );
  }
}

class _MemberMarker extends StatelessWidget {
  const _MemberMarker({
    required this.member,
    required this.selected,
    required this.onTap,
  });

  final Member member;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = member.status.color;
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: selected ? 40 : 34,
            height: selected ? 40 : 34,
            decoration: BoxDecoration(
              color: TacColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected ? TacColors.text : color,
                width: selected ? 2 : 1.5,
              ),
              boxShadow: const [
                BoxShadow(color: Color(0x3317211C), blurRadius: 10),
              ],
            ),
            alignment: Alignment.center,
            child: Text(
              initials(member.callsign),
              style: TacType.mono(
                size: 8.5,
                weight: FontWeight.w700,
                color: TacColors.text,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
            decoration: BoxDecoration(
              color: selected ? TacColors.text : TacColors.surface,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(
              member.callsign,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TacType.mono(
                size: 6.5,
                weight: FontWeight.w700,
                color: selected ? TacColors.bg : TacColors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PoiMarker extends StatelessWidget {
  const _PoiMarker({
    required this.poi,
    required this.onTap,
    required this.onLongPress,
  });

  final _Poi poi;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: poi.kind.color,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(15),
                topRight: Radius.circular(15),
                bottomRight: Radius.circular(15),
                bottomLeft: Radius.circular(3),
              ),
              border: Border.all(color: TacColors.surface, width: 2),
              boxShadow: const [
                BoxShadow(color: Color(0x3317211C), blurRadius: 8),
              ],
            ),
            child: Icon(poi.kind.icon, size: 15, color: Colors.white),
          ),
          const SizedBox(height: 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: TacColors.surface,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: TacColors.line),
            ),
            child: Text(
              poi.label,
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

class _DrawPalette extends StatelessWidget {
  const _DrawPalette({
    required this.selected,
    required this.onSelected,
    required this.onDone,
  });

  final PoiKind selected;
  final ValueChanged<PoiKind> onSelected;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                'SEGNA SULLA MAPPA',
                style: TacType.mono(
                  size: 7.5,
                  weight: FontWeight.w700,
                  color: TacColors.dim,
                  letterSpacing: 1.1,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: onDone,
                child: Text(
                  'FINE',
                  style: TacType.mono(
                    size: 8,
                    weight: FontWeight.w700,
                    color: TacColors.action,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final kind in PoiKind.values) ...[
                  GestureDetector(
                    onTap: () => onSelected(kind),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: kind == selected
                            ? kind.color.withValues(alpha: 0.14)
                            : TacColors.surface2,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: kind == selected ? kind.color : TacColors.line,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(kind.icon, size: 14, color: kind.color),
                          const SizedBox(width: 5),
                          Text(
                            kind.label,
                            style: TacType.mono(
                              size: 7,
                              weight: FontWeight.w700,
                              color: TacColors.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Tocca la mappa per posizionare. Tocca un punto per inviarlo in chat, '
            'tienilo premuto per eliminarlo.',
            style: TacType.body(size: 10.5, color: TacColors.muted),
          ),
        ],
      ),
    );
  }
}

class _OperatorCard extends StatelessWidget {
  const _OperatorCard({
    required this.member,
    required this.controller,
    required this.onClose,
    required this.onChat,
    required this.onInfo,
    required this.onCenter,
  });

  final Member member;
  final RadioController controller;
  final VoidCallback onClose;
  final VoidCallback onChat;
  final VoidCallback onInfo;
  final VoidCallback onCenter;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: _cardDecoration(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: member.status.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Text(
                  initials(member.callsign),
                  style: TacType.mono(
                    size: 10,
                    weight: FontWeight.w700,
                    color: member.status.color,
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member.callsign,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TacType.display(size: 16),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${member.status.code} · ${member.status.label} · '
                      '${formatDistance(controller.ownLocation, member.location)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TacType.mono(
                        size: 7.5,
                        color: member.status.color,
                      ),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: onCenter,
                child: const Icon(
                  Icons.my_location_rounded,
                  size: 18,
                  color: TacColors.muted,
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: onClose,
                child: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: TacColors.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              Expanded(
                child: _SmallAction(
                  label: 'DIRETTO',
                  icon: Icons.forum_rounded,
                  onTap: onChat,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _SmallAction(
                  label: 'DETTAGLI',
                  icon: Icons.person_outline_rounded,
                  onTap: onInfo,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SmallAction extends StatelessWidget {
  const _SmallAction({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 34,
        decoration: BoxDecoration(
          color: TacColors.surface2,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: TacColors.line),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 14, color: TacColors.text),
            const SizedBox(width: 5),
            Text(
              label,
              style: TacType.mono(
                size: 7.5,
                weight: FontWeight.w700,
                color: TacColors.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HintCard extends StatelessWidget {
  const _HintCard({
    required this.positioned,
    required this.total,
    required this.onOpenOperators,
    required this.onDraw,
  });

  final int positioned;
  final int total;
  final VoidCallback onOpenOperators;
  final VoidCallback onDraw;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$positioned operatori in mappa su $total online',
            style: TacType.display(size: 15),
          ),
          const SizedBox(height: 3),
          Text(
            'Tocca un operatore per i dettagli. Usa la penna per segnare un '
            'punto di interesse e condividerlo.',
            style: TacType.body(size: 10.5, color: TacColors.muted),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _SmallAction(
                  label: 'ROSTER',
                  icon: Icons.groups_2_outlined,
                  onTap: onOpenOperators,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _SmallAction(
                  label: 'DISEGNA',
                  icon: Icons.edit_rounded,
                  onTap: onDraw,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PttBar extends StatefulWidget {
  const _PttBar({required this.controller});
  final RadioController controller;

  @override
  State<_PttBar> createState() => _PttBarState();
}

class _PttBarState extends State<_PttBar> {
  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final transmitting = controller.isTransmitting;
    final busy = controller.isBusy;
    final open = controller.channelOpen;
    final hint = transmitting
        ? 'IN TRASMISSIONE'
        : busy
        ? 'RICEZIONE · ${controller.talkerCallsign ?? ''}'
        : open
        ? 'CANALE APERTO · TOCCA PER PARLARE'
        : 'TIENI PREMUTO PER PARLARE';
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: BoxDecoration(
        color: TacColors.surface.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: TacColors.line),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A17211C),
            blurRadius: 22,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'TAC · ${controller.activeChannel?.name ?? '—'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TacType.mono(
                    size: 9,
                    weight: FontWeight.w700,
                    color: TacColors.text,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  hint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TacType.mono(
                    size: 6.8,
                    color: transmitting
                        ? TacColors.action
                        : busy
                        ? TacColors.primary
                        : TacColors.dim,
                    letterSpacing: 0.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _PttButton(controller: controller),
        ],
      ),
    );
  }
}

class _PttButton extends StatelessWidget {
  const _PttButton({required this.controller});
  final RadioController controller;

  @override
  Widget build(BuildContext context) {
    final transmitting = controller.isTransmitting;
    final latched = controller.pttToggleMode;
    final enabled = controller.isConnected;

    final button = SizedBox(
      width: 54,
      height: 54,
      child: Material(
        color: transmitting ? TacColors.red : TacColors.action,
        shape: const CircleBorder(),
        elevation: transmitting ? 2 : 6,
        shadowColor: TacColors.action.withValues(alpha: 0.4),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: enabled && latched
              ? () => unawaited(controller.togglePtt())
              : null,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                transmitting
                    ? Icons.wifi_tethering_rounded
                    : Icons.mic_none_rounded,
                size: 19,
                color: Colors.white,
              ),
              const SizedBox(height: 1),
              Text(
                transmitting ? 'ON AIR' : 'PTT',
                style: TacType.mono(
                  size: 6.5,
                  weight: FontWeight.w700,
                  color: Colors.white,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (latched) {
      return Opacity(opacity: enabled ? 1 : 0.4, child: button);
    }
    return Listener(
      onPointerDown: enabled
          ? (_) {
              HapticFeedback.mediumImpact();
              unawaited(controller.beginPtt());
            }
          : null,
      onPointerUp: enabled ? (_) => unawaited(controller.endPtt()) : null,
      onPointerCancel: enabled ? (_) => unawaited(controller.endPtt()) : null,
      child: Opacity(opacity: enabled ? 1 : 0.4, child: button),
    );
  }
}

class _SosCard extends StatelessWidget {
  const _SosCard({
    required this.event,
    required this.controller,
    required this.onOpenMap,
  });

  final SosEvent event;
  final RadioController controller;
  final VoidCallback onOpenMap;

  @override
  Widget build(BuildContext context) {
    final mine = event.deviceId == controller.myId;
    final acknowledged =
        controller.myId != null &&
        event.acknowledgedBy.contains(controller.myId);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: _cardDecoration(borderColor: TacColors.red),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.sos_rounded, color: TacColors.red, size: 19),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'SOS · ${event.callsign}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TacType.display(size: 16, color: TacColors.red),
                ),
              ),
              Text(
                'ACK ${event.acknowledgedBy.length}',
                style: TacType.mono(size: 7, color: TacColors.muted),
              ),
            ],
          ),
          if (event.message != null && event.message!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              event.message!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TacType.body(size: 11, color: TacColors.text),
            ),
          ],
          const SizedBox(height: 8),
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
                label: 'Mappa',
                icon: Icons.map_outlined,
                compact: true,
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SosScreen(onOpenMap: onOpenMap),
                  ),
                ),
              ),
              if (!controller.sirenMuted)
                TacticalButton(
                  label: 'Silenzia',
                  icon: Icons.volume_off_outlined,
                  compact: true,
                  onPressed: controller.silenceSiren,
                ),
              if (mine || controller.canDispatch)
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
  }
}

BoxDecoration _cardDecoration({Color borderColor = TacColors.line}) {
  return BoxDecoration(
    color: TacColors.surface.withValues(alpha: 0.98),
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: borderColor),
    boxShadow: const [
      BoxShadow(color: Color(0x1A17211C), blurRadius: 22, offset: Offset(0, 8)),
    ],
  );
}
