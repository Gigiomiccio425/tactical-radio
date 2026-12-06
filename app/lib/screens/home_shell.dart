import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../state/radio_controller.dart';
import '../widgets/notice_banner.dart';
import '../widgets/sos_banner.dart';
import '../widgets/tactical_background.dart';
import 'channels_screen.dart';
import 'chat_screen.dart';
import 'map_screen.dart';
import 'radio_screen.dart';
import 'sos_screen.dart';
import 'team_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  void _select(int index) {
    if (index == _index) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _index = index);
  }

  void _openSos() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SosScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final totalUnread = controller.unread.values.fold<int>(0, (sum, value) => sum + value);
    return Scaffold(
      backgroundColor: TacColors.bg,
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          const Positioned.fill(child: TacticalBackground()),
          SafeArea(
            bottom: false,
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
                      ),
                      const ChannelsScreen(),
                      MapScreen(onOpenChat: () => _select(4)),
                      TeamScreen(onOpenChat: () => _select(4)),
                      const ChatScreen(),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_index != 4)
            Positioned(
              right: 14,
              bottom: 14,
              child: _SosFab(onTap: _openSos),
            ),
        ],
      ),
      bottomNavigationBar: _TacticalNav(
        index: _index,
        unreadChat: totalUnread,
        onSelect: _select,
      ),
    );
  }
}

class _SosFab extends StatelessWidget {
  const _SosFab({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 58,
        height: 58,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF240A0A),
          border: Border.all(color: TacColors.red, width: 1.4),
          boxShadow: [
            BoxShadow(
              color: TacColors.red.withValues(alpha: 0.28),
              blurRadius: 18,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.sos_rounded, color: TacColors.red, size: 22),
            Text(
              'SOS',
              style: TacType.mono(
                size: 7.5,
                weight: FontWeight.w700,
                color: TacColors.red,
                letterSpacing: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TacticalNav extends StatelessWidget {
  const _TacticalNav({
    required this.index,
    required this.unreadChat,
    required this.onSelect,
  });

  final int index;
  final int unreadChat;
  final ValueChanged<int> onSelect;

  static const _items = [
    (Icons.radio_rounded, 'RADIO'),
    (Icons.graphic_eq_rounded, 'CANALI'),
    (Icons.map_outlined, 'MAPPA'),
    (Icons.groups_2_outlined, 'SQUADRA'),
    (Icons.chat_bubble_outline_rounded, 'CHAT'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: TacColors.bgDeep.withValues(alpha: 0.98),
        border: const Border(top: BorderSide(color: TacColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(
            children: List.generate(_items.length, (i) {
              final item = _items[i];
              final active = i == index;
              return Expanded(
                child: GestureDetector(
                  onTap: () => onSelect(i),
                  behavior: HitTestBehavior.opaque,
                  child: Stack(
                    alignment: Alignment.topCenter,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        height: 2,
                        width: active ? 34 : 0,
                        color: TacColors.primary,
                      ),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            height: 26,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Icon(
                                  item.$1,
                                  size: 21,
                                  color: active ? TacColors.primary : TacColors.dim,
                                ),
                                if (i == 4 && unreadChat > 0)
                                  Positioned(
                                    right: -10,
                                    top: -5,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 1,
                                      ),
                                      color: TacColors.amber,
                                      child: Text(
                                        unreadChat > 9 ? '9+' : '$unreadChat',
                                        style: TacType.mono(
                                          size: 7,
                                          weight: FontWeight.w700,
                                          color: TacColors.black,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            item.$2,
                            style: TacType.mono(
                              size: 7,
                              weight: FontWeight.w700,
                              color: active ? TacColors.primary : TacColors.dim,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
