import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../state/radio_controller.dart';
import '../widgets/notice_banner.dart';
import '../widgets/sos_banner.dart';
import 'channels_screen.dart';
import 'chat_screen.dart';
import 'map_screen.dart';
import 'notification_center_screen.dart';
import 'radio_screen.dart';
import 'settings_screen.dart';
import 'team_screen.dart';

/// Shell Material 3: top app bar, NavigationRail a sinistra e contenuto a
/// destra. Le cinque sezioni restano quelle di sempre, cambia il linguaggio.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _titles = ['Radio', 'Canali', 'Mappa', 'Squadra', 'Chat'];

  void _select(int index) {
    if (index == _index) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _index = index);
  }

  void _openNotifications() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NotificationCenterScreen(
          onOpenChannel: (_) => _select(4),
          onOpenMap: () => _select(2),
        ),
      ),
    );
  }

  String _initials(String callsign) {
    final parts = callsign
        .split(RegExp(r'[^A-Za-z0-9]+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return 'TR';
    }
    final letters = parts.take(2).map((part) => part[0]).join();
    return letters.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final scheme = Theme.of(context).colorScheme;
    final pending = controller.takePendingTab();
    if (pending != null && pending >= 0 && pending <= 4 && pending != _index) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && pending != _index) {
          setState(() => _index = pending);
        }
      });
    }
    final totalUnread = controller.unread.values.fold<int>(
      0,
      (sum, value) => sum + value,
    );
    final connected = controller.isConnected;
    final linkColor = connected
        ? scheme.primary
        : controller.relayState.name == 'connecting' ||
              controller.relayState.name == 'reconnecting'
        ? scheme.secondary
        : scheme.error;

    return Scaffold(
      backgroundColor: scheme.surface,
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        toolbarHeight: 64,
        title: Text(_titles[_index]),
        actions: [
          Tooltip(
            message: connected
                ? 'Collegamento cifrato attivo'
                : 'Collegamento non disponibile',
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Icon(Icons.lock_rounded, color: linkColor, size: 20),
            ),
          ),
          IconButton(
            tooltip: controller.outputMuted ? 'Attiva audio' : 'Muto',
            onPressed: controller.toggleOutputMuted,
            icon: Icon(
              controller.outputMuted
                  ? Icons.volume_off_rounded
                  : Icons.volume_up_rounded,
              color: controller.outputMuted ? scheme.secondary : null,
            ),
          ),
          IconButton(
            tooltip: 'Centro notifiche',
            onPressed: _openNotifications,
            icon: Badge(
              isLabelVisible: controller.unreadNotices > 0,
              label: Text('${controller.unreadNotices}'),
              child: const Icon(Icons.notifications_none_rounded),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 12, 0),
            child: CircleAvatar(
              radius: 16,
              backgroundColor: scheme.primaryContainer,
              child: Text(
                _initials(controller.callsign),
                style: TextStyle(
                  fontFamily: 'Roboto',
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
          ),
        ],
      ),
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: _index,
            onDestinationSelected: _select,
            labelType: NavigationRailLabelType.all,
            leading: const Padding(
              padding: EdgeInsets.only(top: 8, bottom: 12),
              child: _BrandMark(),
            ),
            trailing: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: IconButton(
                tooltip: 'Impostazioni',
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SettingsScreen(),
                  ),
                ),
                icon: const Icon(Icons.settings_outlined),
              ),
            ),
            destinations: [
              const NavigationRailDestination(
                icon: Icon(Icons.radio_outlined),
                selectedIcon: Icon(Icons.radio_rounded),
                label: Text('Radio'),
              ),
              const NavigationRailDestination(
                icon: Icon(Icons.graphic_eq_rounded),
                label: Text('Canali'),
              ),
              const NavigationRailDestination(
                icon: Icon(Icons.map_outlined),
                selectedIcon: Icon(Icons.map_rounded),
                label: Text('Mappa'),
              ),
              const NavigationRailDestination(
                icon: Icon(Icons.groups_outlined),
                selectedIcon: Icon(Icons.groups_rounded),
                label: Text('Squadra'),
              ),
              NavigationRailDestination(
                icon: Badge(
                  isLabelVisible: totalUnread > 0,
                  label: Text('$totalUnread'),
                  child: const Icon(Icons.chat_bubble_outline_rounded),
                ),
                selectedIcon: const Icon(Icons.chat_bubble_rounded),
                label: const Text('Chat'),
              ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: Column(
              children: [
                const NoticeBanner(),
                const SosBanner(),
                Expanded(
                  child: IndexedStack(
                    index: _index,
                    children: [
                      RadioScreen(
                        onOpenChat: () => _select(4),
                        onOpenChannels: () => _select(1),
                        onOpenMap: () => _select(2),
                      ),
                      const ChannelsScreen(),
                      MapScreen(onOpenChat: () => _select(4)),
                      TeamScreen(onOpenChat: () => _select(4)),
                      ChatScreen(onOpenMap: () => _select(2)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(
        Icons.radio_rounded,
        color: scheme.onPrimaryContainer,
        size: 24,
      ),
    );
  }
}
