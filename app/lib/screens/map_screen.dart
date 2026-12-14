import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../core/channel_colors.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../models/member.dart';
import '../models/sos_event.dart';
import '../models/tactical_channel.dart';
import '../services/relay_service.dart';
import '../services/tile_cache.dart';
import '../state/radio_controller.dart';
import '../widgets/connection_badge.dart';
import '../widgets/member_avatar.dart';
import '../widgets/member_sheet.dart';
import '../widgets/status_pill.dart';
import '../widgets/tactical_button.dart';
import 'sos_screen.dart';

class _MapStyle {
  const _MapStyle({
    required this.label,
    required this.url,
    required this.subdomains,
    required this.attribution,
  });

  final String label;
  final String url;
  final List<String> subdomains;
  final String attribution;
}

const Map<String, _MapStyle> _mapStyles = <String, _MapStyle>{
  'dark': _MapStyle(
    label: 'DARK',
    url: 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}.png',
    subdomains: ['a', 'b', 'c', 'd'],
    attribution: '© OpenStreetMap · CARTO',
  ),
  'satellite': _MapStyle(
    label: 'SAT',
    url: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
    subdomains: [],
    attribution: '© Esri · Maxar · Earthstar Geographics',
  ),
  'topo': _MapStyle(
    label: 'TOPO',
    url: 'https://{s}.tile.opentopomap.org/{z}/{x}/{y}.png',
    subdomains: ['a', 'b', 'c'],
    attribution: '© OpenStreetMap · OpenTopoMap (CC-BY-SA)',
  ),
};

class MapScreen extends StatefulWidget {
  const MapScreen({super.key, required this.onOpenChat});

  final VoidCallback onOpenChat;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapController _map = MapController();
  late final Future<Directory> _cacheStore = _openCache();
  TacticalTileProvider? _tileProvider;
  String? _providerSignature;
  bool _downloading = false;
  LatLng _initialCenter = const LatLng(42.5, 12.5);
  double _initialZoom = 5.5;
  bool _initialized = false;
  bool _follow = true;
  LatLng? _lastOwn;
  String? _selectedId;
  bool _sosCard = false;

  @override
  void initState() {
    super.initState();
    _cacheStore.then((directory) {
      // Tiene pulita la cache temporanea delle versioni precedenti.
      unawaited(_purgeLegacyCache());
    });
  }

  static Future<Directory> _openCache() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory('${support.path}/map_tiles_v3');
    await directory.create(recursive: true);
    return directory;
  }

  static Future<void> _purgeLegacyCache() async {
    try {
      final temporary = await getTemporaryDirectory();
      final legacy = Directory('${temporary.path}/map_tiles');
      if (await legacy.exists()) {
        await legacy.delete(recursive: true);
      }
    } catch (error) {
      debugPrint('Pulizia cache mappa non riuscita: $error');
    }
  }

  TacticalTileProvider _providerFor(Directory directory, bool offline) {
    final signature = '${directory.path}|$offline';
    if (_tileProvider == null || _providerSignature != signature) {
      _tileProvider = TacticalTileProvider(
        cacheDirectory: directory,
        offline: offline,
      );
      _providerSignature = signature;
    }
    return _tileProvider!;
  }

  String _tileUrl(_MapStyle style, int z, int x, int y) {
    var url = style.url
        .replaceAll('{z}', '$z')
        .replaceAll('{x}', '$x')
        .replaceAll('{y}', '$y');
    if (style.subdomains.isNotEmpty) {
      url = url.replaceAll(
        '{s}',
        style.subdomains[(x + y) % style.subdomains.length],
      );
    }
    return url;
  }

  Future<void> _downloadArea(RadioController controller) async {
    final provider = _tileProvider;
    if (provider == null || _downloading) {
      return;
    }
    if (controller.offlineMaps) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Disattiva la modalità offline per scaricare nuove aree.',
          ),
        ),
      );
      return;
    }
    setState(() => _downloading = true);
    final style = _mapStyles[controller.mapStyle] ?? _mapStyles['dark']!;
    final zoom = _map.camera.zoom.round().clamp(3, 17);
    final bounds = _map.camera.visibleBounds;
    final count = 1 << zoom;
    final x1 = _xFor(bounds.west, count);
    final x2 = _xFor(bounds.east, count);
    final y1 = _yFor(bounds.north, count);
    final y2 = _yFor(bounds.south, count);
    final urls = <String>[];
    for (var y = y1; y <= y2 && urls.length < 160; y++) {
      for (var x = x1; x <= x2 && urls.length < 160; x++) {
        urls.add(_tileUrl(style, zoom, x, y));
      }
    }
    var saved = 0;
    // Sei richieste alla volta: l'area si salva in parallelo senza
    // martellare il tile server con 160 connessioni insieme.
    for (var i = 0; i < urls.length; i += 6) {
      final chunk = urls.skip(i).take(6);
      final results = await Future.wait(chunk.map(provider.prefetch));
      saved += results.where((ok) => ok).length;
    }
    if (!mounted) {
      return;
    }
    setState(() => _downloading = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved == 0
              ? 'Nessuna tessera salvata. Controlla la connessione.'
              : '$saved tessere salvate per l\'uso offline.',
        ),
      ),
    );
  }

  int _xFor(double longitude, int count) {
    final value = ((longitude + 180) / 360 * count).floor();
    return value.clamp(0, count - 1);
  }

  int _yFor(double latitude, int count) {
    final radians = latitude * math.pi / 180;
    final value =
        ((1 - math.log(math.tan(radians) + 1 / math.cos(radians)) / math.pi) /
                2 *
                count)
            .floor();
    return value.clamp(0, count - 1);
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

  void _cycleStyle(RadioController controller) {
    final keys = _mapStyles.keys.toList();
    final index = keys.indexOf(controller.mapStyle);
    unawaited(controller.setMapStyle(keys[(index + 1) % keys.length]));
  }

  void _centerOn(LatLng? point) {
    if (point == null) {
      return;
    }
    setState(() {
      _follow = true;
      _sosCard = false;
    });
    _map.move(point, 15);
  }

  Future<void> _openRoster(RadioController controller) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: TacColors.surface,
      builder: (sheetContext) => _RosterSheet(
        controller: controller,
        onMember: (member) {
          Navigator.of(sheetContext).pop();
          setState(() {
            _selectedId = member.deviceId;
            _sosCard = false;
          });
          if (member.location != null) {
            _centerOn(member.location);
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final positioned = controller.members
        .where((member) => member.location != null)
        .toList(growable: false);
    final own = controller.ownLocation;
    final sos = controller.activeSos;
    final sosPoint = sos?.point;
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
              final directory = snapshot.data;
              final provider = directory == null
                  ? null
                  : _providerFor(directory, controller.offlineMaps);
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
                  onTap: (_, __) => setState(() {
                    _selectedId = null;
                    _sosCard = false;
                  }),
                ),
                children: [
                  if (provider != null)
                    TileLayer(
                      key: ValueKey<String>(
                        '${style.label}_${controller.offlineMaps}',
                      ),
                      urlTemplate: style.url,
                      subdomains: style.subdomains,
                      userAgentPackageName: 'com.tacticalradio.tactical_radio',
                      tileProvider: provider,
                      errorImage: const AssetImage(
                        'assets/map/tile_offline.png',
                      ),
                    )
                  else
                    const ColoredBox(color: TacColors.bgDeep),
                  if (own != null || sosPoint != null)
                    CircleLayer(
                      circles: [
                        if (own != null)
                          CircleMarker(
                            point: own,
                            radius: 45,
                            useRadiusInMeter: true,
                            color: controller
                                .channelColor(controller.activeChannelId)
                                .withValues(alpha: 0.05),
                            borderColor: controller
                                .channelColor(controller.activeChannelId)
                                .withValues(alpha: 0.35),
                            borderStrokeWidth: 1,
                          ),
                        if (sosPoint != null) ...[
                          CircleMarker(
                            point: sosPoint,
                            radius: 220,
                            useRadiusInMeter: true,
                            color: TacColors.red.withValues(alpha: 0.10),
                            borderColor: TacColors.red.withValues(alpha: 0.45),
                            borderStrokeWidth: 1,
                          ),
                          CircleMarker(
                            point: sosPoint,
                            radius: 70,
                            useRadiusInMeter: true,
                            color: TacColors.red.withValues(alpha: 0.16),
                            borderColor: TacColors.red.withValues(alpha: 0.8),
                            borderStrokeWidth: 1.2,
                          ),
                        ],
                      ],
                    ),
                  if (own != null)
                    PolylineLayer(
                      polylines: [
                        for (final member in positioned)
                          if (member.deviceId != controller.myId)
                            Polyline(
                              points: [own, member.location!],
                              color: controller
                                  .colorForMember(member)
                                  .withValues(alpha: 0.18),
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
                          child: _OwnMarker(
                            color: controller.channelColor(
                              controller.activeChannelId,
                            ),
                          ),
                        ),
                      ...positioned
                          .where((member) => member.deviceId != controller.myId)
                          .map(
                            (member) => Marker(
                              point: member.location!,
                              width: 100,
                              height: 74,
                              child: _MemberMarker(
                                member: member,
                                color: controller.colorForMember(member),
                                selected: member.deviceId == _selectedId,
                                sos: sos?.deviceId == member.deviceId,
                                onTap: () => setState(() {
                                  _selectedId = member.deviceId;
                                  _sosCard = false;
                                }),
                              ),
                            ),
                          ),
                      if (sosPoint != null)
                        Marker(
                          point: sosPoint,
                          width: 128,
                          height: 96,
                          child: _SosMarker(
                            callsign: sos?.callsign ?? 'SOS',
                            onTap: () => setState(() {
                              _selectedId = null;
                              _sosCard = true;
                            }),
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
            total: controller.members.length,
            state: controller.relayState,
            authenticated: controller.authenticated,
            offline: controller.offlineMaps,
            onRoster: () => _openRoster(controller),
            onLocate: () => _centerOn(own ?? positioned.firstOrNull?.location),
          ),
        ),
        Positioned(
          top: 76,
          left: 10,
          right: 58,
          child: _TeamLegend(controller: controller),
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
              const SizedBox(height: 6),
              _MapControl(
                icon: Icons.layers_outlined,
                onTap: () => _cycleStyle(controller),
              ),
              const SizedBox(height: 6),
              _MapControl(
                icon: _downloading
                    ? Icons.hourglass_top_rounded
                    : Icons.download_for_offline_outlined,
                active: controller.offlineMaps,
                onTap: () => _downloadArea(controller),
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
                  const Icon(
                    Icons.location_off_outlined,
                    color: TacColors.dim,
                    size: 28,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'NESSUNA POSIZIONE',
                    style: TacType.display(size: 19, letterSpacing: 1.4),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Attiva la condivisione posizione o attendi che la squadra invii un fix. Il roster resta disponibile dall\'icona operatori.',
                    textAlign: TextAlign.center,
                    style: TacType.body(size: 11.5, color: TacColors.muted),
                  ),
                  const SizedBox(height: 10),
                  TacticalButton(
                    label: 'Condividi posizione',
                    icon: Icons.my_location_rounded,
                    compact: true,
                    onPressed: () => controller.setLocationSharing(true),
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
              onCenter: () => _centerOn(selected.location),
              onOpenChat: widget.onOpenChat,
            ),
          ),
        if (_sosCard && sos != null)
          Positioned(
            left: 10,
            right: 76,
            bottom: 18,
            child: _SosCard(
              event: sos,
              controller: controller,
              onClose: () => setState(() => _sosCard = false),
            ),
          ),
        Positioned(
          left: 12,
          bottom: 2,
          child: Text(
            '${style.attribution} · MAPPA ${style.label}',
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
    required this.total,
    required this.state,
    required this.authenticated,
    required this.offline,
    required this.onRoster,
    required this.onLocate,
  });

  final int total;
  final RelayConnectionState state;
  final bool authenticated;
  final bool offline;
  final VoidCallback onRoster;
  final VoidCallback onLocate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerHigh.withValues(alpha: 0.94),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Row(
          children: [
            Icon(Icons.map_rounded, color: scheme.primary, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'SITUAZIONE',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          '$total ONLINE · GRID LIVE',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      if (offline) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'OFFLINE',
                            style: TextStyle(
                              fontFamily: 'Roboto',
                              fontSize: 8,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 0.4,
                              color: scheme.onSecondaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ],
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
              tooltip: 'Roster operatori',
              onPressed: onRoster,
              icon: const Icon(Icons.groups_2_outlined, size: 19),
              color: scheme.onSurfaceVariant,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              visualDensity: VisualDensity.compact,
            ),
            IconButton(
              tooltip: 'Centra su di me',
              onPressed: onLocate,
              icon: const Icon(Icons.gps_fixed_rounded, size: 19),
              color: scheme.primary,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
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
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      onPressed: onTap,
      icon: Icon(icon, size: 20),
      style: IconButton.styleFrom(
        fixedSize: const Size(40, 40),
        minimumSize: const Size(40, 40),
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        backgroundColor: active
            ? scheme.primary
            : scheme.surfaceContainerHigh.withValues(alpha: 0.94),
        foregroundColor: active ? scheme.onPrimary : scheme.onSurfaceVariant,
      ),
    );
  }
}

class _OwnMarker extends StatelessWidget {
  const _OwnMarker({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color, width: 1.3),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.25),
            blurRadius: 14,
            spreadRadius: 3,
          ),
        ],
      ),
      child: Icon(Icons.navigation_rounded, color: color, size: 20),
    );
  }
}

class _MemberMarker extends StatelessWidget {
  const _MemberMarker({
    required this.member,
    required this.color,
    required this.selected,
    required this.onTap,
    this.sos = false,
  });

  final Member member;
  final Color color;
  final bool selected;
  final VoidCallback onTap;
  final bool sos;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: TacColors.bg.withValues(alpha: 0.85),
                  border: Border.all(
                    color: sos
                        ? TacColors.red
                        : selected
                        ? color
                        : color.withValues(alpha: 0.55),
                    width: selected || sos ? 1.8 : 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: (sos ? TacColors.red : color).withValues(
                        alpha: 0.28,
                      ),
                      blurRadius: 8,
                    ),
                  ],
                ),
                child: MemberAvatar(member: member, size: 34),
              ),
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: color,
                    border: Border.all(color: TacColors.bg, width: 1.5),
                  ),
                ),
              ),
              if (sos)
                Positioned(
                  left: -3,
                  top: -4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 3,
                      vertical: 1,
                    ),
                    color: TacColors.red,
                    child: Text(
                      'SOS',
                      style: TacType.mono(
                        size: 5.5,
                        weight: FontWeight.w700,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: TacColors.bg.withValues(alpha: 0.9),
              border: Border.all(
                color: selected ? color : color.withValues(alpha: 0.5),
              ),
            ),
            child: Text(
              member.callsign,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TacType.mono(
                size: 7,
                weight: FontWeight.w700,
                color: selected ? color : TacColors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String channelColorLabel(RadioController controller, String channelId) {
  final index = controller.channelIndex(channelId);
  return index < 0 ? 'TEAM' : ChannelPalette.nameAt(index);
}

class _TeamLegend extends StatelessWidget {
  const _TeamLegend({required this.controller});

  final RadioController controller;

  @override
  Widget build(BuildContext context) {
    final channels = controller.channels;
    if (channels.isEmpty) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    final located = controller.members
        .where((member) => member.location != null)
        .length;
    return Card(
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerHigh.withValues(alpha: 0.9),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Text(
                'TEAM',
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(letterSpacing: 0.8),
              ),
              const SizedBox(width: 8),
              for (final channel in channels) ...[
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: controller.channelColor(channel.id),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  channel.name,
                  style: TacType.mono(
                    size: 7,
                    weight: FontWeight.w700,
                    color: controller.channelColor(channel.id),
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Text(
                '$located/${controller.members.length} IN MAPPA',
                style: TextStyle(
                  fontFamily: 'Roboto',
                  fontSize: 9,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SosMarker extends StatefulWidget {
  const _SosMarker({required this.callsign, required this.onTap});

  final String callsign;
  final VoidCallback onTap;

  @override
  State<_SosMarker> createState() => _SosMarkerState();
}

class _SosMarkerState extends State<_SosMarker>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _pulse,
            builder: (context, _) {
              return Transform.scale(
                scale: 0.7 + _pulse.value * 0.7,
                child: Opacity(
                  opacity: 1 - _pulse.value,
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: TacColors.red, width: 2),
                    ),
                  ),
                ),
              );
            },
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF3A0B0B),
                  border: Border.all(color: TacColors.red, width: 1.6),
                  boxShadow: [
                    BoxShadow(
                      color: TacColors.red.withValues(alpha: 0.5),
                      blurRadius: 16,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.sos_rounded,
                  size: 18,
                  color: TacColors.red,
                ),
              ),
              const SizedBox(height: 2),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                color: TacColors.red,
                child: Text(
                  'SOS ${widget.callsign}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TacType.mono(
                    size: 5.5,
                    weight: FontWeight.w700,
                    color: Colors.black,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SosCard extends StatelessWidget {
  const _SosCard({
    required this.event,
    required this.controller,
    required this.onClose,
  });

  final SosEvent event;
  final RadioController controller;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final mine = event.deviceId == controller.myId;
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: TacColors.surface.withValues(alpha: 0.97),
        border: Border.all(color: TacColors.red.withValues(alpha: 0.8)),
        boxShadow: [
          BoxShadow(
            color: TacColors.red.withValues(alpha: 0.16),
            blurRadius: 20,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.sos_rounded, size: 19, color: TacColors.red),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'SOS · ${event.callsign}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TacType.display(
                    size: 17,
                    letterSpacing: 1,
                    color: TacColors.red,
                  ),
                ),
              ),
              Text(
                'ACK ${event.acknowledgedBy.length}',
                style: TacType.mono(size: 7.5, color: TacColors.muted),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                onTap: onClose,
                child: const Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: TacColors.dim,
                ),
              ),
            ],
          ),
          if (event.message != null && event.message!.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              event.message!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TacType.body(size: 11.5, color: TacColors.text),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            event.point == null
                ? 'POSIZIONE NON DISPONIBILE'
                : '${event.point!.latitude.toStringAsFixed(5)}, ${event.point!.longitude.toStringAsFixed(5)}',
            style: TacType.mono(
              size: 8,
              color: event.point == null ? TacColors.amber : TacColors.muted,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (!mine && !event.acknowledgedBy.contains(controller.myId))
                Expanded(
                  child: TacticalButton(
                    label: 'Ack',
                    icon: Icons.check_rounded,
                    compact: true,
                    onPressed: controller.acknowledgeSos,
                  ),
                ),
              if (!mine && !event.acknowledgedBy.contains(controller.myId))
                const SizedBox(width: 6),
              Expanded(
                child: TacticalButton(
                  label: 'Dettagli',
                  icon: Icons.open_in_new_rounded,
                  compact: true,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const SosScreen()),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RosterSheet extends StatelessWidget {
  const _RosterSheet({required this.controller, required this.onMember});

  final RadioController controller;
  final ValueChanged<Member> onMember;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 600),
        child: AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            final members = [...controller.members]
              ..sort((a, b) {
                if (a.deviceId == controller.myId) return -1;
                if (b.deviceId == controller.myId) return 1;
                if (a.online != b.online) return a.online ? -1 : 1;
                return a.callsign.compareTo(b.callsign);
              });
            final withFix = members
                .where((member) => member.location != null)
                .length;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 2, 18, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ROSTER SQUADRA',
                        style: TacType.display(size: 24, letterSpacing: 2),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${members.length} operatori · $withFix con posizione · i colori sono i team di canale',
                        style: TacType.mono(size: 8, color: TacColors.muted),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: TacColors.line),
                Flexible(
                  child: members.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(20),
                          child: Text(
                            'Nessun operatore connesso al relay.',
                            style: TacType.body(
                              size: 12,
                              color: TacColors.muted,
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: members.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 6),
                          itemBuilder: (context, index) {
                            final member = members[index];
                            final color = controller.colorForMember(member);
                            final sos =
                                controller.activeSos?.deviceId ==
                                member.deviceId;
                            final channel = member.channels
                                .map(
                                  (id) => controller.channels
                                      .where((candidate) => candidate.id == id)
                                      .firstOrNull,
                                )
                                .whereType<TacticalChannel>()
                                .firstOrNull;
                            return GestureDetector(
                              onTap: () => onMember(member),
                              behavior: HitTestBehavior.opaque,
                              child: Container(
                                padding: const EdgeInsets.all(9),
                                decoration: BoxDecoration(
                                  color: TacColors.surface2,
                                  border: Border.all(
                                    color: sos
                                        ? TacColors.red
                                        : color.withValues(alpha: 0.4),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 3,
                                      height: 38,
                                      color: color,
                                    ),
                                    const SizedBox(width: 9),
                                    MemberAvatar(member: member, size: 34),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  member.callsign,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TacType.display(
                                                    size: 17,
                                                    letterSpacing: 0.8,
                                                  ),
                                                ),
                                              ),
                                              if (member.isDispatch) ...[
                                                const SizedBox(width: 5),
                                                Icon(
                                                  member.isCommander
                                                      ? Icons
                                                            .military_tech_rounded
                                                      : Icons
                                                            .support_agent_rounded,
                                                  size: 12,
                                                  color: member.isCommander
                                                      ? TacColors.amber
                                                      : TacColors.blue,
                                                ),
                                              ],
                                              if (sos) ...[
                                                const SizedBox(width: 5),
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 3,
                                                        vertical: 1,
                                                      ),
                                                  color: TacColors.red,
                                                  child: Text(
                                                    'SOS',
                                                    style: TacType.mono(
                                                      size: 5.5,
                                                      weight: FontWeight.w700,
                                                      color: Colors.black,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          Row(
                                            children: [
                                              StatusPill(
                                                status: member.status,
                                                compact: true,
                                              ),
                                              const SizedBox(width: 6),
                                              Flexible(
                                                child: Text(
                                                  '${channel?.name ?? 'TEAM'} · ${channelColorLabel(controller, channel?.id ?? '')}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TacType.mono(
                                                    size: 6.5,
                                                    color: color,
                                                    weight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          member.location == null
                                              ? 'NO FIX'
                                              : 'GPS',
                                          style: TacType.mono(
                                            size: 6.5,
                                            weight: FontWeight.w700,
                                            color: member.location == null
                                                ? TacColors.amber
                                                : TacColors.primary,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          member.location == null
                                              ? relativeTime(member.lastSeenAt)
                                              : formatDistance(
                                                  controller.ownLocation,
                                                  member.location,
                                                ),
                                          style: TacType.mono(
                                            size: 7,
                                            color: TacColors.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(width: 4),
                                    const Icon(
                                      Icons.chevron_right_rounded,
                                      size: 16,
                                      color: TacColors.dim,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SelectedMemberCard extends StatelessWidget {
  const _SelectedMemberCard({
    required this.member,
    required this.controller,
    required this.onClose,
    required this.onCenter,
    required this.onOpenChat,
  });

  final Member member;
  final RadioController controller;
  final VoidCallback onClose;
  final VoidCallback onCenter;
  final VoidCallback onOpenChat;

  @override
  Widget build(BuildContext context) {
    final color = controller.colorForMember(member);
    final channel = member.channels
        .map(
          (id) => controller.channels
              .where((candidate) => candidate.id == id)
              .firstOrNull,
        )
        .whereType<TacticalChannel>()
        .firstOrNull;
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: TacColors.surface.withValues(alpha: 0.97),
        border: Border.all(color: color.withValues(alpha: 0.6)),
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
          Container(width: 3, height: 40, color: color),
          const SizedBox(width: 8),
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
                if (channel != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    'TEAM ${channel.name} · COLORE ${channelColorLabel(controller, channel.id)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TacType.mono(
                      size: 6.5,
                      weight: FontWeight.w700,
                      color: color,
                      letterSpacing: 0.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            onPressed: onCenter,
            icon: const Icon(Icons.center_focus_strong_rounded, size: 17),
            color: color,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 30),
            tooltip: 'Centra sulla mappa',
          ),
          IconButton(
            onPressed: () => showMemberSheet(
              context,
              controller,
              member,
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
