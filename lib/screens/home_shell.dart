import 'package:flutter/material.dart';
import '../repository.dart';
import '../theme.dart';
import '../widgets.dart';
import 'cost_panel_screen.dart';
import 'create_series_screen.dart';
import 'home_screen.dart';
import 'profile_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  final GlobalKey<HomeScreenState> _homeKey = GlobalKey<HomeScreenState>();

  @override
  void initState() {
    super.initState();
    Repo.loadAccess().ignore(); // asked again when an episode is opened
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    return Scaffold(
      body: Column(
        children: [
          if (wide) _TopBar(index: _index, onPick: (i) => setState(() => _index = i)),
          Expanded(
            key: const ValueKey('pages'),
            child: IndexedStack(
              index: _index,
              children: [
                HomeScreen(key: _homeKey),
                ReadingWidth(
                  child: CreateSeriesScreen(
                      onCreated: () => _homeKey.currentState?.reload()),
                ),
                const ReadingWidth(child: CostPanelScreen()),
                const ReadingWidth(child: ProfileScreen()),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.live_tv_outlined),
                  selectedIcon: Icon(Icons.live_tv),
                  label: 'Watch',
                ),
                NavigationDestination(
                  icon: Icon(Icons.add_circle_outline),
                  selectedIcon: Icon(Icons.add_circle),
                  label: 'Create',
                ),
                NavigationDestination(
                  icon: Icon(Icons.receipt_long_outlined),
                  selectedIcon: Icon(Icons.receipt_long),
                  label: 'Costs',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  selectedIcon: Icon(Icons.person),
                  label: 'Profile',
                ),
              ],
            ),
    );
  }
}

/// The tabs on a computer: along the top, next to the name.
class _TopBar extends StatelessWidget {
  const _TopBar({required this.index, required this.onPick});
  final int index;
  final ValueChanged<int> onPick;

  static const _tabs = ['Watch', 'Create', 'Costs', 'Profile'];

  @override
  Widget build(BuildContext context) {
    return Container(
      color: kVelvetDeep,
      height: 72,
      padding: EdgeInsets.symmetric(horizontal: pageInset(context)),
      child: Row(
        children: [
          Text('Soap Opera Studio', style: display(26)),
          const Spacer(),
          for (var i = 0; i < _tabs.length; i++)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: i == index ? kVelvetDeep : kIvory,
                  backgroundColor: i == index ? kBlush : null,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                ),
                onPressed: () => onPick(i),
                child: Text(_tabs[i]),
              ),
            ),
        ],
      ),
    );
  }
}
