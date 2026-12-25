import 'package:flutter/material.dart';

// App data models. All data comes from Supabase (see repository.dart).

class Character {
  const Character(this.name, this.role, this.color);
  final String name;
  final String role;
  final Color color;
}

enum EpisodeStatus { published, voting, rendering, locked }

class Episode {
  const Episode(this.number, this.title, this.summary, this.status,
      {this.pollId, this.id, this.videoUrl});
  final String? id; // database id
  final String? videoUrl; // generated MP4 (null until the worker has made it)
  final String? pollId; // poll at the end of the episode (if any)
  final int number;
  final String title;
  final String summary;
  final EpisodeStatus status;

  /// Opening still saved next to the video (episodes/<series>/<episode>.jpg).
  String? get posterUrl => videoUrl?.replaceFirst(RegExp(r'\.mp4(\?.*)?$'), '.jpg');
}

class PollOption {
  const PollOption(this.id, this.label);
  final String id;
  final String label;
}

class PollInfo {
  const PollInfo({
    required this.id,
    required this.seriesTitle,
    required this.episodeNumber,
    required this.closesAt,
    required this.options,
  });
  final String id;
  final String seriesTitle;
  final int episodeNumber; // episode the poll opened on; the vote decides the next episode
  final DateTime closesAt;
  final List<PollOption> options;
}

class EpisodeCost {
  const EpisodeCost(
      {required this.seriesTitle, required this.number, required this.usd});
  final String seriesTitle;
  final int number;
  final double usd;
}

class JobInfo {
  const JobInfo(
      {required this.type,
      required this.status,
      this.error,
      this.episodeNumber,
      this.updatedAt});
  final String type; // season_plan, script, image, video, voice, assemble, moderation
  final String status; // queued, running, done, failed
  final String? error;
  final int? episodeNumber;
  final DateTime? updatedAt;

  bool get active => status == 'queued' || status == 'running';

  /// One line for the series page, e.g. "Writing episode 2…".
  String get label {
    final ep = episodeNumber == null ? '' : ' $episodeNumber';
    switch (type) {
      case 'season_plan':
        return 'Writing the season plan';
      case 'script':
        return 'Writing episode$ep';
      case 'moderation':
        return 'Checking episode$ep';
      case 'assemble':
        return 'Making the video for episode$ep';
      default:
        return 'Working on episode$ep';
    }
  }
}

class Series {
  const Series({
    required this.id,
    required this.ownerId,
    required this.title,
    required this.genre,
    required this.setting,
    required this.colors,
    required this.characters,
    required this.episodes,
  });
  final String id;
  final String ownerId;
  final String title;
  final String genre;
  final String setting;
  final List<Color> colors;
  final List<Character> characters;
  final List<Episode> episodes;

  /// Poster of the newest episode that has a video.
  String? get posterUrl {
    for (final e in episodes.reversed) {
      if (e.posterUrl != null) return e.posterUrl;
    }
    return null;
  }
}

/// A membership the paywall offers. Prices are shown in the app only: the class demo
/// takes no payment (see supabase/013_membership.sql).
class Plan {
  const Plan(this.id, this.name, this.price, this.period, this.note);
  final String id; // monthly, yearly (checked by the database)
  final String name;
  final String price;
  final String period;
  final String note;
}

const List<Plan> kPlans = [
  Plan('yearly', 'Yearly', r'$29.99', 'a year', r'$2.50 a month'),
  Plan('monthly', 'Monthly', r'$4.99', 'a month', 'Pay month by month'),
];

Plan planById(String? id) =>
    kPlans.firstWhere((p) => p.id == id, orElse: () => kPlans.first);

/// What this viewer may watch (supabase functions my_access and open_episode).
class Access {
  const Access({
    this.account = false,
    this.member = false,
    this.cancelled = false,
    this.plan,
    this.endsAt,
    this.freeTotal = 2,
    this.opened = const {},
    this.allowed = false,
    this.firstTime = false,
    this.enforced = true,
  });

  /// A database without 013_membership.sql: everything stays open, as before.
  const Access.open()
      : this(account: true, member: true, allowed: true, enforced: false);

  factory Access.fromJson(Map<String, dynamic> j) => Access(
        account: j['account'] == true,
        member: j['member'] == true,
        cancelled: j['cancelled'] == true,
        plan: j['plan'] as String?,
        endsAt: j['ends_at'] == null
            ? null
            : DateTime.tryParse(j['ends_at'] as String)?.toLocal(),
        freeTotal: (j['free_total'] as num?)?.toInt() ?? 2,
        opened: {for (final id in (j['opened'] as List? ?? const [])) id as String},
        allowed: j['allowed'] == true,
        firstTime: j['first_time'] == true,
      );

  final bool account; // signed in with an email, not a guest
  final bool member;
  final bool cancelled; // stays a member until endsAt
  final String? plan;
  final DateTime? endsAt;
  final int freeTotal;
  final Set<String> opened; // episodes already opened: they stay open
  final bool allowed; // answer of open_episode
  final bool firstTime; // this call used up a free episode
  final bool enforced;

  int get freeLeft => (freeTotal - opened.length).clamp(0, freeTotal);

  bool canOpen(String? episodeId) =>
      member || freeLeft > 0 || opened.contains(episodeId);
}

/// "2 episodes", "1 episode".
String episodesText(int n) => n == 1 ? '1 episode' : '$n episodes';
