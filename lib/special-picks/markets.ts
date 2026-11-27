/**
 * Which specialist markets Daily Special Picks is allowed to publish, and why each one qualifies.
 *
 * A market earns a place here only by passing three tests, all of which have to hold or the
 * selection cannot honestly be published:
 *
 *   1. **A bookmaker prices it.** Measured, not assumed - `scripts/market-probe.ts` against a live
 *      fixture on 1 November 2026 returned 3,696 offers across 175 distinct raw market names from
 *      SportyBet, with Football.com near-identical. docs/market-coverage.md has the survey.
 *   2. **We can research it.** The statistic has to exist in the stats provider's per-match data,
 *      or there is nothing to base a selection on but a hunch.
 *   3. **We can settle it.** The same statistic has to be readable once the match is over. A
 *      selection nobody can grade is worse than no selection: it sits "pending" for ever and
 *      quietly keeps itself out of the published record.
 *
 * What that rules out, and why - every line below is a measurement, not a guess. The bookmaker
 * side is `scripts/market-probe.ts`; the provider side is six finished, well-covered fixtures on
 * 4 November 2026 (two Serie A, Championship, two Champions League, Ligue 1).
 *
 *   * **Throw-ins.** Priced well - "Throw-Ins Over/Under" on 14 offers, with team variants - and
 *     GOAL returns a `Throw In` row. It is not populated: three of the six read 0/0 while the
 *     other three read 19/17, 13/19 and 17/15. A real match has throw-ins, so a reported 0 is a
 *     gap wearing a number, and settling an over against it loses a bet that won.
 *   * **Tackles, clearances, blocks, interceptions.** GOAL reports none of them, on any fixture
 *     checked in either survey, and `TeamStatistics` has no field for any of them. The 27
 *     November probe found tackles priced properly after all - "Tackles Over/Under",
 *     "Home Team Tackles Over/Under", "Away Team Tackles Over/Under", and 353 offers of
 *     "Player tackles" - so the bookmaker side is no longer the objection. The provider side is,
 *     and it is absolute: there is no tackle count to research a line from and none to settle it
 *     against afterwards. This is the one category that a different statistics plan would unlock
 *     and no amount of work here will.
 *   * **Goalkeeper saves.** Published since 2026-11-27, and the entry above this one used to say
 *     they were impossible. The first survey found "Player Saves" and concluded the bookmaker
 *     priced saves only per player; re-probing three fixtures on 27 November found
 *     "Saves Over/Under" quoted at match level by SportyBet and Football.com alike, 14 offers
 *     each, sitting in the same response. The player market was real and the inference from it
 *     was not. A market is absent when a probe fails to find it, which is not the same as the
 *     bookmaker not offering it.
 *   * **Passes.** Still out, and for the reason saves were wrongly given: of 300 distinct market
 *     names across both bookmakers there is no team or match passes line at all, only
 *     "Player passes" (407 offers).
 *   * **Cards and bookings.** The closest call, and still out. The bookmaker prices them properly
 *     ("Bookings - Over/Under", team totals, "Match Cards"), and GOAL gives Yellow Cards on all
 *     six. Red Cards appears on only two - the two where a red was shown - so "no row" has to be
 *     read as zero, and nothing can confirm that: the events feed carries goals and nothing else
 *     on these fixtures, so it cannot corroborate a card either way. A cards line settled one red
 *     short flips the result, silently and permanently, exactly when the bet mattered. It becomes
 *     available the moment reds can be corroborated.
 *   * **Player markets** - the deepest thing on offer: 372 Player passes, 237 Player Fouls, 163
 *     Player shots on one fixture. GOAL returns an empty `players` array on lower-tier
 *     competitions and a populated one on the top five, so research would silently work for
 *     Barcelona and silently fail for everyone else. Expected participation is not available
 *     either, and the brief requires it.
 *   * **Halves.** `firstHalf` and `secondHalf` statistics exist, so H1 markets are reachable
 *     later. Full time only to begin with: one period is one settlement path to get right.
 *
 * Everything here is deliberately narrow. The feature is allowed to publish nothing.
 */
import type { TeamStatistics } from "@/lib/stats/types";

/** The statistic a selection is about. Each one maps to a field we can read after the match. */
export type SpecialMarketKind =
  | "CORNERS"
  | "SHOTS"
  | "SHOTS_ON_TARGET"
  | "FOULS"
  | "OFFSIDES"
  | "SAVES"
  | "SHOTS_OUTSIDE_BOX";

/** Whose count the line applies to. */
export type SpecialSide = "MATCH" | "HOME" | "AWAY";

/**
 * What shape of bet the market is.
 *
 * `TOTAL` is a line: over or under a half number. `WINNER` is a comparison between the two sides
 * on the same statistic, quoted three ways - home, away, or level. They need different data,
 * different probability models and different settlement, so the distinction is carried in the
 * type rather than inferred later from whether a line happens to be present.
 */
export type SpecialStructure = "TOTAL" | "WINNER";

export type SpecialMarket = {
  kind: SpecialMarketKind;
  side: SpecialSide;
  /** Full time only for now; see the note above. */
  period: "FT";
  structure: SpecialStructure;
};

/**
 * Markets that may never appear, whatever else happens.
 *
 * The brief is explicit that the daily quota must not be filled with ordinary match-result or
 * goals predictions, and the honest failure mode is not malice but convenience: those markets are
 * the easiest to find odds for and the easiest to settle, so a tired ranking function will drift
 * towards them. This list is checked on the way in and again on the way out.
 */
const FORBIDDEN = [
  /\b1x2\b/i,
  /match\s*result/i,
  /double\s*chance/i,
  /draw\s*no\s*bet/i,
  /both\s*teams\s*to\s*score/i,
  /\bgg\s*\/?\s*ng\b/i,
  /correct\s*score/i,
  /half\s*time\s*\/\s*full\s*time/i,
  /\bht\s*\/\s*ft\b/i,
  /clean\s*sheet/i,
  /win\s*to\s*nil/i,
  /\bhandicap\b/i,
  /to\s*win\b/i,
];

/** True for any market this feature must never publish, regardless of the table below. */
export function isForbiddenMarket(rawName: string): boolean {
  return FORBIDDEN.some((re) => re.test(rawName));
}

/**
 * Raw bookmaker names, mapped to what they mean.
 *
 * Both live bookmakers run the Hopegaming platform and still spell these differently - SportyBet
 * says "Corners - Over/Under" and "Home Shots on Target Over/Under" where Football.com says
 * "Corners O/U" and "Home Team Shots on Target O/U". Both spellings were read off the same fixture
 * in the same probe run, so both are listed rather than normalised with a clever regex: a raw
 * market name is a bookmaker's private vocabulary that can change without notice, and an exact
 * list fails closed when it does. A name not on this list is simply not published.
 */
const BY_NAME: Record<string, SpecialMarket> = {
  // --- corners ---
  "corners - over/under": { kind: "CORNERS", side: "MATCH", period: "FT", structure: "TOTAL" },
  "corners o/u": { kind: "CORNERS", side: "MATCH", period: "FT", structure: "TOTAL" },
  "corners over/under": { kind: "CORNERS", side: "MATCH", period: "FT", structure: "TOTAL" },
  "home team total corners": { kind: "CORNERS", side: "HOME", period: "FT", structure: "TOTAL" },
  "away team total corners": { kind: "CORNERS", side: "AWAY", period: "FT", structure: "TOTAL" },

  // --- shots ---
  "shots over/under": { kind: "SHOTS", side: "MATCH", period: "FT", structure: "TOTAL" },
  "home team shots over/under": { kind: "SHOTS", side: "HOME", period: "FT", structure: "TOTAL" },
  "away team shots over/under": { kind: "SHOTS", side: "AWAY", period: "FT", structure: "TOTAL" },

  // --- shots on target ---
  "shots on target over/under": { kind: "SHOTS_ON_TARGET", side: "MATCH", period: "FT", structure: "TOTAL" },
  "home shots on target over/under": { kind: "SHOTS_ON_TARGET", side: "HOME", period: "FT", structure: "TOTAL" },
  "away shots on target over/under": { kind: "SHOTS_ON_TARGET", side: "AWAY", period: "FT", structure: "TOTAL" },
  "home team shots on target o/u": { kind: "SHOTS_ON_TARGET", side: "HOME", period: "FT", structure: "TOTAL" },
  "away team shots on target o/u": { kind: "SHOTS_ON_TARGET", side: "AWAY", period: "FT", structure: "TOTAL" },

  // --- fouls ---
  "fouls over/under": { kind: "FOULS", side: "MATCH", period: "FT", structure: "TOTAL" },
  "home team fouls over/under": { kind: "FOULS", side: "HOME", period: "FT", structure: "TOTAL" },
  "away team fouls over/under": { kind: "FOULS", side: "AWAY", period: "FT", structure: "TOTAL" },

  // --- goalkeeper saves ---
  // One market name, priced identically by both bookmakers. There is no team variant: "Player
  // Saves" is the deep one (115 offers) and is out with the rest of the player markets.
  "saves over/under": { kind: "SAVES", side: "MATCH", period: "FT", structure: "TOTAL" },

  // --- shots from outside the box ---
  "match shots outside box": { kind: "SHOTS_OUTSIDE_BOX", side: "MATCH", period: "FT", structure: "TOTAL" },

  // --- statistical winners -------------------------------------------------
  //
  // Three-way markets on which side records more of a statistic: home, away, or level. "Draw"
  // here means the two teams finished equal on the count, not level on the scoreboard, and a
  // side can lose 3-0 while winning this comfortably.
  //
  // Each name was read off a live fixture on 2026-11-27 together with its market id, listed here
  // because the ids are what `INLINE_MARKET_IDS` has to ask for: Corners 1X2 (162), Shots 1X2
  // (900320), Shots on Target 1X2 (900318), Fouls 1X2 (900539), 1X2 Offsides (900570), Saves 1X2
  // (900610). All six settle by comparing two numbers the provider already returns.
  //
  // Bookings 1X2 (136) is deliberately absent, for the reason the card totals are: a red card
  // cannot be corroborated, and a comparison decided one card apart flips on exactly the match
  // where it matters.
  "corners 1x2": { kind: "CORNERS", side: "MATCH", period: "FT", structure: "WINNER" },
  "shots 1x2": { kind: "SHOTS", side: "MATCH", period: "FT", structure: "WINNER" },
  "shots on target 1x2": { kind: "SHOTS_ON_TARGET", side: "MATCH", period: "FT", structure: "WINNER" },
  "fouls 1x2": { kind: "FOULS", side: "MATCH", period: "FT", structure: "WINNER" },
  "1x2 offsides": { kind: "OFFSIDES", side: "MATCH", period: "FT", structure: "WINNER" },
  "saves 1x2": { kind: "SAVES", side: "MATCH", period: "FT", structure: "WINNER" },

  // --- offsides ---
  "offsides over/under": { kind: "OFFSIDES", side: "MATCH", period: "FT", structure: "TOTAL" },
  "home offsides over/under": { kind: "OFFSIDES", side: "HOME", period: "FT", structure: "TOTAL" },
  "away offsides over/under": { kind: "OFFSIDES", side: "AWAY", period: "FT", structure: "TOTAL" },
  "home team offsides over/under": { kind: "OFFSIDES", side: "HOME", period: "FT", structure: "TOTAL" },
  "away team offsides over/under": { kind: "OFFSIDES", side: "AWAY", period: "FT", structure: "TOTAL" },
};

/**
 * Every statistical market name contains the statistic it is about.
 *
 * This is the invariant that makes it safe for the table above to outrank the forbidden list.
 * "Corners 1X2" and "Match Result" both match /\b1x2\b/ or its neighbours; the first names a
 * statistic and the second does not. Checked over the whole table at module load, so a future
 * edit that adds a bare result market to it fails immediately and loudly rather than quietly
 * putting a full-time home win on a daily slip.
 */
const STATISTIC_WORDS = /\b(corners?|shots?|sot|fouls?|offsides?|saves?)\b/;

for (const name of Object.keys(BY_NAME)) {
  if (!STATISTIC_WORDS.test(name)) {
    throw new Error(`special market "${name}" names no statistic; it must not be in the registry`);
  }
}

export type MarketVerdict =
  | { eligible: true; market: SpecialMarket }
  | { eligible: false; reason: "ordinary-result-market" | "not-in-registry" };

/**
 * What a raw bookmaker name is, as a decision with a reason.
 *
 * One entry point, used by every caller, because the previous arrangement had two: the registry
 * lookup and a separate forbidden-name guard at the candidate boundary. "Corners 1X2" passed the
 * first and was discarded by the second, so a statistical comparison market could be mapped,
 * priced and still never reach a slip - the same silent-exclusion bug as the hardcoded market id
 * list, one layer up.
 *
 * The order is deliberate. A name in the table has been measured and classified by hand, so it
 * wins. Everything else falls through to the forbidden patterns, and anything still unrecognised
 * is rejected: unknown markets fail closed, which is why the default answer here is "no".
 */
export function classifyMarket(rawName: string): MarketVerdict {
  const name = rawName.trim().toLowerCase().replace(/\s+/g, " ");
  const known = BY_NAME[name];
  if (known) return { eligible: true, market: known };
  if (isForbiddenMarket(name)) return { eligible: false, reason: "ordinary-result-market" };
  return { eligible: false, reason: "not-in-registry" };
}

/** The market a raw bookmaker name describes, or null. Thin wrapper over `classifyMarket`. */
export function parseSpecialMarket(rawName: string): SpecialMarket | null {
  const v = classifyMarket(rawName);
  return v.eligible ? v.market : null;
}

/**
 * The number a selection is graded against, read from the match statistics we already map.
 *
 * Returns null when the statistic is missing rather than treating it as zero. A corners line
 * settled against a null read as 0 would mark every "over" as lost, which is the worst possible
 * way to be wrong: silent, plausible, and permanent in the published record.
 */
/** The provider field each statistic is read from, for both settlement paths. */
const STAT_FIELD = {
  CORNERS: "corners",
  SHOTS: "shotsTotal",
  SHOTS_ON_TARGET: "shotsOnGoal",
  FOULS: "fouls",
  OFFSIDES: "offsides",
  SAVES: "saves",
  SHOTS_OUTSIDE_BOX: "shotsOutsideBox",
} as const satisfies Record<SpecialMarketKind, keyof TeamStatistics>;

export function actualFor(market: SpecialMarket, stats: TeamStatistics[]): number | null {
  const [home, away] = stats;
  if (!home || !away) return null;

  const field = STAT_FIELD[market.kind];
  const h = home[field];
  const a = away[field];

  if (market.side === "HOME") return h ?? null;
  if (market.side === "AWAY") return a ?? null;
  return h === null || h === undefined || a === null || a === undefined ? null : h + a;
}

/**
 * Both sides' counts for the statistic, which is what a comparison market settles against.
 *
 * Separate from `actualFor` because a winner market is not graded against one number. Either side
 * missing yields a null for that side, and the caller refuses to grade - a comparison settled
 * against an absent count read as zero would hand the market to whichever team the provider
 * happened to report.
 */
export function sidesFor(market: SpecialMarket, stats: TeamStatistics[]): { home: number | null; away: number | null } {
  const [home, away] = stats;
  if (!home || !away) return { home: null, away: null };
  const field = STAT_FIELD[market.kind];
  return { home: home[field] ?? null, away: away[field] ?? null };
}

/** Human label for the published pick, e.g. "Home team corners". */
export function marketLabel(market: SpecialMarket): string {
  const kind = {
    CORNERS: "corners",
    SHOTS: "shots",
    SHOTS_ON_TARGET: "shots on target",
    FOULS: "fouls",
    OFFSIDES: "offsides",
    SAVES: "goalkeeper saves",
    SHOTS_OUTSIDE_BOX: "shots from outside the box",
  }[market.kind];
  if (market.structure === "WINNER") return `Most ${kind}`;
  const side = { MATCH: "Match", HOME: "Home team", AWAY: "Away team" }[market.side];
  return `${side} ${kind}`;
}

/** Every market this feature can publish, for documentation and for the admin view. */
export const SUPPORTED_MARKETS: readonly SpecialMarket[] = Object.values(BY_NAME).filter(
  (m, i, all) => all.findIndex((o) => o.kind === m.kind && o.side === m.side) === i,
);
