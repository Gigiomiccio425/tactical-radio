import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cache/flutter_map_cache.dart';
import 'package:http_cache_file_store/http_cache_file_store.dart';
import 'package:latlong2/latlong.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../models/member.dart';
import '../services/relay_service.dart';
import '../state/radio_controller.dart';
import '../widgets/connection_badge.dart';
import '../widgets/member_avatar.dart';
import '../widgets/member_sheet.dart';
import '../widgets/status_pill.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key, required this.onOpenChat});

  final VoidCallback onOpenChat;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapController _map = MapController();
  late final Future<dynamic> _cacheStore = _openCache();
  LatLng _initialCenter = const LatLng(42.5, 12.5);
  double _initialZoom = 5.5;
  bool _initialized = false;
  bool _follow = true;
  LatLng? _lastOwn;
  String? _selectedId;

  static Future<dynamic> _openCache() async {
    final directory = await getTemporaryDirectory();
    return FileCacheStore('${directory.path}/map_tiles');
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
      _initialCenter = own;
      _initialZoom = 15;
      _lastOwn = own;
    } else {
      final located = controller.members
          .where((member) => member.location != null)
          .map((member) => member.location!)
          .firstOrNull;
      if (located != null) {
        _initialCenter = located;
        _initialZoom = 13;
      }
    }
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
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

  void _centerOn(LatLng? point) {
    if (point == null) {
      return;
    }
    setState(() => _follow = true);
    _map.move(point, 15);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final positioned = controller.members
        .where((member) => member.location != null)
        .toList(growable: false);
    final own = controller.ownLocation;
    final selected = _selectedId == null
        ? null
        : positioned.firstWhereOrNull((member) => member.deviceId == _selectedId);
    _syncFollow(own);

    return Stack(
      children: [
        Positioned.fill(
          child: FutureBuilder<dynamic>(
            future: _cacheStore,
            builder: (context, snapshot) {
              return FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: _initialCenter,
                  initialZoom: _initialZoom,
                  minZoom: 3,
                  maxZoom: 19,
                  backgroundColor: TacColors.bgDeep,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                  ),
                  onTap: (_, __) => setState(() => _selectedId = null),
                ),
                children: [
                  if (snapshot.hasData)
                    TileLayer(
                      urlTemplate:
                          'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}.png',
                      subdomains: const ['a', 'b', 'c', 'd'],
                      userAgentPackageName: 'com.tacticalradio.tactical_radio',
                      tileProvider: CachedTileProvider(
                        store: snapshot.data,
                        maxStale: const Duration(days: 14),
                      ),
                    )
                  else
                    const ColoredBox(color: TacColors.bgDeep),
                  if (own != null)
                    CircleLayer(
                      circles: [
                        CircleMarker(
                          point: own,
                          radius: 45,
                          useRadiusInMeter: true,
                          color: TacColors.primary.withValues(alpha: 0.05),
                          borderColor: TacColors.primary.withValues(alpha: 0.35),
                          borderStrokeWidth: 1,
                        ),
                      ],
                    ),
                  if (own != null)
                    PolylineLayer(
                      polylines: [
                        for (final member in positioned)
                          if (member.deviceId != controller.myId)
                            Polyline(
                              points: [own, member.location!],
                              color: TacColors.primary.withValues(alpha: 0.13),
                              strokeWidth: 1,
                            ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      if (own != null)
                        Marker(
                          point: own,
                          width: 56,
                          height: 56,
                          child: _OwnMarker(),
                        ),
                      ...positioned
                          .where((member) => member.deviceId != controller.myId)
                          .map(
                            (member) => Marker(
                              point: member.location!,
                              width: 92,
                              height: 64,
                              child: _MemberMarker(
                                member: member,
                                selected: member.deviceId == _selectedId,
                                onTap: () => setState(
                                  () => _selectedId = member.deviceId,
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
          top: 8,
          left: 10,
          right: 10,
          child: _MapHeader(
            online: positioned.where((member) => member.online).length,
            total: controller.members.length,
            state: controller.relayState,
            authenticated: controller.authenticated,
            onLocate: () => _centerOn(own ?? positioned.firstOrNull?.location),
          ),
        ),
        Positioned(
          top: 76,
          right: 10,
          child: Column(
            children: [
              _MapControl(
                icon: Icons.add_rounded,
                onTap: () => _map.move(
                  _map.camera.center,
                  (_map.camera.zoom + 1).clamp(3, 19),
                ),
              ),
              const SizedBox(height: 6),
              _MapControl(
                icon: Icons.remove_rounded,
                onTap: () => _map.move(
                  _map.camera.center,
                  (_map.camera.zoom - 1).clamp(3, 19),
                ),
              ),
              const SizedBox(height: 6),
              _MapControl(
                icon: Icons.my_location_rounded,
                active: _follow,
                onTap: () => _centerOn(own ?? positioned.firstOrNull?.location),
              ),
            ],
          ),
        ),
        if (positioned.isEmpty)
          Center(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 36),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: TacColors.surface.withValues(alpha: 0.95),
                border: Border.all(color: TacColors.line),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.location_off_outlined, color: TacColors.dim, size: 28),
                  const SizedBox(height: 8),
                  Text(
                    'NESSUNA POSIZIONE',
                    style: TacType.display(size: 19, letterSpacing: 1.4),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Attiva la condivisione posizione nelle impostazioni o attendi che la squadra invii un fix.',
                    textAlign: TextAlign.center,
                    style: TacType.body(size: 11.5, color: TacColors.muted),
                  ),
                ],
              ),
            ),
          ),
        if (selected != null)
          Positioned(
            left: 10,
            right: 76,
            bottom: 18,
            child: _SelectedMemberCard(
              member: selected,
              controller: controller,
              onClose: () => setState(() => _selectedId = null),
              onOpenChat: widget.onOpenChat,
            ),
          ),
        Positioned(
          left: 12,
          bottom: 2,
          child: Text(
            '© OpenStreetMap · CARTO',
            style: TacType.mono(
              size: 7,
              color: TacColors.text.withValues(alpha: 0.45),
            ),
          ),
        ),
      ],
    );
  }
}

class _MapHeader extends StatelessWidget {
  const _MapHeader({
    required this.online,
    required this.total,
    required this.state,
    required this.authenticated,
    required this.onLocate,
  });

  final int online;
  final int total;
  final RelayConnectionState state;
  final bool authenticated;
  final VoidCallback onLocate;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: TacColors.bg.withValues(alpha: 0.88),
        border: Border.all(color: TacColors.line),
      ),
      child: Row(
        children: [
          const Icon(Icons.map_outlined, color: TacColors.primary, size: 20),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'MAPPA OPERATIVA',
                  style: TacType.display(size: 19, letterSpacing: 1.7),
                ),
                const SizedBox(height: 2),
                Text(
                  '$online ONLINE · $total NODI · GRID LIVE',
                  style: TacType.mono(
                    size: 7.5,
                    color: TacColors.muted,
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ),
          ),
          ConnectionBadge(
            state: state,
            authenticated: authenticated,
            compact: true,
          ),
          IconButton(
            onPressed: onLocate,
            icon: const Icon(Icons.gps_fixed_rounded, size: 18),
            color: TacColors.primary,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            tooltip: 'Centra su di me',
          ),
        ],
      ),
    );
  }
}

class _MapControl extends StatelessWidget {
  const _MapControl({
    required this.icon,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: TacColors.surface.withValues(alpha: 0.94),
          border: Border.all(color: active ? TacColors.primaryDim : TacColors.line),
        ),
        child: Icon(
          icon,
          size: 19,
          color: active ? TacColors.primary : TacColors.muted,
        ),
      ),
    );
  }
}

class _OwnMarker extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: TacColors.primary.withValues(alpha: 0.12),
        border: Border.all(color: TacColors.primary, width: 1.3),
        boxShadow: [
          BoxShadow(
            color: TacColors.primary.withValues(alpha: 0.25),
            blurRadius: 14,
            spreadRadius: 3,
          ),
        ],
      ),
      child: const Icon(Icons.navigation_rounded, color: TacColors.primary, size: 20),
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
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: TacColors.bg.withValues(alpha: 0.85),
              border: Border.all(
                color: selected ? TacColors.primary : TacColors.lineHot,
                width: selected ? 1.6 : 1,
              ),
            ),
            child: MemberAvatar(member: member, size: 34),
          ),
          const SizedBox(height: 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: TacColors.bg.withValues(alpha: 0.85),
              border: Border.all(
                color: selected ? TacColors.primaryDim : TacColors.line,
              ),
            ),
            child: Text(
              member.callsign,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TacType.mono(
                size: 7,
                weight: FontWeight.w700,
                color: selected ? TacColors.primary : TacColors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SelectedMemberCard extends StatelessWidget {
  const _SelectedMemberCard({
    required this.member,
    required this.controller,
    required this.onClose,
    required this.onOpenChat,
  });

  final Member member;
  final RadioController controller;
  final VoidCallback onClose;
  final VoidCallback onOpenChat;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: TacColors.surface.withValues(alpha: 0.97),
        border: Border.all(color: TacColors.primaryDim),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          MemberAvatar(member: member, size: 40),
          const SizedBox(width: 10),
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
                        style: TacType.display(size: 18, letterSpacing: 0.8),
                      ),
                    ),
                    const SizedBox(width: 6),
                    StatusPill(status: member.status, compact: true),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '${formatDistance(controller.ownLocation, member.location)} · ${formatBearing(controller.ownLocation, member.location)} · ${relativeTime(member.lastSeenAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TacType.mono(size: 7.5, color: TacColors.muted),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => showMemberSheet(
              context,
              controller,
              member,
              onMessage: onOpenChat,
            ),
            icon: const Icon(Icons.info_outline_rounded, size: 18),
            color: TacColors.muted,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
          ),
          IconButton(
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded, size: 17),
            color: TacColors.dim,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 26, minHeight: 30),
          ),
        ],
      ),
    );
  }
}
