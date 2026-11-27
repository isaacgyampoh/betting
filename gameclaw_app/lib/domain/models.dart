/// The app's own view of football, independent of whatever a provider happens to return.
///
/// Two rules run through all of it:
///
/// 1. Missing is not zero. A competition that publishes no shot counts and a match with genuinely
///    zero shots are different facts, and a product that shows "0" for both is lying. Anything a
///    provider may not supply is nullable, and the UI is required to handle null as "not published"
///    rather than as a number.
/// 2. Nothing is derived here. These are the numbers as reported; anything calculated belongs in a
///    repository or a view model where it can be labelled as such.
library;

enum MatchStatus { scheduled, live, halfTime, finished, postponed, cancelled, unknown }

/// A live status short enough for the clock column on a fixture row.
///
/// That column is sized for `90'`. The server sends either a minute or, when the ball is not in
/// play, the provider's own phrase - "Halftime", "Match Suspended" - and those were being ellipsed
/// to "Half…", which reads as a rendering bug rather than as a status.
///
/// A phrase that is not recognised is returned unchanged rather than abbreviated on a guess. It
/// will still ellipse, but a truncated real status is honest in a way an invented initialism is
/// not: "MI" could be anything, and nobody could tell it was wrong.
String shortLiveLabel(String label) {
  final trimmed = label.trim();
  if (trimmed.isEmpty) return trimmed;
  // Already a minute, with or without the prime.
  if (RegExp(r"^\d+'?$").hasMatch(trimmed)) return trimmed;
  return switch (trimmed.toLowerCase()) {
    'halftime' || 'half time' => 'HT',
    'break time' => 'BRK',
    'extra time' => 'ET',
    'penalty in progress' || 'penalties' => 'PENS',
    'match suspended' => 'SUSP',
    'match interrupted' => 'INT',
    'first half' => '1H',
    'second half' => '2H',
    _ => trimmed,
  };
}

extension MatchStatusX on MatchStatus {
  bool get isLive => this == MatchStatus.live || this == MatchStatus.halfTime;
  bool get isDone => this == MatchStatus.finished;

  static MatchStatus parse(String? raw) => switch (raw?.toUpperCase()) {
    'LIVE' => MatchStatus.live,
    'HT' || 'HALFTIME' || 'HALF_TIME' => MatchStatus.halfTime,
    'FINISHED' || 'FT' => MatchStatus.finished,
    'SCHEDULED' || 'NS' => MatchStatus.scheduled,
    'POSTPONED' => MatchStatus.postponed,
    'CANCELLED' || 'CANCELED' => MatchStatus.cancelled,
    _ => MatchStatus.unknown,
  };
}

class Team {
  const Team({required this.id, required this.name, this.logoUrl});
  final int id;
  final String name;
  final String? logoUrl;

  factory Team.fromJson(Map<String, dynamic> json) => Team(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: json['name'] as String? ?? '',
    logoUrl: json['logo'] as String?,
  );
}

class Competition {
  const Competition({
    required this.id,
    required this.name,
    required this.country,
    this.logoUrl,
    this.season,
  });
  final int id;
  final String name;
  final String country;
  final String? logoUrl;
  final int? season;

  factory Competition.fromJson(Map<String, dynamic> json) => Competition(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: json['name'] as String? ?? '',
    country: json['country'] as String? ?? '',
    logoUrl: json['logo'] as String?,
    season: (json['season'] as num?)?.toInt(),
  );
}

/// What a competition's season actually publishes.
///
/// Carried alongside the data rather than inferred from it, because an empty list is ambiguous:
/// a match with no events yet and a competition that never publishes events look identical until
/// something says which it is.
class Coverage {
  const Coverage({
    required this.events,
    required this.lineups,
    required this.statistics,
    required this.playerStats,
    required this.standings,
  });

  final bool events;
  final bool lineups;
  final bool statistics;
  final bool playerStats;
  final bool standings;

  factory Coverage.fromJson(Map<String, dynamic> json) => Coverage(
    events: json['events'] == true,
    lineups: json['lineups'] == true,
    statistics: json['statistics'] == true,
    playerStats: json['playerStats'] == true,
    standings: json['standings'] == true,
  );
}

class Fixture {
  const Fixture({
    required this.id,
    required this.kickoffUtc,
    required this.status,
    required this.statusLabel,
    required this.competition,
    required this.home,
    required this.away,
    this.homeGoals,
    this.awayGoals,
    this.halfTimeHome,
    this.halfTimeAway,
  });

  final int id;
  final DateTime kickoffUtc;
  final MatchStatus status;

  /// The provider's own wording for the state - "Match Finished", "62'". Shown as given rather
  /// than re-worded, so the app never claims a state the provider did not.
  final String statusLabel;

  final Competition competition;
  final Team home;
  final Team away;

  /// Null before kick-off, and null for a match whose score is not published. Never defaulted to 0.
  final int? homeGoals;
  final int? awayGoals;
  final int? halfTimeHome;
  final int? halfTimeAway;

  bool get hasScore => homeGoals != null && awayGoals != null;

  factory Fixture.fromJson(Map<String, dynamic> json) {
    final goals = json['goals'] as Map<String, dynamic>? ?? const {};
    final half = json['halftime'] as Map<String, dynamic>?;
    return Fixture(
      id: (json['id'] as num?)?.toInt() ?? 0,
      kickoffUtc: DateTime.parse(json['kickoffAt'] as String).toUtc(),
      status: MatchStatusX.parse(json['status'] as String?),
      statusLabel: json['statusLabel'] as String? ?? '',
      competition: Competition.fromJson(json['league'] as Map<String, dynamic>? ?? const {}),
      home: Team.fromJson(json['home'] as Map<String, dynamic>? ?? const {}),
      away: Team.fromJson(json['away'] as Map<String, dynamic>? ?? const {}),
      homeGoals: (goals['home'] as num?)?.toInt(),
      awayGoals: (goals['away'] as num?)?.toInt(),
      halfTimeHome: (half?['home'] as num?)?.toInt(),
      halfTimeAway: (half?['away'] as num?)?.toInt(),
    );
  }
}

enum MatchEventType {
  goal,
  ownGoal,
  penalty,
  penaltyMissed,
  yellow,
  secondYellow,
  red,
  substitution,
  varReview,
  unknown,
}

class MatchEvent {
  const MatchEvent({
    required this.minute,
    required this.isHome,
    required this.type,
    this.extra,
    this.player,
    this.other,
    required this.detail,
  });

  final int minute;

  /// Added time inside the minute: 45+2 is minute 45, extra 2.
  final int? extra;
  final bool isHome;
  final MatchEventType type;
  final String? player;

  /// The assisting player on a goal, or the player coming on in a substitution.
  final String? other;

  /// The provider's own wording, kept so an event we do not model still reads correctly.
  final String detail;

  String get minuteLabel => extra == null ? "$minute'" : "$minute+$extra'";

  /// What to put on the line.
  ///
  /// The player's name when the provider gave one. Many competitions do not - they report that a
  /// goal happened and by which side, and nothing more - and falling through to [detail] then puts
  /// the provider's internal wording on screen: a timeline reading "Normal Goal, Normal Goal" looks
  /// like a bug rather than like two goals. So an event we model gets our own plain wording, and
  /// only an event we do not model falls back to what the provider called it.
  String get label {
    final named = player;
    if (named != null && named.isNotEmpty) return named;
    return switch (type) {
      MatchEventType.goal => 'Goal',
      MatchEventType.ownGoal => 'Own goal',
      MatchEventType.penalty => 'Penalty scored',
      MatchEventType.penaltyMissed => 'Penalty missed',
      MatchEventType.yellow => 'Yellow card',
      MatchEventType.secondYellow => 'Second yellow',
      MatchEventType.red => 'Red card',
      MatchEventType.substitution => 'Substitution',
      MatchEventType.varReview => 'VAR review',
      MatchEventType.unknown => detail.isEmpty ? 'Unknown event' : detail,
    };
  }

  factory MatchEvent.fromJson(Map<String, dynamic> json) => MatchEvent(
    minute: (json['minute'] as num?)?.toInt() ?? 0,
    extra: (json['extra'] as num?)?.toInt(),
    isHome: json['side'] == 'HOME',
    type: switch (json['type'] as String?) {
      'GOAL' => MatchEventType.goal,
      'OWN_GOAL' => MatchEventType.ownGoal,
      'PENALTY' => MatchEventType.penalty,
      'PENALTY_MISSED' => MatchEventType.penaltyMissed,
      'YELLOW' => MatchEventType.yellow,
      'SECOND_YELLOW' => MatchEventType.secondYellow,
      'RED' => MatchEventType.red,
      'SUBSTITUTION' => MatchEventType.substitution,
      'VAR' => MatchEventType.varReview,
      _ => MatchEventType.unknown,
    },
    player: json['player'] as String?,
    other: json['other'] as String?,
    detail: json['detail'] as String? ?? '',
  );
}

enum FormResult { win, draw, loss }

extension FormResultX on FormResult {
  String get letter => switch (this) {
    FormResult.win => 'W',
    FormResult.draw => 'D',
    FormResult.loss => 'L',
  };

  static FormResult parse(String? raw) => switch (raw?.toUpperCase()) {
    'W' => FormResult.win,
    'L' => FormResult.loss,
    _ => FormResult.draw,
  };
}

class FormGame {
  const FormGame({
    required this.fixture,
    required this.result,
    required this.goalsFor,
    required this.goalsAgainst,
    required this.wasHome,
  });

  final Fixture fixture;
  final FormResult result;
  final int goalsFor;
  final int goalsAgainst;
  final bool wasHome;

  factory FormGame.fromJson(Map<String, dynamic> json) => FormGame(
    fixture: Fixture.fromJson(json['match'] as Map<String, dynamic>),
    result: FormResultX.parse(json['result'] as String?),
    goalsFor: (json['goalsFor'] as num?)?.toInt() ?? 0,
    goalsAgainst: (json['goalsAgainst'] as num?)?.toInt() ?? 0,
    wasHome: json['wasHome'] == true,
  );
}

/// A team's recent record.
///
/// Rates are fractions the server computed over [played] games, not percentages, and they are only
/// worth showing alongside that number: "60% both teams scored" means something different over ten
/// games than over three, and the screen shows the sample so the reader can tell.
class TeamForm {
  const TeamForm({required this.team, required this.games, required this.summary});

  final Team team;
  final List<FormGame> games;
  final FormSummary summary;

  factory TeamForm.fromJson(Map<String, dynamic> json) => TeamForm(
    team: Team.fromJson(json['team'] as Map<String, dynamic>? ?? const {}),
    games: (json['matches'] as List<dynamic>? ?? const [])
        .map((m) => FormGame.fromJson(m as Map<String, dynamic>))
        .toList(growable: false),
    summary: FormSummary.fromJson(json['summary'] as Map<String, dynamic>? ?? const {}),
  );
}

class FormSummary {
  const FormSummary({
    required this.played,
    required this.won,
    required this.drawn,
    required this.lost,
    required this.goalsFor,
    required this.goalsAgainst,
    required this.bttsRate,
    required this.over25Rate,
  });

  final int played;
  final int won;
  final int drawn;
  final int lost;
  final int goalsFor;
  final int goalsAgainst;

  /// Fraction of [played] in which both teams scored.
  final double bttsRate;

  /// Fraction of [played] with three or more goals.
  final double over25Rate;

  factory FormSummary.fromJson(Map<String, dynamic> json) => FormSummary(
    played: (json['played'] as num?)?.toInt() ?? 0,
    won: (json['won'] as num?)?.toInt() ?? 0,
    drawn: (json['drawn'] as num?)?.toInt() ?? 0,
    lost: (json['lost'] as num?)?.toInt() ?? 0,
    goalsFor: (json['goalsFor'] as num?)?.toInt() ?? 0,
    goalsAgainst: (json['goalsAgainst'] as num?)?.toInt() ?? 0,
    bttsRate: (json['bttsRate'] as num?)?.toDouble() ?? 0,
    over25Rate: (json['over25Rate'] as num?)?.toDouble() ?? 0,
  );
}

/// A block of a table.
///
/// Some competitions are played in groups, and the provider hands them over as one flat list with
/// every row carrying the same group name - the four-group Australian Championship arrives as
/// sixteen rows labelled "Australian Championship", with the rank running 1-4 four times over.
/// Rendered as one table that reads as broken.
///
/// The split is recoverable: a rank lower than the one before it is a new group, which is what a
/// reset means. The names are not, so none are invented - the blocks are shown unnamed and the
/// screen says why.
class StandingsBlock {
  const StandingsBlock(this.rows);
  final List<StandingRow> rows;

  /// Splits [rows] wherever the rank stops increasing.
  static List<StandingsBlock> split(List<StandingRow> rows) {
    if (rows.isEmpty) return const [];
    final blocks = <List<StandingRow>>[[]];
    for (final row in rows) {
      final current = blocks.last;
      if (current.isNotEmpty && row.rank <= current.last.rank) blocks.add([]);
      blocks.last.add(row);
    }
    return [for (final block in blocks) StandingsBlock(block)];
  }
}

class StandingRow {
  const StandingRow({
    required this.rank,
    required this.team,
    required this.played,
    required this.won,
    required this.drawn,
    required this.lost,
    required this.goalsFor,
    required this.goalsAgainst,
    required this.points,
  });

  final int rank;
  final Team team;
  final int played;
  final int won;
  final int drawn;
  final int lost;
  final int goalsFor;
  final int goalsAgainst;
  final int points;

  int get goalDifference => goalsFor - goalsAgainst;

  factory StandingRow.fromJson(Map<String, dynamic> json) => StandingRow(
    rank: (json['rank'] as num?)?.toInt() ?? 0,
    team: Team.fromJson(json['team'] as Map<String, dynamic>? ?? const {}),
    played: (json['played'] as num?)?.toInt() ?? 0,
    won: (json['won'] as num?)?.toInt() ?? 0,
    drawn: (json['drawn'] as num?)?.toInt() ?? 0,
    lost: (json['lost'] as num?)?.toInt() ?? 0,
    goalsFor: (json['goalsFor'] as num?)?.toInt() ?? 0,
    goalsAgainst: (json['goalsAgainst'] as num?)?.toInt() ?? 0,
    points: (json['points'] as num?)?.toInt() ?? 0,
  );
}

/// A club or national side, beyond the id and crest a fixture carries.
class TeamProfile {
  const TeamProfile({
    required this.id,
    required this.name,
    this.logoUrl,
    this.code,
    this.country,
    this.founded,
    this.national = false,
    this.venueName,
    this.venueCity,
    this.venueCapacity,
  });

  final int id;
  final String name;
  final String? logoUrl;

  /// Three-letter code, when the provider has one.
  final String? code;
  final String? country;
  final int? founded;

  /// A national side has no club squad and no league table in the usual sense.
  final bool national;
  final String? venueName;
  final String? venueCity;
  final int? venueCapacity;

  Team get asTeam => Team(id: id, name: name, logoUrl: logoUrl);

  factory TeamProfile.fromJson(Map<String, dynamic> json) {
    final venue = json['venue'] as Map<String, dynamic>?;
    return TeamProfile(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? '',
      logoUrl: json['logo'] as String?,
      code: json['code'] as String?,
      country: json['country'] as String?,
      founded: (json['founded'] as num?)?.toInt(),
      national: json['national'] == true,
      venueName: venue?['name'] as String?,
      venueCity: venue?['city'] as String?,
      venueCapacity: (venue?['capacity'] as num?)?.toInt(),
    );
  }
}

class SquadPlayer {
  const SquadPlayer({required this.name, this.number, this.position, this.age, this.photoUrl});

  final String name;
  final int? number;

  /// The provider's own wording: Goalkeeper, Defender, Midfielder, Attacker.
  final String? position;
  final int? age;
  final String? photoUrl;

  factory SquadPlayer.fromJson(Map<String, dynamic> json) => SquadPlayer(
    name: json['name'] as String? ?? '',
    number: (json['number'] as num?)?.toInt(),
    position: json['position'] as String?,
    age: (json['age'] as num?)?.toInt(),
    photoUrl: json['photo'] as String?,
  );
}

/// Everything a team page shows, in one response.
class TeamPage {
  const TeamPage({
    required this.team,
    required this.recent,
    required this.upcoming,
    required this.form,
    required this.squad,
    required this.unavailable,
  });

  final TeamProfile team;

  /// Most recent first.
  final List<Fixture> recent;
  final List<Fixture> upcoming;
  final TeamForm? form;

  /// Empty for a national side between tournaments, and for competitions the provider carries no
  /// squad for. Absent, not a team with no players.
  final List<SquadPlayer> squad;

  /// Sections the provider had nothing for, so the page says which rather than showing a blank.
  final List<String> unavailable;

  factory TeamPage.fromJson(Map<String, dynamic> json) => TeamPage(
    team: TeamProfile.fromJson(json['team'] as Map<String, dynamic>? ?? const {}),
    recent: (json['recent'] as List<dynamic>? ?? const [])
        .map((f) => Fixture.fromJson(f as Map<String, dynamic>))
        .toList(growable: false),
    upcoming: (json['upcoming'] as List<dynamic>? ?? const [])
        .map((f) => Fixture.fromJson(f as Map<String, dynamic>))
        .toList(growable: false),
    form: json['form'] == null ? null : TeamForm.fromJson(json['form'] as Map<String, dynamic>),
    squad: (json['squad'] as List<dynamic>? ?? const [])
        .map((p) => SquadPlayer.fromJson(p as Map<String, dynamic>))
        .toList(growable: false),
    unavailable: (json['unavailable'] as List<dynamic>? ?? const []).cast<String>(),
  );
}

/// A competition in the catalogue, with what its current season actually carries.
class CompetitionSummary {
  const CompetitionSummary({
    required this.id,
    required this.name,
    required this.country,
    required this.type,
    this.logoUrl,
    this.flagUrl,
    this.season,
    this.coverage,
  });

  final int id;
  final String name;
  final String country;

  /// "League" or "Cup". A cup has no table, which is why a competition page must know.
  final String type;
  final String? logoUrl;
  final String? flagUrl;
  final int? season;
  final Coverage? coverage;

  bool get isCup => type.toLowerCase() == 'cup';

  factory CompetitionSummary.fromJson(Map<String, dynamic> json) => CompetitionSummary(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: json['name'] as String? ?? '',
    country: json['country'] as String? ?? '',
    type: json['type'] as String? ?? 'League',
    logoUrl: json['logo'] as String?,
    flagUrl: json['flag'] as String?,
    season: (json['season'] as num?)?.toInt(),
    coverage: json['coverage'] == null
        ? null
        : Coverage.fromJson(json['coverage'] as Map<String, dynamic>),
  );
}

class CompetitionCountry {
  const CompetitionCountry({required this.name, required this.competitions, this.flagUrl});

  final String name;
  final int competitions;
  final String? flagUrl;

  factory CompetitionCountry.fromJson(Map<String, dynamic> json) => CompetitionCountry(
    name: json['name'] as String? ?? '',
    competitions: (json['competitions'] as num?)?.toInt() ?? 0,
    flagUrl: json['flag'] as String?,
  );
}

/// A page of the competition catalogue, with every country alongside it.
class CompetitionDirectory {
  const CompetitionDirectory({
    required this.countries,
    required this.competitions,
    required this.total,
  });

  final List<CompetitionCountry> countries;
  final List<CompetitionSummary> competitions;

  /// How many matched before paging, so a trimmed list can say so.
  final int total;

  factory CompetitionDirectory.fromJson(Map<String, dynamic> json) => CompetitionDirectory(
    countries: (json['countries'] as List<dynamic>? ?? const [])
        .map((c) => CompetitionCountry.fromJson(c as Map<String, dynamic>))
        .toList(growable: false),
    competitions: (json['competitions'] as List<dynamic>? ?? const [])
        .map((c) => CompetitionSummary.fromJson(c as Map<String, dynamic>))
        .toList(growable: false),
    total: (json['total'] as num?)?.toInt() ?? 0,
  );
}

/// A competition's own page: what it is, and its table when it has one.
class CompetitionPage {
  const CompetitionPage({required this.competition, required this.standings});

  final CompetitionSummary competition;

  /// Null for a cup, for a season that has not started, and for a competition whose coverage says
  /// it has no table - three different reasons the page tells apart.
  final List<StandingRow>? standings;

  factory CompetitionPage.fromJson(Map<String, dynamic> json) => CompetitionPage(
    competition: CompetitionSummary.fromJson(
      json['competition'] as Map<String, dynamic>? ?? const {},
    ),
    standings: json['standings'] == null
        ? null
        : (json['standings'] as List<dynamic>)
              .map((r) => StandingRow.fromJson(r as Map<String, dynamic>))
              .toList(growable: false),
  );
}

/// One side's team statistics, as the provider reported them.
///
/// Every field is nullable and every null means "not reported", never zero. A competition that
/// carries no statistics returns none at all, which is why [Coverage.statistics] travels with the
/// match: an empty list and a competition that never publishes are different facts.
class TeamStatistics {
  const TeamStatistics({
    required this.team,
    this.possession,
    this.shotsTotal,
    this.shotsOnGoal,
    this.shotsOffGoal,
    this.shotsBlocked,
    this.corners,
    this.offsides,
    this.fouls,
    this.yellowCards,
    this.redCards,
    this.saves,
    this.passesTotal,
    this.passesAccurate,
    this.expectedGoals,
  });

  final Team team;

  /// Percentage of the ball, 0-100.
  final int? possession;
  final int? shotsTotal;
  final int? shotsOnGoal;
  final int? shotsOffGoal;
  final int? shotsBlocked;
  final int? corners;
  final int? offsides;
  final int? fouls;
  final int? yellowCards;
  final int? redCards;
  final int? saves;
  final int? passesTotal;
  final int? passesAccurate;

  /// Expected goals, on the few competitions that carry them.
  final double? expectedGoals;

  factory TeamStatistics.fromJson(Map<String, dynamic> json) => TeamStatistics(
    team: Team.fromJson(json['team'] as Map<String, dynamic>? ?? const {}),
    possession: (json['possession'] as num?)?.round(),
    shotsTotal: (json['shotsTotal'] as num?)?.toInt(),
    shotsOnGoal: (json['shotsOnGoal'] as num?)?.toInt(),
    shotsOffGoal: (json['shotsOffGoal'] as num?)?.toInt(),
    shotsBlocked: (json['shotsBlocked'] as num?)?.toInt(),
    corners: (json['corners'] as num?)?.toInt(),
    offsides: (json['offsides'] as num?)?.toInt(),
    fouls: (json['fouls'] as num?)?.toInt(),
    yellowCards: (json['yellowCards'] as num?)?.toInt(),
    redCards: (json['redCards'] as num?)?.toInt(),
    saves: (json['saves'] as num?)?.toInt(),
    passesTotal: (json['passesTotal'] as num?)?.toInt(),
    passesAccurate: (json['passesAccurate'] as num?)?.toInt(),
    expectedGoals: (json['expectedGoals'] as num?)?.toDouble(),
  );
}

class LineupPlayer {
  const LineupPlayer({required this.name, this.number, this.position, this.grid});

  final String name;
  final int? number;

  /// The provider's position letter: G, D, M, F.
  final String? position;

  /// Where the provider places the player, as "row:column" counting out from the goalkeeper.
  /// Null for substitutes, and for competitions that give a lineup without positions - a pitch
  /// view has to handle that rather than guess a shape.
  final String? grid;

  /// The row this player stands in, 1 being the goalkeeper. Null when ungridded.
  int? get row => _part(0);

  /// Position across that row, 1 being one touchline.
  int? get column => _part(1);

  int? _part(int index) {
    final parts = grid?.split(':');
    if (parts == null || parts.length != 2) return null;
    return int.tryParse(parts[index]);
  }

  factory LineupPlayer.fromJson(Map<String, dynamic> json) => LineupPlayer(
    name: json['name'] as String? ?? '',
    number: (json['number'] as num?)?.toInt(),
    position: json['position'] as String?,
    grid: json['grid'] as String?,
  );
}

class Lineup {
  const Lineup({
    required this.team,
    required this.formation,
    required this.coach,
    required this.startXI,
    required this.substitutes,
  });

  final Team team;

  /// e.g. "4-2-3-1". Null when the provider does not say, and then nothing invents one.
  final String? formation;
  final String? coach;
  final List<LineupPlayer> startXI;
  final List<LineupPlayer> substitutes;

  /// True when every starter has a grid position, which is what a pitch view needs. A lineup
  /// without them is still a real lineup and is shown as a list.
  bool get canDrawPitch =>
      startXI.isNotEmpty && startXI.every((p) => p.row != null && p.column != null);

  factory Lineup.fromJson(Map<String, dynamic> json) => Lineup(
    team: Team.fromJson(json['team'] as Map<String, dynamic>? ?? const {}),
    formation: json['formation'] as String?,
    coach: json['coach'] as String?,
    startXI: (json['startXI'] as List<dynamic>? ?? const [])
        .map((p) => LineupPlayer.fromJson(p as Map<String, dynamic>))
        .toList(growable: false),
    substitutes: (json['substitutes'] as List<dynamic>? ?? const [])
        .map((p) => LineupPlayer.fromJson(p as Map<String, dynamic>))
        .toList(growable: false),
  );
}

/// A fixture with everything the match centre shows, and an explicit record of what is missing.
class MatchDetail {
  const MatchDetail({
    required this.fixture,
    required this.events,
    required this.coverage,
    required this.unavailable,
    required this.fetchedAt,
    this.homeForm,
    this.awayForm,
    this.headToHead = const [],
    this.standings,
    this.statistics = const [],
    this.lineups = const [],
    this.busy = false,
  });

  final Fixture fixture;
  final List<MatchEvent> events;

  /// Null when the provider's plan did not return form for this competition.
  final TeamForm? homeForm;
  final TeamForm? awayForm;

  /// Previous meetings, most recent first. Empty when there are none on record.
  final List<Fixture> headToHead;

  /// The table. Null for a cup or a friendly, which have none.
  final List<StandingRow>? standings;

  /// Team statistics, home side first. Empty on a competition that carries none.
  final List<TeamStatistics> statistics;

  /// Line-ups, home side first. Empty on a competition that carries none.
  final List<Lineup> lineups;

  /// Some sections hit the provider's per-minute limit. A refresh shortly will fill them, and
  /// saying so is better than showing a gap that looks permanent.
  final bool busy;

  /// Null when the provider did not say what this competition carries.
  final Coverage? coverage;

  /// Sections the provider's plan did not return this time - a temporary gap, as distinct from a
  /// competition that never publishes them.
  final List<String> unavailable;

  /// When this was read. Shown on screen, so cached data is never passed off as current.
  final DateTime fetchedAt;

  factory MatchDetail.fromJson(Map<String, dynamic> json, {DateTime? fetchedAt}) {
    final form = json['form'] as Map<String, dynamic>?;
    return MatchDetail(
      fixture: Fixture.fromJson(json['match'] as Map<String, dynamic>),
      events: (json['events'] as List<dynamic>? ?? const [])
          .map((e) => MatchEvent.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      coverage: json['coverage'] == null
          ? null
          : Coverage.fromJson(json['coverage'] as Map<String, dynamic>),
      unavailable: (json['unavailable'] as List<dynamic>? ?? const []).cast<String>(),
      fetchedAt: fetchedAt ?? DateTime.now().toUtc(),
      homeForm: form?['home'] == null
          ? null
          : TeamForm.fromJson(form!['home'] as Map<String, dynamic>),
      awayForm: form?['away'] == null
          ? null
          : TeamForm.fromJson(form!['away'] as Map<String, dynamic>),
      headToHead: (json['h2h'] as List<dynamic>? ?? const [])
          .map((m) => Fixture.fromJson(m as Map<String, dynamic>))
          .toList(growable: false),
      standings: json['standings'] == null
          ? null
          : (json['standings'] as List<dynamic>)
                .map((r) => StandingRow.fromJson(r as Map<String, dynamic>))
                .toList(growable: false),
      statistics: (json['statistics'] as List<dynamic>? ?? const [])
          .map((s) => TeamStatistics.fromJson(s as Map<String, dynamic>))
          .toList(growable: false),
      lineups: (json['lineups'] as List<dynamic>? ?? const [])
          .map((l) => Lineup.fromJson(l as Map<String, dynamic>))
          .toList(growable: false),
      busy: json['busy'] == true,
    );
  }
}

/// A day's fixtures, grouped by competition the way the server ordered them.
///
/// The grouping is the server's decision, not the app's: it knows which competitions matter and
/// caps a day's list at a size a phone can actually render. [total] and [shown] are kept so the
/// screen can say "150 of 1,284" rather than implying the day had 150 games.
/// A fixture the day leads with, and the reason it was chosen.
///
/// The reason is always the competition. Nothing here claims a fixture is important - the data
/// has no way to know that - only that it is in a competition we rank highly, which is an
/// editorial judgement the app states rather than dresses up as a measurement.
class FeaturedFixture {
  const FeaturedFixture({required this.fixture, required this.reason});

  final Fixture fixture;
  final String reason;

  factory FeaturedFixture.fromJson(Map<String, dynamic> json) => FeaturedFixture(
    fixture: Fixture.fromJson(json['match'] as Map<String, dynamic>),
    reason: json['reason'] as String? ?? '',
  );
}

class MatchDay {
  const MatchDay({
    required this.date,
    required this.groups,
    required this.featured,
    required this.total,
    required this.shown,
  });

  final String date;
  final List<LeagueGroup> groups;

  /// Empty on a day with nothing from a ranked competition, and the section then does not appear.
  final List<FeaturedFixture> featured;

  /// Fixtures played that day, which is usually far more than [shown].
  final int total;
  final int shown;

  bool get isTrimmed => total > shown;

  factory MatchDay.fromJson(Map<String, dynamic> json) => MatchDay(
    date: json['date'] as String? ?? '',
    groups: (json['groups'] as List<dynamic>? ?? const [])
        .map((g) => LeagueGroup.fromJson(g as Map<String, dynamic>))
        .toList(growable: false),
    featured: (json['featured'] as List<dynamic>? ?? const [])
        .map((f) => FeaturedFixture.fromJson(f as Map<String, dynamic>))
        .toList(growable: false),
    total: (json['total'] as num?)?.toInt() ?? 0,
    shown: (json['shown'] as num?)?.toInt() ?? 0,
  );
}

class LeagueGroup {
  const LeagueGroup({required this.competition, required this.fixtures});
  final Competition competition;
  final List<Fixture> fixtures;

  factory LeagueGroup.fromJson(Map<String, dynamic> json) => LeagueGroup(
    competition: Competition.fromJson(json['league'] as Map<String, dynamic>? ?? const {}),
    fixtures: (json['matches'] as List<dynamic>? ?? const [])
        .map((m) => Fixture.fromJson(m as Map<String, dynamic>))
        .toList(growable: false),
  );
}

enum PickStatus { pending, won, lost, voided }

extension PickStatusX on PickStatus {
  bool get isSettled => this == PickStatus.won || this == PickStatus.lost;

  static PickStatus parse(String? raw) => switch (raw?.toUpperCase()) {
    'WON' => PickStatus.won,
    'LOST' => PickStatus.lost,
    'VOID' => PickStatus.voided,
    _ => PickStatus.pending,
  };
}

/// One leg of a published slip.
class PickLeg {
  const PickLeg({
    required this.position,
    required this.home,
    required this.away,
    required this.competition,
    required this.kickoffUtc,
    required this.marketLabel,
    required this.pickLabel,
    required this.odds,
    required this.reason,
    required this.status,
    required this.resultText,
  });

  final int position;
  final String home;
  final String away;
  final String? competition;
  final DateTime kickoffUtc;
  final String marketLabel;
  final String pickLabel;
  final double odds;

  /// Why this leg was chosen, in the server's own words. Shown in full - a truncated reason is
  /// how a researched pick starts looking like a guess.
  final String reason;
  final PickStatus status;

  /// How it actually finished, once it has.
  final String? resultText;

  factory PickLeg.fromJson(Map<String, dynamic> json) => PickLeg(
    position: (json['position'] as num?)?.toInt() ?? 0,
    home: json['home'] as String? ?? '',
    away: json['away'] as String? ?? '',
    competition: json['competition'] as String?,
    kickoffUtc: DateTime.parse(json['kickoffAt'] as String).toUtc(),
    marketLabel: json['marketLabel'] as String? ?? '',
    pickLabel: json['pickLabel'] as String? ?? '',
    odds: (json['odds'] as num?)?.toDouble() ?? 0,
    reason: json['reason'] as String? ?? '',
    status: PickStatusX.parse(json['status'] as String?),
    resultText: json['resultText'] as String?,
  );
}

/// A published slip.
///
/// [unlocked] is false when the viewer's plan does not include picks, and the legs then arrive
/// empty. The screen shows the header and says what is behind the plan rather than rendering an
/// empty slip, and nothing is invented to fill the gap.
class DailyPick {
  const DailyPick({
    required this.id,
    required this.forDate,
    required this.target,
    required this.totalOdds,
    required this.confidence,
    required this.chance,
    required this.status,
    required this.legs,
    required this.unlocked,
  });

  final String id;
  final String forDate;

  /// The odds this slip was built to reach - the user picks a target, not a number of games.
  final int target;
  final double totalOdds;
  final String confidence;

  /// An estimated chance in words, as the server phrased it. Never presented as a certainty.
  final String chance;
  final PickStatus status;
  final List<PickLeg> legs;
  final bool unlocked;

  factory DailyPick.fromJson(Map<String, dynamic> json) => DailyPick(
    id: json['id'] as String? ?? '',
    forDate: json['forDate'] as String? ?? '',
    target: (json['target'] as num?)?.toInt() ?? 0,
    totalOdds: (json['totalOdds'] as num?)?.toDouble() ?? 0,
    confidence: json['confidence'] as String? ?? '',
    chance: json['chance'] as String? ?? '',
    status: PickStatusX.parse(json['status'] as String?),
    legs: (json['legs'] as List<dynamic>? ?? const [])
        .map((l) => PickLeg.fromJson(l as Map<String, dynamic>))
        .toList(growable: false),
    unlocked: json['unlocked'] == true,
  );
}

/// The published record, losses included.
///
/// [winRate] and [roi] are null until something has settled, because a rate over zero settled
/// picks is not 0% - it is not a number yet.
/// Which slice of the published record is being shown.
enum RecordWindow {
  all('all', 'All time'),
  last30('30d', 'Last 30 days');

  const RecordWindow(this.query, this.label);
  final String query;
  final String label;
}

class TrackRecord {
  const TrackRecord({
    required this.window,
    required this.smallSample,
    required this.total,
    required this.won,
    required this.lost,
    required this.pending,
    required this.winRate,
    required this.roi,
    required this.picks,
  });

  final RecordWindow window;

  /// True when there are settled picks, but too few for the rates to mean much. The screen says
  /// so rather than letting a small number sit next to a lifetime figure looking authoritative.
  final bool smallSample;

  final int total;
  final int won;
  final int lost;
  final int pending;
  final double? winRate;
  final double? roi;
  final List<DailyPick> picks;

  int get settled => won + lost;

  factory TrackRecord.fromJson(Map<String, dynamic> json) => TrackRecord(
    window: RecordWindow.values.firstWhere(
      (w) => w.query == json['window'],
      orElse: () => RecordWindow.all,
    ),
    smallSample: json['smallSample'] as bool? ?? false,
    total: (json['total'] as num?)?.toInt() ?? 0,
    won: (json['won'] as num?)?.toInt() ?? 0,
    lost: (json['lost'] as num?)?.toInt() ?? 0,
    pending: (json['pending'] as num?)?.toInt() ?? 0,
    winRate: (json['winRate'] as num?)?.toDouble(),
    roi: (json['roi'] as num?)?.toDouble(),
    picks: (json['picks'] as List<dynamic>? ?? const [])
        .map((p) => DailyPick.fromJson(p as Map<String, dynamic>))
        .toList(growable: false),
  );
}

/// A pick on a slip, as the bookmaker's catalogue resolved it.
///
/// [status] is the part that matters. A selection the bookmaker does not offer, or whose game has
/// already kicked off, is kept on the slip and shown as unbookable rather than silently dropped:
/// a slip that quietly loses two legs between being read and being booked is worse than one that
/// says what it could not carry over.
enum SelectionStatus { ok, eventNotFound, marketNotFound, eventStarted, unsupportedMarket }

extension SelectionStatusX on SelectionStatus {
  bool get isOk => this == SelectionStatus.ok;

  /// The server sends its own wording for a problem; this is the fallback.
  String get reason => switch (this) {
    SelectionStatus.ok => '',
    SelectionStatus.eventNotFound => 'Game not found on this bookmaker',
    SelectionStatus.marketNotFound => "Game found, but this market isn't offered",
    SelectionStatus.eventStarted => "Game already started, so it can't be booked",
    SelectionStatus.unsupportedMarket => 'Market not supported yet',
  };

  static SelectionStatus parse(String? raw) => switch (raw) {
    'EVENT_NOT_FOUND' => SelectionStatus.eventNotFound,
    'MARKET_NOT_FOUND' => SelectionStatus.marketNotFound,
    'EVENT_STARTED' => SelectionStatus.eventStarted,
    'UNSUPPORTED_MARKET' => SelectionStatus.unsupportedMarket,
    _ => SelectionStatus.ok,
  };
}

class Selection {
  const Selection({
    required this.position,
    required this.home,
    required this.away,
    required this.competition,
    required this.kickoffUtc,
    required this.marketLabel,
    required this.pickLabel,
    required this.odds,
    required this.status,
    required this.started,
    this.reason,
  });

  final int position;
  final String home;
  final String away;
  final String? competition;
  final DateTime kickoffUtc;
  final String marketLabel;
  final String pickLabel;

  /// Null when the bookmaker did not price it. Never shown as 0 - an unpriced pick has no price,
  /// and a 0 would multiply a slip's odds to nothing.
  final double? odds;
  final SelectionStatus status;
  final bool started;

  /// Why this pick is on the slip, for slips we built.
  final String? reason;

  factory Selection.fromJson(Map<String, dynamic> json) => Selection(
    position: (json['position'] as num?)?.toInt() ?? 0,
    home: json['home'] as String? ?? '',
    away: json['away'] as String? ?? '',
    competition: json['competition'] as String?,
    kickoffUtc: DateTime.parse(json['kickoffAt'] as String).toUtc(),
    marketLabel: json['marketLabel'] as String? ?? '',
    pickLabel: json['pickLabel'] as String? ?? '',
    odds: (json['odds'] as num?)?.toDouble(),
    status: SelectionStatusX.parse(json['status'] as String?),
    started: json['started'] == true,
    reason: json['reason'] as String?,
  );
}

class SlipWarning {
  const SlipWarning({required this.code, required this.message});
  final String code;
  final String message;

  factory SlipWarning.fromJson(Map<String, dynamic> json) =>
      SlipWarning(code: json['code'] as String? ?? '', message: json['message'] as String? ?? '');
}

/// A bookmaker, and what it can actually do.
///
/// The two capabilities are independent and both matter to the user before they start: a
/// bookmaker that can read a code but not issue one can be a source but never a destination, and
/// offering it as a destination would end in a slip that was built and never booked.
/// What a user can actually expect from a destination.
///
/// Four states rather than a boolean, because "it does not work" covers four situations and only
/// one of them is ours to fix. Listing them together, as one undifferentiated "not yet", tells
/// somebody holding a perfectly valid code to go looking for a problem at their end.
enum BookmakerStatus {
  /// A booking code has genuinely been issued here and read back.
  available('available', 'Available'),

  /// Its booking codes can be opened, but a new one cannot be booked here yet - so a slip can
  /// come from it and not go to it. Without this the server's `source` fell back to `unsupported`
  /// and told somebody holding a perfectly good code that we could not help them.
  source('source', 'Read only'),

  /// The integration works and is waiting on configuration or authorisation that is ours.
  setup('setup', 'Setup required'),

  /// Finished, and the bookmaker itself is refusing us. Theirs to lift, not ours to work around.
  unavailable('unavailable', 'Unavailable'),

  /// No authorised integration route has been found. Research, not a bug.
  unsupported('unsupported', 'Not yet supported');

  const BookmakerStatus(this.wire, this.label);
  final String wire;
  final String label;

  static BookmakerStatus from(String? wire) => BookmakerStatus.values.firstWhere(
    (s) => s.wire == wire,
    orElse: () => BookmakerStatus.unsupported,
  );
}

class Bookmaker {
  const Bookmaker({
    required this.slug,
    required this.name,
    required this.canLoad,
    required this.canBook,
    this.refusedReason,
    this.status = BookmakerStatus.unsupported,
    this.statusNote,
    this.country,
  });

  final String slug;
  final String name;

  /// Can read an existing booking code.
  final bool canLoad;

  /// Can issue a new booking code - which is what makes it a possible destination.
  final bool canBook;

  /// Set when the integration is finished and the bookmaker is turning our servers away, rather
  /// than there being no integration at all. The two need telling apart: in this case the user's
  /// code is perfectly good and the problem is not at their end.
  final String? refusedReason;

  /// Which of the four states this destination is in.
  final BookmakerStatus status;

  /// One sentence explaining that status, for anything that is not simply available.
  final String? statusNote;

  /// Where it operates. A hint, not a promise of availability in the user's own country.
  final String? country;

  factory Bookmaker.fromJson(Map<String, dynamic> json) => Bookmaker(
    slug: json['slug'] as String? ?? '',
    name: json['name'] as String? ?? '',
    canLoad: json['canLoad'] == true,
    refusedReason: json['refusedReason'] as String?,
    status: BookmakerStatus.from(json['status'] as String?),
    statusNote: json['statusNote'] as String?,
    country: json['country'] as String?,
    canBook: json['canBook'] == true,
  );
}

/// A booking code on a bookmaker, and the picks behind it.
class Slip {
  const Slip({
    required this.id,
    required this.bookmakerName,
    required this.bookmakerSlug,
    required this.code,
    required this.totalOdds,
    required this.selectionCount,
    required this.selections,
    required this.warnings,
    required this.demo,
    required this.expiresAtUtc,
    this.parent,
  });

  final String id;
  final String bookmakerName;
  final String bookmakerSlug;

  /// Null when the slip was built but not booked. Shown as "not booked", never as an empty box
  /// that looks like a code failed to render.
  final String? code;
  final double? totalOdds;
  final int selectionCount;
  final List<Selection> selections;
  final List<SlipWarning> warnings;

  /// True when the bookmaker adapter is the sample one: the code is real-looking but will not work
  /// on the bookmaker's site, and the screen has to say so.
  final bool demo;

  final DateTime? expiresAtUtc;

  /// The slip this one was converted from, when it was. Its presence is what makes a result a
  /// conversion rather than a fresh slip, and it carries the source bookmaker's own name and code
  /// so both ends can be shown side by side.
  final SlipOrigin? parent;

  /// Selections the destination bookmaker could not carry across. Kept on the slip and shown,
  /// never dropped: a slip that quietly loses two legs between being read and being booked is
  /// worse than one that says what it could not take.
  List<Selection> get unmatched => [
    for (final s in selections)
      if (!s.status.isOk) s,
  ];

  factory Slip.fromJson(Map<String, dynamic> json) {
    final bookmaker = json['bookmaker'] as Map<String, dynamic>? ?? const {};
    return Slip(
      id: json['id'] as String? ?? '',
      bookmakerName: bookmaker['name'] as String? ?? '',
      bookmakerSlug: bookmaker['slug'] as String? ?? '',
      code: json['code'] as String?,
      totalOdds: (json['totalOdds'] as num?)?.toDouble(),
      selectionCount: (json['selectionCount'] as num?)?.toInt() ?? 0,
      selections: (json['selections'] as List<dynamic>? ?? const [])
          .map((s) => Selection.fromJson(s as Map<String, dynamic>))
          .toList(growable: false),
      warnings: (json['warnings'] as List<dynamic>? ?? const [])
          .map((w) => SlipWarning.fromJson(w as Map<String, dynamic>))
          .toList(growable: false),
      demo: json['demo'] == true,
      expiresAtUtc: json['expiresAt'] == null
          ? null
          : DateTime.parse(json['expiresAt'] as String).toUtc(),
      parent: json['parent'] == null
          ? null
          : SlipOrigin.fromJson(json['parent'] as Map<String, dynamic>),
    );
  }
}

/// Where a converted slip came from.
class SlipOrigin {
  const SlipOrigin({required this.id, required this.bookmakerName, required this.code});

  final String id;
  final String bookmakerName;

  /// Null when the source slip was built but never booked.
  final String? code;

  factory SlipOrigin.fromJson(Map<String, dynamic> json) => SlipOrigin(
    id: json['id'] as String? ?? '',
    bookmakerName: (json['bookmaker'] as Map<String, dynamic>?)?['name'] as String? ?? '',
    code: json['code'] as String?,
  );
}

/// What the user has left today.
class AiAllowance {
  const AiAllowance({
    required this.planName,
    required this.remaining,
    required this.kind,
    required this.allowDailyPicks,
  });

  /// Null on no plan at all.
  final String? planName;

  /// Messages left today, or trial credits on the free plan.
  final int remaining;

  /// 'plan' or 'trial'.
  final String kind;
  final bool allowDailyPicks;

  factory AiAllowance.fromJson(Map<String, dynamic> json) => AiAllowance(
    planName: (json['plan'] as Map<String, dynamic>?)?['name'] as String?,
    remaining: (json['remaining'] as num?)?.toInt() ?? 0,
    kind: json['kind'] as String? ?? 'trial',
    allowDailyPicks: json['allowDailyPicks'] == true,
  );
}

class QuickReply {
  const QuickReply({required this.label, required this.message});
  final String label;
  final String message;

  factory QuickReply.fromJson(Map<String, dynamic> json) =>
      QuickReply(label: json['label'] as String? ?? '', message: json['message'] as String? ?? '');
}

/// One answer from the assistant.
class ChatResult {
  const ChatResult({
    required this.reply,
    required this.slips,
    required this.allowance,
    required this.quickReplies,
  });

  final String reply;
  final List<Slip> slips;
  final AiAllowance? allowance;
  final List<QuickReply> quickReplies;

  factory ChatResult.fromJson(Map<String, dynamic> json) => ChatResult(
    reply: json['reply'] as String? ?? '',
    slips: (json['slips'] as List<dynamic>? ?? const [])
        .map((s) => Slip.fromJson(s as Map<String, dynamic>))
        .toList(growable: false),
    allowance: json['allowance'] == null
        ? null
        : AiAllowance.fromJson(json['allowance'] as Map<String, dynamic>),
    quickReplies: (json['quickReplies'] as List<dynamic>? ?? const [])
        .map((q) => QuickReply.fromJson(q as Map<String, dynamic>))
        .toList(growable: false),
  );
}

/// The matchday a fixture belongs to, as the server groups days: UTC, `YYYY-MM-DD`.
///
/// Passed to the match centre as `?date=`, which lets the server find the fixture in a day it
/// has already fetched instead of asking the provider for that one fixture by id.
String matchDayOf(Fixture fixture) =>
    '${fixture.kickoffUtc.toUtc().year.toString().padLeft(4, '0')}-'
    '${fixture.kickoffUtc.toUtc().month.toString().padLeft(2, '0')}-'
    '${fixture.kickoffUtc.toUtc().day.toString().padLeft(2, '0')}';

/// One leg a user chose, named by where it came from.
///
/// Position rather than wording: the server already knows what is on each slip, and re-identifying
/// a selection by its text is how a merge ends up carrying a different bet than the one tapped.
class MergePick {
  const MergePick({required this.slipId, required this.position});
  final String slipId;
  final int position;

  @override
  bool operator ==(Object other) =>
      other is MergePick && other.slipId == slipId && other.position == position;

  @override
  int get hashCode => Object.hash(slipId, position);
}

/// Two or more chosen legs that turned out to be the same bet.
class MergeDuplicate {
  const MergeDuplicate({required this.fixture, required this.market, required this.count});
  final String fixture;
  final String market;

  /// How many of the user's picks collapsed into one.
  final int count;

  factory MergeDuplicate.fromJson(Map<String, dynamic> json) => MergeDuplicate(
    fixture: json['fixture'] as String? ?? '',
    market: json['market'] as String? ?? '',
    count: (json['picks'] as List<dynamic>? ?? const []).length,
  );
}

/// A merged draft, and what collapsed on the way.
class MergeResult {
  const MergeResult({required this.slip, required this.duplicates});
  final Slip slip;

  /// Shown to the user, never swallowed: these are legs they chose that will not appear twice.
  final List<MergeDuplicate> duplicates;

  factory MergeResult.fromJson(Map<String, dynamic> json) => MergeResult(
    slip: Slip.fromJson(json['slip'] as Map<String, dynamic>),
    duplicates: (json['duplicates'] as List<dynamic>? ?? const [])
        .map((d) => MergeDuplicate.fromJson(d as Map<String, dynamic>))
        .toList(growable: false),
  );
}

// ---------------------------------------------------------------------------
// Daily Special Picks
// ---------------------------------------------------------------------------

/// One published special selection.
///
/// Three numbers travel separately and are kept separate all the way to the screen: [odds] is the
/// bookmaker's price, [probability] is our own estimate of the chance, and [value] is what the two
/// imply. Collapsing any two of them into one figure is how an estimate gets read as a price.
class SpecialPick {
  const SpecialPick({
    required this.position,
    required this.home,
    required this.away,
    required this.competition,
    required this.country,
    required this.kickoffUtc,
    required this.marketLabel,
    required this.marketKind,
    required this.line,
    required this.isOver,
    this.selectionText,
    this.structure = 'TOTAL',
    required this.bookmaker,
    required this.odds,
    required this.probability,
    required this.confidence,
    required this.reason,
    required this.sample,
    required this.mean,
    required this.hitRate,
    required this.status,
    required this.actual,
  });

  final int position;
  final String home;
  final String away;
  final String? competition;
  final String? country;
  final DateTime kickoffUtc;

  /// How the server words the market, e.g. "Match corners". Never re-worded here.
  final String marketLabel;
  final String marketKind;
  /// Null on a comparison market, which has no line.
  final double? line;
  final bool isOver;

  /// TOTAL (a line) or WINNER (which side records more of the statistic).
  final String structure;

  /// True when this leg compares the two teams rather than testing a line.
  bool get isComparison => structure == 'WINNER';

  /// The selection as the server worded it, e.g. "Werder Bremen - most corners".
  ///
  /// Preferred over anything built here. A comparison market has no line and no over/under, so
  /// the local fallback below would render it as "Over 0" - a sentence that is not merely ugly
  /// but names the wrong bet. The server builds this once so the app, the share page, the share
  /// image and the API cannot drift apart.
  final String? selectionText;

  /// The bookmaker the price was read from. Null means it was published without a verified price.
  final String? bookmaker;
  final double? odds;

  /// Our estimate, 0..1. An estimate, never a price, and labelled as one wherever it is shown.
  final double probability;
  final String confidence;

  /// The research, in the server's own words. Shown in full.
  final String reason;

  /// How many recent matches the estimate was built on, and what they averaged.
  final int? sample;
  final double? mean;
  final double? hitRate;

  final PickStatus status;

  /// What the match actually produced, once it has been graded.
  final double? actual;

  /// Chance times price, minus the stake. Null without a price, because it cannot be computed.
  double? get value => odds == null ? null : probability * odds! - 1;

  String get selection {
    final given = selectionText;
    if (given != null && given.isNotEmpty) return given;
    final l = line;
    if (l == null) return marketLabel;
    return '${isOver ? 'Over' : 'Under'} ${_trimLine(l)}';
  }

  static String _trimLine(double line) =>
      line == line.roundToDouble() ? line.toStringAsFixed(0) : line.toString();

  factory SpecialPick.fromJson(Map<String, dynamic> json) {
    final match = json['match'] as Map<String, dynamic>? ?? const {};
    final market = json['market'] as Map<String, dynamic>? ?? const {};
    final price = json['price'] as Map<String, dynamic>? ?? const {};
    final evidence = json['evidence'] as Map<String, dynamic>? ?? const {};

    return SpecialPick(
      position: (json['position'] as num?)?.toInt() ?? 0,
      home: match['home'] as String? ?? '',
      away: match['away'] as String? ?? '',
      competition: match['competition'] as String?,
      country: match['country'] as String?,
      kickoffUtc: DateTime.parse(match['kickoffAt'] as String).toUtc(),
      marketLabel: market['label'] as String? ?? '',
      marketKind: market['kind'] as String? ?? '',
      line: (market['line'] as num?)?.toDouble(),
      isOver: (market['outcome'] as String?) != 'UNDER',
      selectionText: market['selection'] as String?,
      structure: market['structure'] as String? ?? 'TOTAL',
      bookmaker: price['bookmaker'] as String?,
      odds: (price['odds'] as num?)?.toDouble(),
      probability: (json['probability'] as num?)?.toDouble() ?? 0,
      confidence: json['confidence'] as String? ?? '',
      reason: json['reason'] as String? ?? '',
      sample: (evidence['sample'] as num?)?.toInt(),
      mean: (evidence['mean'] as num?)?.toDouble(),
      hitRate: (evidence['hitRate'] as num?)?.toDouble(),
      status: PickStatusX.parse(json['status'] as String?),
      actual: (json['actual'] as num?)?.toDouble(),
    );
  }
}

/// How one market type has performed.
class SpecialMarketRecord {
  const SpecialMarketRecord({
    required this.kind,
    required this.total,
    required this.won,
    required this.lost,
    required this.winRate,
  });

  final String kind;
  final int total;
  final int won;
  final int lost;

  /// 0..1, null until something in this market has settled.
  final double? winRate;

  int get settled => won + lost;

  factory SpecialMarketRecord.fromJson(Map<String, dynamic> json) => SpecialMarketRecord(
    kind: json['kind'] as String? ?? '',
    total: (json['total'] as num?)?.toInt() ?? 0,
    won: (json['won'] as num?)?.toInt() ?? 0,
    lost: (json['lost'] as num?)?.toInt() ?? 0,
    winRate: (json['winRate'] as num?)?.toDouble(),
  );
}
/// One day's published accumulator.
///
/// The slip is the product and its legs hang off it: two or three selections researched separately
/// and published as one bet staked once. Every leg has to land.
class SpecialSlip {
  const SpecialSlip({
    required this.reference,
    required this.date,
    required this.combinedOdds,
    required this.currentOdds,
    required this.target,
    required this.summary,
    required this.status,
    required this.publishedAt,
    required this.lastVerifiedAt,
    required this.legs,
  });

  /// Short, public, URL-safe: what a share link and a share image are keyed on.
  final String reference;
  final String date;

  /// The price it was published at. This is the record, and it is never rewritten.
  final double combinedOdds;

  /// The price now, if every leg still prices. Null the moment one does not, because a partial
  /// total would read as the slip's and be wrong.
  final double? currentOdds;
  final double target;
  final String summary;
  final PickStatus status;
  final DateTime publishedAt;

  /// When the legs were last checked against the bookmaker. A morning price is not a price now.
  final DateTime? lastVerifiedAt;

  final List<SpecialPick> legs;

  /// True when the price has moved since publishing, by enough to be worth saying.
  bool get moved => currentOdds != null && (currentOdds! - combinedOdds).abs() >= 0.01;

  factory SpecialSlip.fromJson(Map<String, dynamic> json) => SpecialSlip(
    reference: json['reference'] as String? ?? '',
    date: json['date'] as String? ?? '',
    combinedOdds: (json['combinedOdds'] as num?)?.toDouble() ?? 0,
    currentOdds: (json['currentOdds'] as num?)?.toDouble(),
    target: (json['target'] as num?)?.toDouble() ?? 2,
    summary: json['summary'] as String? ?? '',
    status: PickStatusX.parse(json['status'] as String?),
    publishedAt: DateTime.tryParse(json['publishedAt'] as String? ?? '')?.toUtc() ?? DateTime.now().toUtc(),
    lastVerifiedAt: DateTime.tryParse(json['lastVerifiedAt'] as String? ?? '')?.toUtc(),
    legs: (json['legs'] as List<dynamic>? ?? const [])
        .map((p) => SpecialPick.fromJson(p as Map<String, dynamic>))
        .toList(growable: false),
  );
}

/// How the individual selections have fared, underneath the slips.
class SpecialLegs {
  const SpecialLegs({
    required this.total,
    required this.won,
    required this.lost,
    required this.voided,
    required this.pending,
  });

  final int total;
  final int won;
  final int lost;
  final int voided;
  final int pending;

  int get settled => won + lost;

  factory SpecialLegs.fromJson(Map<String, dynamic> json) => SpecialLegs(
    total: (json['total'] as num?)?.toInt() ?? 0,
    won: (json['won'] as num?)?.toInt() ?? 0,
    lost: (json['lost'] as num?)?.toInt() ?? 0,
    voided: (json['void'] as num?)?.toInt() ?? 0,
    pending: (json['pending'] as num?)?.toInt() ?? 0,
  );
}

/// The published record for special picks. Losses included, voids reported as voids.
class SpecialPerformance {
  const SpecialPerformance({
    required this.total,
    required this.won,
    required this.lost,
    required this.voided,
    required this.pending,
    required this.winRate,
    required this.profitUnits,
    required this.stakedUnits,
    required this.unpriced,
    required this.legs,
    required this.byMarket,
  });

  /// Days published. A day is one slip, and a slip is the thing that wins or loses.
  final int total;
  final int won;
  final int lost;
  final int voided;
  final int pending;

  /// 0..1 over settled days only, null before anything settles. Zero settled is not 0%.
  final double? winRate;

  /// Profit in units at the combined prices published, one unit staked per settled slip.
  final double profitUnits;
  final int stakedUnits;

  /// Settled slips with a leg published without a verified price. In the win rate, not in the
  /// profit, and shown rather than dropped - leaving them out would flatter the figures.
  final int unpriced;

  /// The selections underneath, because a slip hides which half was wrong.
  final SpecialLegs legs;

  final List<SpecialMarketRecord> byMarket;

  int get settled => won + lost;

  factory SpecialPerformance.fromJson(Map<String, dynamic> json) => SpecialPerformance(
    total: (json['total'] as num?)?.toInt() ?? 0,
    won: (json['won'] as num?)?.toInt() ?? 0,
    lost: (json['lost'] as num?)?.toInt() ?? 0,
    voided: (json['void'] as num?)?.toInt() ?? 0,
    pending: (json['pending'] as num?)?.toInt() ?? 0,
    winRate: (json['winRate'] as num?)?.toDouble(),
    profitUnits: (json['profitUnits'] as num?)?.toDouble() ?? 0,
    stakedUnits: (json['stakedUnits'] as num?)?.toInt() ?? 0,
    unpriced: (json['unpriced'] as num?)?.toInt() ?? 0,
    legs: SpecialLegs.fromJson(json['legs'] as Map<String, dynamic>? ?? const {}),
    byMarket: (json['byMarket'] as List<dynamic>? ?? const [])
        .map((m) => SpecialMarketRecord.fromJson(m as Map<String, dynamic>))
        .toList(growable: false),
  );
}

/// Today's selections and the record behind them, as one response.
///
/// An empty [picks] is a normal answer rather than an error: the research threshold is set
/// expecting days where nothing qualifies, and the screen says so.
class SpecialPicksView {
  const SpecialPicksView({required this.today, required this.performance, required this.target});

  /// Null on a day nothing was published, which is a normal day.
  final SpecialSlip? today;
  final SpecialPerformance performance;

  /// The combined odds a day's slip is published to reach.
  final int target;

  factory SpecialPicksView.fromJson(Map<String, dynamic> json) {
    final today = json['today'] as Map<String, dynamic>?;
    return SpecialPicksView(
      today: today == null ? null : SpecialSlip.fromJson(today),
      performance: SpecialPerformance.fromJson(
        json['performance'] as Map<String, dynamic>? ?? const {},
      ),
      target: (json['target'] as num?)?.toInt() ?? 2,
    );
  }
}
