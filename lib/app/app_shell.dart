import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';

import '../features/challenges/challenges_page.dart';
import '../features/home/home_page.dart';
import '../features/maps/maps_page.dart';
import '../features/record/record_page.dart';
import '../features/tracking/tracker_controller.dart';
import '../features/you/you_page.dart';
import 'settings_controller.dart';
import 'shell_controller.dart';

/// Bottom navigation with one nested navigator per tab.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late final SettingsController _settings = context.read<SettingsController>();
  late final TrackerController _tracker = context.read<TrackerController>();

  @override
  void initState() {
    super.initState();
    _settings.addListener(_syncSettings);
    // Applied after the first frame: the tracker notifies its listeners, which
    // must not happen while the tree is still building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncSettings();
      _recoverSession();
    });
  }

  void _syncSettings() {
    final s = _settings.value;
    _tracker
      ..autoPauseEnabled = s.autoPause
      ..configureVoice(enabled: s.audioCues, unitMeters: s.unit.meters, unitName: s.unit.spokenName);
  }

  Future<void> _recoverSession() async {
    try {
      if (await _tracker.restore() && mounted) {
        context.read<ShellController>().select(AppTab.record);
      }
    } catch (e) {
      debugPrint('MY TRACK session recovery failed: $e');
    }
  }

  @override
  void dispose() {
    _settings.removeListener(_syncSettings);
    super.dispose();
  }

  Widget _root(AppTab tab) => switch (tab) {
    AppTab.home => const HomePage(),
    AppTab.maps => const MapsPage(),
    AppTab.record => const RecordPage(),
    AppTab.challenges => const ChallengesPage(),
    AppTab.you => const YouPage(),
  };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final shell = context.watch<ShellController>();
    final recording = context.select<TrackerController, bool>((t) => t.isActive);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (!shell.handleBack()) SystemNavigator.pop();
      },
      child: Scaffold(
        body: IndexedStack(
          index: shell.tab.index,
          children: [
            for (final tab in AppTab.values)
              _TabNavigator(key: ValueKey(tab), navigatorKey: shell.navigatorKeys[tab]!, root: _root(tab)),
          ],
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            border: p.isDark ? null : Border(top: BorderSide(color: p.border)),
          ),
          child: NavigationBar(
            selectedIndex: shell.tab.index,
            onDestinationSelected: (i) => shell.select(AppTab.values[i]),
            destinations: [
              for (final tab in AppTab.values)
                NavigationDestination(
                  icon: Badge(isLabelVisible: tab == AppTab.record && recording, smallSize: 8, child: Icon(tab.icon)),
                  selectedIcon: Badge(
                    isLabelVisible: tab == AppTab.record && recording,
                    smallSize: 8,
                    child: Icon(tab.selectedIcon),
                  ),
                  label: tab.label,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabNavigator extends StatelessWidget {
  const _TabNavigator({super.key, required this.navigatorKey, required this.root});

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget root;

  @override
  Widget build(BuildContext context) => Navigator(
    key: navigatorKey,
    onGenerateRoute: (settings) => MaterialPageRoute(settings: settings, builder: (_) => root),
  );
}
