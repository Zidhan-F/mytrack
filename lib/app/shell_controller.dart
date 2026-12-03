import 'package:material_ui/material_ui.dart';

enum AppTab {
  home('Beranda', Icons.home_outlined, Icons.home_rounded),
  maps('Peta', Icons.map_outlined, Icons.map_rounded),
  record('Rekam', Icons.radio_button_checked_rounded, Icons.radio_button_checked_rounded),
  challenges('Tantangan', Icons.emoji_events_outlined, Icons.emoji_events_rounded),
  you('Kamu', Icons.person_outline_rounded, Icons.person_rounded);

  const AppTab(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// Bottom navigation state. Each tab owns a nested navigator so the bottom
/// bar stays visible on detail pages, as in the design.
class ShellController extends ChangeNotifier {
  AppTab _tab = AppTab.home;
  final Map<AppTab, GlobalKey<NavigatorState>> navigatorKeys = {
    for (final t in AppTab.values) t: GlobalKey<NavigatorState>(debugLabel: 'nav-${t.name}'),
  };

  AppTab get tab => _tab;

  NavigatorState? navigator(AppTab tab) => navigatorKeys[tab]!.currentState;

  /// Switches tab; tapping the current tab again pops it to its root.
  void select(AppTab tab, {bool popToRoot = false}) {
    if (tab == _tab || popToRoot) {
      navigator(tab)?.popUntil((r) => r.isFirst);
    }
    if (tab == _tab) return;
    _tab = tab;
    notifyListeners();
  }

  /// Pushes [page] on the navigator of [tab] after switching to it.
  Future<T?> open<T>(AppTab tab, Widget page) {
    select(tab, popToRoot: tab != _tab);
    return navigator(tab)!.push<T>(MaterialPageRoute(builder: (_) => page));
  }

  /// Handles the system back button: pops the nested navigator first, then
  /// returns to Home before leaving the app.
  bool handleBack() {
    final nav = navigator(_tab);
    if (nav != null && nav.canPop()) {
      nav.pop();
      return true;
    }
    if (_tab != AppTab.home) {
      select(AppTab.home);
      return true;
    }
    return false;
  }
}
