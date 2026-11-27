import { describe, expect, it } from "vitest";
import { actualFor, classifyMarket, isForbiddenMarket, marketLabel, parseSpecialMarket, SUPPORTED_MARKETS } from "@/lib/special-picks/markets";
import type { TeamStatistics } from "@/lib/stats/types";

/**
 * What Daily Special Picks is allowed to publish.
 *
 * The brief's hardest requirement is a negative one: the daily quota must never be filled with
 * ordinary match-result or goals predictions. That is not a hypothetical risk. Those markets are
 * the easiest to find odds for and the easiest to settle, so any ranking function under pressure
 * drifts towards them - and a 1X2 tip published as "statistical research" is the exact failure the
 * feature exists to avoid. Hence the list below of real market names read off a live fixture.
 */
const stat = (over: Partial<TeamStatistics>): TeamStatistics => ({
  team: { id: 1, name: "T", logo: null },
  possession: null,
  shotsTotal: null,
  shotsOnGoal: null,
  shotsOffGoal: null,
  shotsBlocked: null,
  shotsInsideBox: null,
  shotsOutsideBox: null,
  corners: null,
  offsides: null,
  fouls: null,
  yellowCards: null,
  redCards: null,
  saves: null,
  passesTotal: null,
  passesAccurate: null,
  expectedGoals: null,
  ...over,
});

describe("markets we publish", () => {
  // Both spellings were read off the same fixture in the same probe run: the two bookmakers share
  // a platform and still name these differently.
  it.each([
    ["Corners - Over/Under", "CORNERS", "MATCH"],
    ["Corners O/U", "CORNERS", "MATCH"],
    ["Home Team Total Corners", "CORNERS", "HOME"],
    ["Away Team Total Corners", "CORNERS", "AWAY"],
    ["Shots Over/Under", "SHOTS", "MATCH"],
    ["Home Team Shots Over/Under", "SHOTS", "HOME"],
    ["Shots on Target Over/Under", "SHOTS_ON_TARGET", "MATCH"],
    ["Home Shots on Target Over/Under", "SHOTS_ON_TARGET", "HOME"],
    ["Away Team Shots on Target O/U", "SHOTS_ON_TARGET", "AWAY"],
    ["Fouls Over/Under", "FOULS", "MATCH"],
    ["Home Team Fouls Over/Under", "FOULS", "HOME"],
    ["Away Team Fouls Over/Under", "FOULS", "AWAY"],
    ["Offsides Over/Under", "OFFSIDES", "MATCH"],
    ["Home Offsides Over/Under", "OFFSIDES", "HOME"],
    ["Away Team Offsides Over/Under", "OFFSIDES", "AWAY"],
  ])("%s -> %s %s", (raw, kind, side) => {
    const m = parseSpecialMarket(raw);
    expect(m, `${raw} should be recognised`).not.toBeNull();
    expect(m!.kind).toBe(kind);
    expect(m!.side).toBe(side);
    expect(m!.period).toBe("FT");
  });

  it("is case and spacing insensitive, because the feed is not consistent", () => {
    expect(parseSpecialMarket("  CORNERS   O/U ")?.kind).toBe("CORNERS");
  });
});

describe("markets that must never be published", () => {
  // Every one of these was offered on the fixture measured, and every one is excluded by the brief.
  const banned = [
    "1X2",
    "Match Result",
    "Double Chance",
    "Draw No Bet",
    "Over/Under",
    "GG/NG",
    "Both Teams To Score",
    "Correct Score",
    "HT/FT",
    "Half Time / Full Time",
    "Asian Handicap",
    "Home Team Clean Sheet",
    "Home Team Win To Nil",
    "Home Team To Win Both Halves",
  ];

  it.each(banned)("%s does not parse", (raw) => {
    expect(parseSpecialMarket(raw), `${raw} must never become a pick`).toBeNull();
  });

  it("flags the result and goals families explicitly", () => {
    expect(isForbiddenMarket("1X2")).toBe(true);
    expect(isForbiddenMarket("Double Chance")).toBe(true);
    expect(isForbiddenMarket("Corners - Over/Under")).toBe(false);
  });

  // The quota-filling failure, stated as a test: a goals line is a goals line however it is spelt,
  // and "Over/Under" alone is the generic goals market.
  it("never lets a plain Over/Under through as a statistical market", () => {
    expect(parseSpecialMarket("Over/Under")).toBeNull();
    expect(parseSpecialMarket("1st Half - Over/Under")).toBeNull();
  });
});

describe("markets priced by the bookmaker that we still refuse", () => {
  // Each of these is real and was offered. Each is refused for a reason recorded in markets.ts:
  // no statistic to research or settle it with.
  it.each([
    "Player Fouls",
    "Player Fouls Won",
    "Player passes",
    "Player Saves",
    "Player To Be Carded",
    "Match Cards",
    "Match Cards 1st Half",
    "Bookings 1X2",
    "1st Half - Total Corners",
    "Team 2nd half shots on target",
  ])("%s is not published", (raw) => {
    expect(parseSpecialMarket(raw)).toBeNull();
  });

  it("refuses a name nobody has seen before, rather than guessing", () => {
    // A raw market name is a bookmaker's private vocabulary and can change without notice.
    expect(parseSpecialMarket("Total Deflections Over/Under")).toBeNull();
    expect(parseSpecialMarket("")).toBeNull();
  });
});

describe("what a selection is graded against", () => {
  const stats = [stat({ corners: 6, shotsTotal: 14, shotsOnGoal: 5 }), stat({ corners: 4, shotsTotal: 9, shotsOnGoal: 3 })];

  it("sums both sides for a match line", () => {
    expect(actualFor({ kind: "CORNERS", side: "MATCH", period: "FT", structure: "TOTAL" }, stats)).toBe(10);
    expect(actualFor({ kind: "SHOTS", side: "MATCH", period: "FT", structure: "TOTAL" }, stats)).toBe(23);
  });

  it("takes one side for a team line", () => {
    expect(actualFor({ kind: "CORNERS", side: "HOME", period: "FT", structure: "TOTAL" }, stats)).toBe(6);
    expect(actualFor({ kind: "SHOTS_ON_TARGET", side: "AWAY", period: "FT", structure: "TOTAL" }, stats)).toBe(3);
  });

  // The worst possible way to be wrong: silent, plausible and permanent in the published record.
  it("returns null rather than zero when the statistic is missing", () => {
    const missing = [stat({ corners: null }), stat({ corners: 4 })];
    expect(actualFor({ kind: "CORNERS", side: "MATCH", period: "FT", structure: "TOTAL" }, missing)).toBeNull();
    expect(actualFor({ kind: "CORNERS", side: "HOME", period: "FT", structure: "TOTAL" }, missing)).toBeNull();
    // The side that does have a figure is still gradeable.
    expect(actualFor({ kind: "CORNERS", side: "AWAY", period: "FT", structure: "TOTAL" }, missing)).toBe(4);
  });

  it("returns null when there are no statistics at all", () => {
    expect(actualFor({ kind: "CORNERS", side: "MATCH", period: "FT", structure: "TOTAL" }, [])).toBeNull();
  });
});

describe("the supported set", () => {
  it("is small, and contains nothing from the forbidden families", () => {
    // Seven statistics. Five carry match, home and away lines; saves and shots from outside the
    // box are quoted at match level only, so they add one entry each rather than three. Still
    // small on purpose: every one is a statistic the provider populates on a real fixture and a
    // bookmaker prices at team level.
    expect(SUPPORTED_MARKETS.length).toBe(17);
    for (const m of SUPPORTED_MARKETS) {
      expect(["CORNERS", "SHOTS", "SHOTS_ON_TARGET", "FOULS", "OFFSIDES", "SAVES", "SHOTS_OUTSIDE_BOX"]).toContain(m.kind);
      expect(isForbiddenMarket(marketLabel(m))).toBe(false);
    }
  });

  it("quotes saves and outside-box shots on the match only, because no team line is priced", () => {
    for (const kind of ["SAVES", "SHOTS_OUTSIDE_BOX"]) {
      expect(SUPPORTED_MARKETS.filter((m) => m.kind === kind).map((m) => m.side)).toEqual(["MATCH"]);
    }
  });

  it("covers each statistic on the match and on either team", () => {
    for (const kind of ["CORNERS", "SHOTS", "SHOTS_ON_TARGET", "FOULS", "OFFSIDES"]) {
      const sides = SUPPORTED_MARKETS.filter((m) => m.kind === kind).map((m) => m.side).sort();
      expect(sides).toEqual(["AWAY", "HOME", "MATCH"]);
    }
  });

  it("labels a selection in words a reader understands", () => {
    expect(marketLabel({ kind: "CORNERS", side: "HOME", period: "FT", structure: "TOTAL" })).toBe("Home team corners");
    expect(marketLabel({ kind: "SHOTS_ON_TARGET", side: "MATCH", period: "FT", structure: "TOTAL" })).toBe("Match shots on target");
  });
});

/**
 * The categories that stay out, and the measurement that keeps them there.
 *
 * Each of these is priced by the bookmaker, asked for by name, or both. They are excluded because
 * of what the stats provider does - or does not - return, measured over six finished, well-covered
 * fixtures on 4 November 2026. These tests exist so that adding one back is a deliberate act with
 * a reason attached, rather than something that happens because a market name looked plausible.
 */
describe("markets we can price but cannot settle", () => {
  // GOAL returns a Throw In row and it reads 0/0 on half of them. A real match has throw-ins, so
  // a reported zero is a gap wearing a number.
  it("refuses throw-ins, which the provider reports but does not populate", () => {
    for (const name of ["Throw-Ins Over/Under", "Home Team Throw-Ins Over/Under", "Throw-Ins 1X2"]) {
      expect(parseSpecialMarket(name)).toBeNull();
    }
  });

  // Never reported by the provider on any of the six.
  it("refuses tackles, clearances, blocks and interceptions", () => {
    for (const name of ["Tackles Over/Under", "Home Team Tackles Over/Under", "Clearances Over/Under", "Interceptions Over/Under"]) {
      expect(parseSpecialMarket(name)).toBeNull();
    }
  });

  /**
   * Passes really are player-only. Saves are not, and this test used to say they were.
   *
   * The earlier survey concluded that the bookmaker priced saves "only as player markets", and
   * on that basis saves were refused. Re-probing three fixtures on 2026-11-27 found
   * "Saves Over/Under" quoted at match level by SportyBet and Football.com alike, 14 offers each,
   * alongside the 115-offer "Player Saves" that had been mistaken for the whole picture. There is
   * still no team passes market anywhere in the 300 distinct names, so passes stay out.
   */
  it("refuses passes, which exist only as player markets", () => {
    for (const name of ["Player passes", "Player Passes", "Passes Over/Under", "Team Passes Over/Under"]) {
      expect(parseSpecialMarket(name)).toBeNull();
    }
  });

  it("still refuses saves at player level, where participation cannot be established", () => {
    expect(parseSpecialMarket("Player Saves")).toBeNull();
    expect(parseSpecialMarket("H2H Player Saves")).toBeNull();
  });

  /**
   * The two markets the re-probe added, each settled from a field the provider already returns.
   *
   * Both were measured on ten finished fixtures from 2026-11-26: `saves` and `shotsOutsideBox`
   * are populated on exactly the same five as `fouls`, which this feature already publishes and
   * settles. Crucially neither ever read 0/0 - absent is null, which `actualFor` reports as
   * unsettleable rather than as zero. That is the distinction that keeps throw-ins out.
   */
  it("publishes match saves and match shots from outside the box", () => {
    expect(parseSpecialMarket("Saves Over/Under")).toEqual({ kind: "SAVES", side: "MATCH", period: "FT", structure: "TOTAL" });
    expect(parseSpecialMarket("Match Shots Outside Box")).toEqual({
      kind: "SHOTS_OUTSIDE_BOX", side: "MATCH", period: "FT", structure: "TOTAL",
    });
  });

  /** A novelty market whose name contains "save" and which is not a saves line at all. */
  it("is not fooled by a name that merely contains the word", () => {
    expect(parseSpecialMarket("1X2 - DrawSave")).toBeNull();
  });

  // Red Cards appears only when a red was shown, and nothing can corroborate its absence.
  it("refuses cards and bookings until a red card can be corroborated", () => {
    for (const name of ["Bookings - Over/Under", "Match Cards", "Home Team Total Bookings", "Total Booking Points", "Exact Bookings"]) {
      expect(parseSpecialMarket(name)).toBeNull();
    }
  });

  it("refuses player markets, whose data is there for the top five and absent below", () => {
    for (const name of ["Player Fouls", "Player shots", "Player Offsides", "Player SoT outside box"]) {
      expect(parseSpecialMarket(name)).toBeNull();
    }
  });

  // The brief's hard exclusions, restated against the real names the book uses.
  /**
   * The distinction the whole classification exists for.
   *
   * "Shots 1X2" and "Match Result" both contain a three-way result market's vocabulary. The
   * first names a statistic and is a comparison between two teams' shot counts; the second names
   * none and is an ordinary home-win-draw-away bet, which must never reach a daily slip. The
   * registry outranks the forbidden patterns, so the guard that keeps the two apart is the
   * invariant that every registry key names a statistic - asserted below as well as at load.
   */
  it("still refuses every ordinary result and goals market", () => {
    for (const name of [
      "1X2",
      "Match Result",
      "Double Chance",
      "Over/Under",
      "Both Teams To Score",
      "Draw No Bet",
      "Correct Score",
      "HT/FT",
      "Asian Handicap",
      "To Win Both Halves",
    ]) {
      expect(parseSpecialMarket(name), name).toBeNull();
      expect(classifyMarket(name).eligible, name).toBe(false);
    }
  });

  it("recognises a statistical comparison as its own structure", () => {
    for (const [name, kind] of [
      ["Corners 1X2", "CORNERS"],
      ["Shots 1X2", "SHOTS"],
      ["Shots on Target 1X2", "SHOTS_ON_TARGET"],
      ["Fouls 1X2", "FOULS"],
      ["1X2 Offsides", "OFFSIDES"],
      ["Saves 1X2", "SAVES"],
    ] as const) {
      expect(parseSpecialMarket(name), name).toEqual({ kind, side: "MATCH", period: "FT", structure: "WINNER" });
    }
  });

  /** Every name in the registry names a statistic. This is what makes it safe to outrank the list. */
  it("holds the invariant that lets the registry outrank the forbidden patterns", () => {
    for (const m of SUPPORTED_MARKETS) {
      expect(marketLabel(m).toLowerCase()).toMatch(/corner|shot|foul|offside|save|outside the box/);
    }
  });

  /** Bookings are priced as a comparison too, and stay out for the red-card reason. */
  it("refuses the bookings comparison, like the booking totals", () => {
    expect(parseSpecialMarket("Bookings 1X2")).toBeNull();
    expect(parseSpecialMarket("1st Half - Booking 1X2")).toBeNull();
  });

  it("gives a reason for refusing, not just a null", () => {
    expect(classifyMarket("Match Result")).toEqual({ eligible: false, reason: "ordinary-result-market" });
    expect(classifyMarket("Nonsense Market")).toEqual({ eligible: false, reason: "not-in-registry" });
  });
});
