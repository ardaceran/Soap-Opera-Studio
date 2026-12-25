import 'package:flutter/material.dart';
import '../data.dart';
import '../repository.dart';
import '../theme.dart';
import '../widgets.dart';
import 'login_screen.dart';
import 'paywall_screen.dart';

/// First thing a new viewer sees: three pages that show the idea being written, the
/// episode it becomes and the vote. Then the paywall, sign-up and the app.
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key});

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
  final _pages = PageController();
  int _page = 0;
  Series? _series; // a real series with a video: its poster is the second page

  static const _count = 3;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    Repo.loadAccess().ignore(); // how many episodes are free
    try {
      final all = await Repo.fetchSeries();
      final filmed = all.where((s) => s.posterUrl != null);
      if (!mounted || filmed.isEmpty) return;
      setState(() => _series = filmed.first);
      await precacheImage(NetworkImage(_series!.posterUrl!), context,
          onError: (_, __) {});
    } catch (_) {
      // Offline: the pages work without the poster.
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_page < _count - 1) {
      _pages.nextPage(
          duration: const Duration(milliseconds: 450), curve: Curves.easeInOutCubic);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PaywallScreen(series: _series, firstVisit: true),
      ),
    );
  }

  void _signIn() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    // The last page is blush, so the controls on it turn dark.
    final ink = _page == 2 ? kVelvetDeep : kIvory;
    return Scaffold(
      body: Stack(
        children: [
          PageView(
            controller: _pages,
            onPageChanged: (i) => setState(() => _page = i),
            children: [
              const _WritePage(),
              _FilmPage(series: _series),
              const _VotePage(),
            ],
          ),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 8, 12, 0),
                      child: Row(
                        children: [
                          for (var i = 0; i < _count; i++)
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 300),
                              width: i == _page ? 30 : 12,
                              height: 4,
                              margin: const EdgeInsets.only(right: 6),
                              decoration: BoxDecoration(
                                color: ink.withAlpha(i == _page ? 255 : 90),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          const Spacer(),
                          TextButton(
                            style: TextButton.styleFrom(foregroundColor: ink),
                            onPressed: _signIn,
                            child: const Text('Sign in'),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          style: _page == 2
                              ? FilledButton.styleFrom(
                                  backgroundColor: kVelvetDeep,
                                  foregroundColor: kBlush,
                                )
                              : null,
                          onPressed: _next,
                          child: Text(_page == _count - 1 ? 'Start watching' : 'Next'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Room for the controls that float over every page.
class _PageBody extends StatelessWidget {
  const _PageBody({required this.children, this.bottom = false});
  final List<Widget> children;
  final bool bottom; // text at the bottom, over a picture

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 72, 24, 92),
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Center(
                child: SizedBox(
                  width: 432,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (bottom) SizedBox(height: box.maxHeight * 0.55),
                      ...children,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WritePage extends StatefulWidget {
  const _WritePage();

  @override
  State<_WritePage> createState() => _WritePageState();
}

class _WritePageState extends State<_WritePage>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  static const _idea = "Emma comes home for her sister's wedding. "
      'Turns out the groom is her ex, Jack.';
  static const _rows = [
    ('Genre', 'romantic drama'),
    ('Place', 'a small seaside town'),
    ('People', 'Emma, Lily and Jack'),
  ];

  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 5200));

  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
    } else if (_c.value == 0) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return _PageBody(
      children: [
        Text('You write\nthe story', style: display(56)),
        const SizedBox(height: 14),
        const Text(
          'Two sentences are enough. The genre, the place and the people are yours too.',
          style: TextStyle(color: kSage, fontSize: 16.5, height: 1.45),
        ),
        const SizedBox(height: 28),
        AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final typed = const Interval(0.08, 0.62).transform(_c.value);
            final n = (_idea.length * typed).round();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                  decoration: BoxDecoration(
                    color: kVelvetLift,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                        color: typed < 1 ? kChampagne : kVelvetLift, width: 1.2),
                  ),
                  // The untyped rest is there but invisible, so nothing jumps.
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: _idea.substring(0, n)),
                      TextSpan(
                          text: _idea.substring(n),
                          style: const TextStyle(color: Colors.transparent)),
                    ]),
                    semanticsLabel: _idea,
                    style: const TextStyle(fontSize: 17, height: 1.45),
                  ),
                ),
                const SizedBox(height: 18),
                for (var i = 0; i < _rows.length; i++)
                  Opacity(
                    opacity: Interval(0.64 + i * 0.1, 0.76 + i * 0.1)
                        .transform(_c.value),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 0, 0, 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          SizedBox(
                            width: 72,
                            child: Text(_rows[i].$1,
                                style: const TextStyle(color: kSage, fontSize: 14)),
                          ),
                          Expanded(
                            child:
                                Text(_rows[i].$2, style: display(24, color: kBlush)),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _FilmPage extends StatelessWidget {
  const _FilmPage({this.series});
  final Series? series;

  @override
  Widget build(BuildContext context) {
    final poster = series?.posterUrl;
    const plain = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF7A2C45), kVelvetDeep],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        if (poster != null)
          TweenAnimationBuilder<double>(
            tween: Tween(
                begin: 1, end: MediaQuery.disableAnimationsOf(context) ? 1 : 1.12),
            duration: const Duration(seconds: 9),
            curve: Curves.easeOut,
            builder: (_, k, child) => Transform.scale(scale: k, child: child),
            child: Image.network(poster,
                fit: BoxFit.cover, errorBuilder: (_, __, ___) => plain),
          )
        else
          plain,
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0, 0.2, 0.42, 0.8],
              colors: [
                Color(0x88082A26),
                Color(0x00082A26),
                Color(0x22082A26),
                kVelvetDeep,
              ],
            ),
          ),
        ),
        _PageBody(
          bottom: true,
          children: [
            Text('AI makes\nthe episode', style: display(56)),
            const SizedBox(height: 14),
            Text(
              'It plans the season, writes the script and gives everyone a face and a '
              'voice.${series == null ? '' : ' This is ${series!.title}, made in the app.'}',
              style: const TextStyle(fontSize: 16.5, height: 1.45),
            ),
          ],
        ),
      ],
    );
  }
}

class _VotePage extends StatefulWidget {
  const _VotePage();

  @override
  State<_VotePage> createState() => _VotePageState();
}

class _VotePageState extends State<_VotePage> with AutomaticKeepAliveClientMixin {
  static const _options = [
    'Emma tells Lily everything',
    'Jack asks for five minutes alone',
    'Lily walks in and asks what happened',
  ];
  int? _picked;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ColoredBox(
      color: kBlush,
      child: _PageBody(
        children: [
          Text('Viewers pick\nwhat’s next', style: display(52, color: kVelvetDeep)),
          const SizedBox(height: 14),
          Text(
            _picked == null
                ? 'Every episode ends on a cliffhanger and a vote. Try one:'
                : 'The option with the most votes becomes the next episode.',
            style: const TextStyle(color: kVelvetDeep, fontSize: 16.5, height: 1.45),
          ),
          const SizedBox(height: 26),
          for (var i = 0; i < _options.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: _picked == i ? kVelvetDeep : const Color(0xFFFBE4EA),
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => setState(() => _picked = i),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 17, 16, 17),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _options[i],
                            style: TextStyle(
                              color: _picked == i ? kBlush : kVelvetDeep,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Icon(Icons.check,
                            size: 22,
                            color: _picked == i ? kBlush : Colors.transparent),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
