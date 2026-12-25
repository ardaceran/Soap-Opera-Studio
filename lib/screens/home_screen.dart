import 'package:flutter/material.dart';
import '../data.dart';
import '../repository.dart';
import '../theme.dart';
import '../widgets.dart';
import 'login_screen.dart';
import 'series_detail_screen.dart';
import 'vote_sheet.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> {
  late Future<List<Series>> _future = Repo.fetchSeries();
  late Future<List<PollInfo>> _polls = Repo.fetchOpenPolls();

  /// Refreshes the list from outside (e.g. after a series is created).
  void reload() {
    setState(() {
      _future = Repo.fetchSeries();
      _polls = Repo.fetchOpenPolls();
    });
  }

  Widget _pollBanner() {
    return FutureBuilder<List<PollInfo>>(
      future: _polls,
      builder: (context, snap) {
        final polls = snap.data ?? const <PollInfo>[];
        if (polls.isEmpty) return const SizedBox.shrink();
        final banners = [
            for (final p in polls)
              Padding(
                padding: const EdgeInsets.only(bottom: 18),
                child: Material(
                  color: kBlush,
                  borderRadius: BorderRadius.circular(22),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => showVoteSheet(context, p),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 14, 16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('What happens next?',
                                    style: display(24, color: kVelvetDeep)),
                                const SizedBox(height: 4),
                                Text(
                                  '${p.seriesTitle} · you choose episode ${p.episodeNumber + 1}',
                                  style: const TextStyle(
                                      color: kVelvetDeep,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 10),
                            decoration: BoxDecoration(
                              color: kVelvetDeep,
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: const Text('Vote',
                                style: TextStyle(
                                    color: kBlush, fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ];
        return isWide(context)
            ? TwoColumns(children: banners)
            : Column(children: banners);
      },
    );
  }

  Future<void> _signOut() async {
    await Repo.signOut();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
    );
  }

  void _goLogin() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: isWide(context) ? 96 : 72,
        titleSpacing: isWide(context) ? pageInset(context) : null,
        title: Text('Now showing', style: display(34)),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: reload,
          ),
          if (Repo.signedIn)
            IconButton(
              tooltip: 'Sign out',
              icon: const Icon(Icons.logout),
              onPressed: _signOut,
            )
          else
            IconButton(
              tooltip: 'Sign in',
              icon: const Icon(Icons.login),
              onPressed: _goLogin,
            ),
          if (isWide(context)) SizedBox(width: pageInset(context) - 8),
        ],
      ),
      body: FutureBuilder<List<Series>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_off, size: 40),
                    const SizedBox(height: 12),
                    Text(
                      'Could not load series:\n${errText(snap.error!)}',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                        onPressed: reload, child: const Text('Try again')),
                  ],
                ),
              ),
            );
          }
          final list = snap.data ?? const <Series>[];
          if (list.isEmpty) {
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _pollBanner(),
                const Padding(
                  padding: EdgeInsets.only(top: 80),
                  child: Text(
                    'Nothing on air yet.\nStart the first series from the Create tab.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: kSage),
                  ),
                ),
              ],
            );
          }
          final wide = isWide(context);
          final cards = [
            for (final s in list)
              wide
                  ? SeriesRowCard(series: s, onTap: () => _open(s))
                  : SeriesCard(series: s, onTap: () => _open(s)),
          ];
          final side = wide ? pageInset(context) : 18.0;
          return ListView(
            padding: EdgeInsets.fromLTRB(side, 6, side, 18),
            children: [
              _pollBanner(),
              if (wide) TwoColumns(children: cards) else ...cards,
            ],
          );
        },
      ),
    );
  }

  Future<void> _open(Series s) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => SeriesDetailScreen(series: s)),
    );
    if (mounted) reload(); // pick up episodes added on the detail screen
  }
}
