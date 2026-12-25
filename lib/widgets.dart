import 'package:flutter/material.dart';
import 'data.dart';
import 'theme.dart';

String statusLabel(EpisodeStatus s) {
  switch (s) {
    case EpisodeStatus.published:
      return 'Published';
    case EpisodeStatus.voting:
      return 'Voting';
    case EpisodeStatus.rendering:
      return 'Generating';
    case EpisodeStatus.locked:
      return 'Locked';
  }
}

Color statusColor(EpisodeStatus s) {
  switch (s) {
    case EpisodeStatus.published:
      return kGreen;
    case EpisodeStatus.voting:
      return kBlush;
    case EpisodeStatus.rendering:
      return kChampagne;
    case EpisodeStatus.locked:
      return kSageDim;
  }
}

/// Small status or genre marker: a coloured dot and the word, no box.
class Tag extends StatelessWidget {
  const Tag(this.label, this.color, {super.key});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
      decoration: BoxDecoration(
        color: kVelvetDeep.withAlpha(170),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class CharacterAvatar extends StatelessWidget {
  const CharacterAvatar(this.character, {super.key, this.radius = 20});
  final Character character;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: radius * 2,
      height: radius * 2,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: character.color,
        shape: BoxShape.circle,
        border: Border.all(color: kVelvetDeep, width: 2),
      ),
      child: Text(
        character.name.isEmpty ? '?' : character.name.substring(0, 1),
        style: display(radius * 1.05, color: kVelvetDeep, weight: FontWeight.w700),
      ),
    );
  }
}

/// Character initials overlapping like a cast line-up.
class CastRow extends StatelessWidget {
  const CastRow(this.cast, {super.key, this.radius = 14});
  final List<Character> cast;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final step = radius * 1.45;
    return SizedBox(
      height: radius * 2,
      width: cast.isEmpty ? 0 : step * (cast.length - 1) + radius * 2,
      child: Stack(
        children: [
          for (var i = 0; i < cast.length; i++)
            Positioned(
              left: step * i,
              child: CharacterAvatar(cast[i], radius: radius),
            ),
        ],
      ),
    );
  }
}

/// A series as a poster: the latest episode's opening still (or the genre's
/// velvet colours), the title in big italic type, cast and episode count.
class SeriesCard extends StatelessWidget {
  const SeriesCard({super.key, required this.series, required this.onTap});
  final Series series;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final published = series.episodes
        .where((e) =>
            e.status == EpisodeStatus.published ||
            e.status == EpisodeStatus.voting)
        .length;
    final voting = series.episodes.any((e) => e.status == EpisodeStatus.voting);
    final making = series.episodes.any((e) => e.status == EpisodeStatus.rendering);
    final poster = series.posterUrl;
    final fallback = PosterArt(series);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Material(
        color: kVelvetLift,
        borderRadius: BorderRadius.circular(26),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: AspectRatio(
            aspectRatio: 4 / 5,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (poster != null)
                  Image.network(poster,
                      fit: BoxFit.cover,
                      alignment: const Alignment(0, -0.3),
                      errorBuilder: (_, __, ___) => fallback)
                else
                  fallback,
                // Fade into velvet so the title always reads.
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0.35, 0.72, 1],
                      colors: [Color(0x00082A26), Color(0xB3082A26), kVelvetDeep],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Tag(series.genre.isEmpty ? 'Drama' : series.genre, kIvory),
                          const Spacer(),
                          if (voting)
                            const Tag('Voting now', kBlush)
                          else if (making)
                            const Tag('New episode coming', kChampagne),
                        ],
                      ),
                      const Spacer(),
                      Text(series.title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: display(40)),
                      const SizedBox(height: 8),
                      Text(series.setting,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: kSage, fontSize: 14)),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          CastRow(series.characters),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              series.characters.map((c) => c.name).join(', '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: kSage, fontSize: 13),
                            ),
                          ),
                          Text(
                            published == 1 ? '1 episode' : '$published episodes',
                            style: const TextStyle(
                                color: kChampagne,
                                fontSize: 13,
                                fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


/// Poster for a series without a picture yet: the genre's velvet colours and the
/// title's first letter, huge and faint, like a title card.
class PosterArt extends StatelessWidget {
  const PosterArt(this.series, {super.key});
  final Series series;

  @override
  Widget build(BuildContext context) {
    final letter = series.title.trim().isEmpty ? 'S' : series.title.trim()[0];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: series.colors,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
      ),
      child: ClipRect(
        child: Align(
          alignment: const Alignment(1.6, -1.15),
          child: Text(letter,
              style: display(420, color: kBlush.withAlpha(38), weight: FontWeight.w700)),
        ),
      ),
    );
  }
}

/// Computer and tablet windows get their own layouts; phones keep theirs.
bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 900;

/// Widest a page's content gets on a computer.
const double kPageWidth = 1120;

/// Side space that keeps a scrolling page's content centred, at most [kPageWidth] wide.
double pageInset(BuildContext context) {
  final side = (MediaQuery.sizeOf(context).width - kPageWidth) / 2;
  return side < 32 ? 32 : side;
}

/// Forms and lists: a readable column in the middle of a wide window.
class ReadingWidth extends StatelessWidget {
  const ReadingWidth({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: child,
        ),
      );
}

/// Lays out children two to a row, all equally wide.
class TwoColumns extends StatelessWidget {
  const TwoColumns({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < children.length; i += 2)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: children[i]),
              const SizedBox(width: 24),
              Expanded(
                child: i + 1 < children.length
                    ? children[i + 1]
                    : const SizedBox.shrink(),
              ),
            ],
          ),
      ],
    );
  }
}

/// A series on a wide screen: a small poster, and beside it what the latest episode
/// is about, which the phone poster has no room for.
class SeriesRowCard extends StatelessWidget {
  const SeriesRowCard({super.key, required this.series, required this.onTap});
  final Series series;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final out = series.episodes
        .where((e) =>
            e.status == EpisodeStatus.published ||
            e.status == EpisodeStatus.voting)
        .toList();
    final latest = out.isEmpty ? null : out.last;
    final voting = out.any((e) => e.status == EpisodeStatus.voting);
    final making = series.episodes.any((e) => e.status == EpisodeStatus.rendering);
    final fallback = PosterArt(series);
    final poster = series.posterUrl;
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Material(
        color: kVelvetLift,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 270,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 190,
                  child: poster == null
                      ? fallback
                      : Image.network(poster,
                          fit: BoxFit.cover,
                          alignment: const Alignment(0, -0.3),
                          errorBuilder: (_, __, ___) => fallback),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 20, 22, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(series.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: display(32)),
                        const SizedBox(height: 6),
                        Text('${series.genre} in ${series.setting}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: kSage, fontSize: 14)),
                        const Spacer(),
                        if (latest != null) ...[
                          Text('Episode ${latest.number}: ${latest.title}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 15)),
                          const SizedBox(height: 4),
                          Text(latest.summary,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: kSage, fontSize: 14, height: 1.4)),
                        ] else
                          const Text('The first episode is not out yet.',
                              style: TextStyle(color: kSage, fontSize: 14)),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            CastRow(series.characters),
                            const Spacer(),
                            if (voting)
                              const Tag('Voting now', kBlush)
                            else if (making)
                              const Tag('New episode coming', kChampagne),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
