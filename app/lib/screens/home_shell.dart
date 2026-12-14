import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../state/radio_controller.dart';
import '../widgets/assigned_incident_banner.dart';
import '../widgets/notice_banner.dart';
import '../widgets/sos_banner.dart';
import 'chat_screen.dart';
import 'control_center_screen.dart';
import 'dispatch_screen.dart';
import 'operators_screen.dart';
import 'tools_screen.dart';

enum _TabKind { dispatch, center, operators, chat, tools }

class _TabSpec {
  const _TabSpec({
    required this.kind,
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.screen,
  });

  final _TabKind kind;
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final Widget screen;
}

/// Shell FIELD: quattro schede per le unità, cinque per la centrale.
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

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final pending = controller.takePendingTab();
    final canDispatch = controller.canDispatch;
    final tabs = <_TabSpec>[
      if (canDispatch)
        const _TabSpec(
          kind: _TabKind.dispatch,
          icon: Icons.support_agent_outlined,
          activeIcon: Icons.support_agent_rounded,
          label: 'Dispatch',
          screen: DispatchScreen(),
        ),
      _TabSpec(
        kind: _TabKind.center,
        icon: Icons.map_outlined,
        activeIcon: Icons.map_rounded,
        label: 'Centro',
        screen: ControlCenterScreen(
          onOpenChat: () => _select(canDispatch ? 3 : 2),
          onOpenOperators: () => _select(canDispatch ? 2 : 1),
          onOpenTools: () => _select(canDispatch ? 4 : 3),
        ),
      ),
      const _TabSpec(
        kind: _TabKind.operators,
        icon: Icons.groups_outlined,
        activeIcon: Icons.groups_rounded,
        label: 'Operatori',
        screen: OperatorsScreen(),
      ),
      _TabSpec(
        kind: _TabKind.chat,
        icon: Icons.forum_outlined,
        activeIcon: Icons.forum_rounded,
        label: 'Chat',
        screen: ChatScreen(
          onOpenMap: () => _select(canDispatch ? 1 : 0),
        ),
      ),
      _TabSpec(
        kind: _TabKind.tools,
        icon: Icons.grid_view_outlined,
        activeIcon: Icons.grid_view_rounded,
        label: 'Strumenti',
        screen: ToolsScreen(
          onOpenChat: () => _select(canDispatch ? 3 : 2),
          onOpenMap: () => _select(canDispatch ? 1 : 0),
          onOpenOperators: () => _select(canDispatch ? 2 : 1),
        ),
      ),
    ];
    final index = _index < 0
        ? 0
        : (_index >= tabs.length ? tabs.length - 1 : _index);
    if (index != _index) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() => _index = index);
        }
      });
    }

    if (pending != null) {
      final kind = switch (pending) {
        1 => _TabKind.tools,
        2 => _TabKind.center,
        3 => _TabKind.operators,
        4 => _TabKind.chat,
        _ => _TabKind.center,
      };
      final mapped = tabs.indexWhere((tab) => tab.kind == kind);
      if (mapped >= 0 && mapped != index) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            setState(() => _index = mapped);
          }
        });
      }
    }

    return Scaffold(
      backgroundColor: TacColors.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const NoticeBanner(),
            const SosBanner(),
            const AssignedIncidentBanner(),
            Expanded(
              child: IndexedStack(
                index: index,
                children: [for (final tab in tabs) tab.screen],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _FieldNav(
        index: index,
        items: tabs,
        onSelect: _select,
      ),
    );
  }

}

class _FieldNav extends StatelessWidget {
  const _FieldNav({
    required this.index,
    required this.items,
    required this.onSelect,
  });

  final int index;
  final List<_TabSpec> items;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: TacColors.surface,
        border: Border(top: BorderSide(color: TacColors.line)),
        boxShadow: [
          BoxShadow(
            color: Color(0x0F17211C),
            blurRadius: 18,
            offset: Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: _NavItem(
                    icon: items[i].icon,
                    activeIcon: items[i].activeIcon,
                    label: items[i].label,
                    active: index == i,
                    onTap: () => onSelect(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: active ? 42 : 34,
            height: 27,
            decoration: BoxDecoration(
              color: active ? TacColors.secondaryContainer : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Icon(
              active ? activeIcon : icon,
              size: 20,
              color: active ? TacColors.action : TacColors.dim,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TacType.body(
              size: 9.5,
              weight: active ? FontWeight.w600 : FontWeight.w500,
              color: active ? TacColors.text : TacColors.dim,
            ),
          ),
        ],
      ),
    );
  }
}
