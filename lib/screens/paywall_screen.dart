import 'package:flutter/material.dart';
import '../data.dart';
import '../repository.dart';
import '../theme.dart';
import '../widgets.dart';
import 'login_screen.dart';

/// Opens the paywall over the app; true when the viewer became a member.
Future<bool> showPaywall(BuildContext context, {Series? series}) async {
  final joined = await Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(
      fullscreenDialog: true,
      builder: (_) => PaywallScreen(series: series),
    ),
  );
  return joined ?? false;
}

/// The membership offer. Shown after the intro ([firstVisit], leads to sign-up) and
/// again when the free episodes are used up.
class PaywallScreen extends StatefulWidget {
  const PaywallScreen({super.key, this.series, this.firstVisit = false});

  /// Its poster is the picture; after the free episodes, the series being watched.
  final Series? series;
  final bool firstVisit;

  @override
  State<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends State<PaywallScreen> {
  Plan _plan = kPlans.first;
  bool _busy = false;

  Access get _access => Repo.access.value ?? const Access();

  void _signUp({Plan? plan}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LoginScreen(
          signup: true,
          plan: plan,
          reason: 'Your first ${episodesText(_access.freeTotal)} are free.',
        ),
      ),
    );
  }

  Future<void> _join() async {
    if (widget.firstVisit) return _signUp(plan: _plan);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await Repo.startMembership(_plan.id);
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('You are a member. Every episode is open.')),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      messenger.showSnackBar(SnackBar(content: Text(errText(e))));
    }
  }

  String get _title {
    if (widget.firstVisit) return 'Never miss\nan episode';
    return _access.freeLeft == 0 ? 'The story\ngoes on' : 'Watch\neverything';
  }

  String get _body {
    if (widget.firstVisit || _access.freeLeft > 0) {
      return 'Members watch every episode of every series, and new ones as soon as '
          'they are made.';
    }
    final s = widget.series;
    return 'You have used your ${episodesText(_access.freeTotal)}. Become a member to '
        '${s == null ? 'keep watching' : 'follow ${s.title}'} and every other series.';
  }

  Widget _planRow(Plan p) {
    final on = p == _plan;
    final ink = on ? kVelvetDeep : kIvory;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        selected: on,
        button: true,
        child: Material(
          color: on ? kChampagne : kVelvetLift,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _busy ? null : () => setState(() => _plan = p),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.name,
                            style: TextStyle(
                                color: ink,
                                fontSize: 17,
                                fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(p.note,
                            style: TextStyle(
                                color: on ? kVelvetDeep : kSage, fontSize: 13.5)),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(p.price, style: display(28, color: ink)),
                      Text(p.period,
                          style: TextStyle(
                              color: on ? kVelvetDeep : kSage, fontSize: 13)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    final poster = widget.series?.posterUrl;
    const plain = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF7A2C45), kVelvet],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
      ),
    );
    final fallback = widget.series == null ? plain : PosterArt(widget.series!);
    final panel = Column(
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        tooltip: widget.firstVisit ? 'Back' : 'Close',
                        icon: Icon(widget.firstVisit ? Icons.arrow_back : Icons.close),
                        onPressed: () => Navigator.of(context).pop(false),
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        reverse: true, // keeps the plans next to the button
                        padding: const EdgeInsets.fromLTRB(24, 12, 24, 6),
                        children: [
                          for (final p in kPlans.reversed) _planRow(p),
                          const SizedBox(height: 14),
                          Text(_body,
                              style: const TextStyle(fontSize: 16, height: 1.45)),
                          const SizedBox(height: 12),
                          Text(_title, style: display(52)),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 6, 24, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          FilledButton(
                            onPressed: _busy ? null : _join,
                            child: _busy
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(strokeWidth: 2.5),
                                  )
                                : Text('Start ${_plan.name.toLowerCase()} membership'),
                          ),
                          TextButton(
                            onPressed: _busy
                                ? null
                                : widget.firstVisit
                                    ? _signUp
                                    : () => Navigator.of(context).pop(false),
                            child: Text(widget.firstVisit
                                ? 'Start with ${episodesText(_access.freeTotal)} free'
                                : 'Not now'),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Class demo: no card is asked and nothing is charged. '
                            'Cancel any time from Profile.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: kSage, fontSize: 12.5, height: 1.4),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
    final picture = poster != null
        ? Image.network(poster,
            fit: BoxFit.cover,
            alignment: const Alignment(0, -0.3),
            errorBuilder: (_, __, ___) => fallback)
        : fallback;
    if (isWide(context)) {
      return Scaffold(
        body: Row(
          children: [
            Expanded(child: SizedBox(height: double.infinity, child: picture)),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520, maxHeight: 720),
                  child: panel,
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      body: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: height * 0.5,
            child: Stack(
              fit: StackFit.expand,
              children: [
                picture,
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0, 0.4, 1],
                      colors: [Color(0x55082A26), Color(0x330C3B35), kVelvet],
                    ),
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: panel,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
