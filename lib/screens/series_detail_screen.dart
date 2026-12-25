import 'dart:async';
import 'package:flutter/material.dart';
import '../data.dart';
import '../theme.dart';
import '../widgets.dart';
import '../repository.dart';
import 'add_episode_screen.dart';
import 'episode_player_screen.dart';
import 'login_screen.dart';
import 'paywall_screen.dart';

class SeriesDetailScreen extends StatefulWidget {
  const SeriesDetailScreen({super.key, required this.series});
  final Series series;

  @override
  State<SeriesDetailScreen> createState() => _SeriesDetailScreenState();
}

class _SeriesDetailScreenState extends State<SeriesDetailScreen> {
  late Series series = widget.series;
  List<JobInfo> _jobs = const [];
  int _finished = -1; // owner: done + failed jobs seen last time; a change means news
  int _activeSeen = -1; // viewer: active steps seen last time
  Timer? _timer;
  bool _opening = false;

  bool get _isOwner => Repo.userId != null && Repo.userId == series.ownerId;

  @override
  void initState() {
    super.initState();
    // The owner sees every job (with errors); viewers see only what is in progress.
    _checkJobs();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => _checkJobs());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Polls the generation jobs; when one finishes, reloads the series so the
  /// new episode or its video shows up without the user doing anything.
  Future<void> _checkJobs() async {
    try {
      final jobs = _isOwner
          ? await Repo.fetchSeriesJobs(series.id)
          : await Repo.fetchSeriesProgress(series.id);
      bool changed;
      if (_isOwner) {
        final finished = jobs.where((j) => !j.active).length;
        changed = _finished >= 0 && finished != _finished;
        _finished = finished;
      } else {
        // A step left the list: something new is ready.
        final active = jobs.where((j) => j.active).length;
        changed = _activeSeen >= 0 && active < _activeSeen;
        _activeSeen = active;
      }
      if (!mounted) return;
      setState(() => _jobs = jobs);
      if (changed) await _reload();
    } catch (_) {
      // Network hiccup: the next tick tries again.
    }
  }

  /// The job to show: a running one first, else the oldest queued one, else a
  /// failure if it is the most recent thing that happened.
  JobInfo? get _current {
    final running = _jobs.where((j) => j.status == 'running');
    if (running.isNotEmpty) return running.first;
    final queued = _jobs.where((j) => j.status == 'queued');
    if (queued.isNotEmpty) return queued.first;
    if (_jobs.isNotEmpty) {
      final last = _jobs.reduce((a, b) =>
          (b.updatedAt ?? DateTime(0)).isAfter(a.updatedAt ?? DateTime(0)) ? b : a);
      if (last.status == 'failed') return last;
    }
    return null;
  }

  bool _videoInProgress(Episode e) => _jobs.any(
      (j) => j.type == 'assemble' && j.active && j.episodeNumber == e.number);

  /// Friendlier words for viewers.
  String _viewerLabel(JobInfo j) {
    final n = j.episodeNumber;
    switch (j.type) {
      case 'season_plan':
        return 'The story is being planned…';
      case 'script':
        return n == null ? 'A new episode is on its way…' : 'Episode $n is on its way…';
      case 'assemble':
        return n == null ? 'A new video is on its way…' : 'The video of episode $n is almost ready…';
      default:
        return 'Something new is on its way…';
    }
  }

  Widget _statusBanner() {
    final j = _current;
    if (j == null) return const SizedBox.shrink();
    final failed = j.status == 'failed';
    final waiting = j.status == 'queued';
    final color = failed ? kAlert : kGold;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withAlpha(28),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          if (failed)
            Icon(Icons.error_outline, color: color)
          else
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.5, color: color),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  !_isOwner
                      ? _viewerLabel(j)
                      : failed
                          ? '${j.label} failed'
                          : waiting
                              ? '${j.label} (waiting in the queue)…'
                              : '${j.label}…',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  failed
                      ? (j.error ?? 'Unknown error').split('\n').first
                      : waiting
                          ? 'Starts as soon as the generation worker is free.'
                          : 'This page updates by itself when it is ready.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: kSage, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _reload() async {
    try {
      final s = await Repo.fetchSeriesById(series.id);
      if (mounted) setState(() => series = s);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(errText(e))));
      }
    }
  }

  Future<void> _addEpisode() async {
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AddEpisodeScreen(series: series),
      ),
    );
    if (added == true) await _reload();
  }

  Future<void> _openEpisode(BuildContext context, Episode e) async {
    final playable =
        e.status == EpisodeStatus.published || e.status == EpisodeStatus.voting;
    if (!playable) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.status == EpisodeStatus.rendering
                ? 'This episode is still being generated.'
                : 'This episode unlocks after the previous episode\'s vote.',
          ),
        ),
      );
      return;
    }
    final id = e.id;
    if (id == null || _opening) return;
    _opening = true;
    try {
      var access = await Repo.openEpisode(id);
      if (!context.mounted) return;
      if (!access.account) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => LoginScreen(
              signup: true,
              reason: 'Your first ${episodesText(access.freeTotal)} are free. '
                  'Create an account to start watching.',
            ),
          ),
        );
        return;
      }
      if (!access.allowed) {
        // The free episodes are used up: the paywall, then straight into the episode.
        final joined = await showPaywall(context, series: series);
        if (!joined || !context.mounted) return;
        access = await Repo.openEpisode(id);
        if (!access.allowed || !context.mounted) return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => EpisodePlayerScreen(series: series, episode: e),
        ),
      );
      // That was the last free one: ask once, right after it.
      if (context.mounted &&
          access.firstTime &&
          !access.member &&
          access.freeLeft == 0) {
        await showPaywall(context, series: series);
      }
    } catch (err) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(errText(err))));
      }
    } finally {
      _opening = false;
    }
  }

  /// How many free episodes are left; nothing for members.
  Widget _freeLine() {
    return ValueListenableBuilder<Access?>(
      valueListenable: Repo.access,
      builder: (context, a, _) {
        if (a == null || a.member) return const SizedBox.shrink();
        final text = !a.account
            ? 'Your first ${episodesText(a.freeTotal)} are free with an account.'
            : a.freeLeft > 0
                ? '${episodesText(a.freeLeft)} left to watch for free.'
                : 'You have used your free episodes.';
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(text,
                    style: const TextStyle(color: kChampagne, fontSize: 14)),
              ),
              if (a.account)
                TextButton(
                  onPressed: () => showPaywall(context, series: series),
                  child: const Text('See plans'),
                ),
            ],
          ),
        );
      },
    );
  }

  /// Genre and place, the cast, and the start of the episode list.
  List<Widget> _info() => [
                  Text('${series.genre} in ${series.setting}',
                      style: const TextStyle(color: kSage, fontSize: 15)),
                  const SizedBox(height: 20),
                  Text('The cast', style: display(26)),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final c in series.characters)
                          Container(
                            width: 104,
                            margin: const EdgeInsets.only(right: 10),
                            child: Column(
                              children: [
                                CharacterAvatar(c, radius: 30),
                                const SizedBox(height: 8),
                                Text(c.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700, fontSize: 14)),
                                const SizedBox(height: 2),
                                Text(c.role,
                                    maxLines: 2,
                                    textAlign: TextAlign.center,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: kSage, fontSize: 11.5, height: 1.3)),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Row(
                    children: [
                      Icon(Icons.face_retouching_natural, size: 15, color: kChampagne),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Every character keeps one face and one voice for the whole season.',
                          style: TextStyle(color: kSageDim, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Text('Episodes', style: display(26)),
                  const SizedBox(height: 8),
                  _freeLine(),
      ];

  Widget _noEpisodes() => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
        child: Text(
          _isOwner
              ? (_jobs.any((j) => j.active)
                  ? 'The first episode is on its way.'
                  : 'No episodes yet. Tap "Add episode" to write the first one.')
              : 'No episodes yet.',
          style: const TextStyle(color: kSage),
        ),
      );

  Widget _episodeTile(Episode e) {
                final making = _videoInProgress(e);
                final open = e.status == EpisodeStatus.published ||
                    e.status == EpisodeStatus.voting;
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Material(
                    color: kVelvetLift,
                    borderRadius: BorderRadius.circular(20),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _openEpisode(context, e),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 44,
                              child: Text('${e.number}',
                                  style: display(40,
                                      color: open ? kBlush : kSageDim)),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(e.title,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 16)),
                                  const SizedBox(height: 4),
                                  Text(
                                    making ? 'The video is being made…' : e.summary,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: kSage, fontSize: 13.5, height: 1.4),
                                  ),
                                  const SizedBox(height: 10),
                                  making
                                      ? const Tag('Making video', kChampagne)
                                      : Tag(statusLabel(e.status), statusColor(e.status)),
                                ],
                              ),
                            ),
                            if (open)
                              Padding(
                                padding: const EdgeInsets.only(left: 8, top: 6),
                                child: ValueListenableBuilder<Access?>(
                                  valueListenable: Repo.access,
                                  builder: (_, a, __) {
                                    final locked = a != null &&
                                        a.account &&
                                        !a.canOpen(e.id);
                                    return Icon(
                                      locked
                                          ? Icons.lock_outline
                                          : Icons.play_circle_fill,
                                      color: locked ? kChampagne : kBlush,
                                      size: locked ? 28 : 34,
                                      semanticLabel:
                                          locked ? 'Members only' : 'Play',
                                    );
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
  }

  /// Computer: the poster stays on the left while the episodes scroll on the right.
  Widget _wide() {
    final poster = series.posterUrl;
    final fallback = PosterArt(series);
    final side = pageInset(context);
    return Scaffold(
      appBar: AppBar(),
      floatingActionButton: _isOwner
          ? FloatingActionButton.extended(
              onPressed: _addEpisode,
              icon: const Icon(Icons.add),
              label: const Text('Add episode'),
            )
          : null,
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: side),
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 32),
            child: SizedBox(
              width: 340,
              child: AspectRatio(
                aspectRatio: 2 / 3,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: poster == null
                      ? fallback
                      : Image.network(poster,
                          fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback),
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(36, 0, side, 96),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(series.title, style: display(60)),
                      const SizedBox(height: 12),
                      ..._info(),
                    ],
                  ),
                ),
                _statusBanner(),
                if (series.episodes.isEmpty) _noEpisodes(),
                for (final e in series.episodes) _episodeTile(e),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isWide(context)) return _wide();
    return Scaffold(
      floatingActionButton: _isOwner
          ? FloatingActionButton.extended(
              onPressed: _addEpisode,
              icon: const Icon(Icons.add),
              label: const Text('Add episode'),
            )
          : null,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 380,
            backgroundColor: kVelvetDeep,
            flexibleSpace: LayoutBuilder(builder: (context, box) {
              // Title shrinks into the bar as the poster scrolls away.
              final t = ((box.maxHeight - kToolbarHeight) / (380 - kToolbarHeight))
                  .clamp(0.0, 1.0);
              final poster = series.posterUrl;
              final fallback = PosterArt(series);
              return Stack(
                fit: StackFit.expand,
                children: [
                  Opacity(
                    opacity: t,
                    child: poster != null
                        ? Image.network(poster,
                            fit: BoxFit.cover,
                            alignment: const Alignment(0, -0.3),
                            errorBuilder: (_, __, ___) => fallback)
                        : fallback,
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.0, 0.45, 1],
                        colors: [Color(0x66082A26), Color(0x00082A26), kVelvet],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 20 + (1 - t) * 40,
                    right: 20,
                    bottom: 14 + t * 6,
                    child: Text(series.title,
                        maxLines: t > 0.5 ? 3 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: display(22 + t * 22)),
                  ),
                ],
              );
            }),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: _info(),
              ),
            ),
          ),
          SliverToBoxAdapter(child: _statusBanner()),
          SliverList(
            delegate: SliverChildListDelegate([
              if (series.episodes.isEmpty) _noEpisodes(),
              for (final e in series.episodes) _episodeTile(e),
            ]),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 96)),
        ],
      ),
    );
  }
}
