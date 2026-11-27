import { describe, expect, it } from "vitest";
import { actualFor, marketLabel, sidesFor, type SpecialMarket } from "@/lib/special-picks/markets";
import { comparisonResult } from "@/lib/special-picks/compare";
import { describeSelection } from "@/lib/services/special-picks";
import type { TeamStatistics } from "@/lib/stats/types";

/**
 * Settling "which side recorded more", which is a different question from "did the total clear a
 * line" and has to be graded from two numbers rather than one.
 */
const stat = (over: Partial<TeamStatistics>): TeamStatistics =>
  ({
    team: { id: 1, name: "T", logo: null }, possession: null, shotsTotal: null, shotsOnGoal: null,
    shotsOffGoal: null, shotsBlocked: null, shotsInsideBox: null, shotsOutsideBox: null,
    corners: null, offsides: null, fouls: null, yellowCards: null, redCards: null, saves: null,
    passesTotal: null, passesAccurate: null, expectedGoals: null, ...over,
  }) as TeamStatistics;

const winner: SpecialMarket = { kind: "CORNERS", side: "MATCH", period: "FT", structure: "WINNER" };
const total: SpecialMarket = { kind: "CORNERS", side: "MATCH", period: "FT", structure: "TOTAL" };

describe("reading both sides of a comparison", () => {
  it("returns each team's own count, not the total", () => {
    const s = [stat({ corners: 7 }), stat({ corners: 3 })];
    expect(sidesFor(winner, s)).toEqual({ home: 7, away: 3 });
    // The same fixture as a total is the sum, which is a different number entirely.
    expect(actualFor(total, s)).toBe(10);
  });

  it("grades home, away and level from those counts", () => {
    expect(comparisonResult(...Object.values(sidesFor(winner, [stat({ corners: 7 }), stat({ corners: 3 })])) as [number, number])).toBe("HOME");
    expect(comparisonResult(...Object.values(sidesFor(winner, [stat({ corners: 3 }), stat({ corners: 7 })])) as [number, number])).toBe("AWAY");
    expect(comparisonResult(...Object.values(sidesFor(winner, [stat({ corners: 5 }), stat({ corners: 5 })])) as [number, number])).toBe("DRAW");
  });

  /**
   * The rule that protects the record. A missing count is not a zero: read as one it hands the
   * market to whichever team the provider happened to report, silently and permanently.
   */
  it("refuses to grade when either side is missing", () => {
    const s = sidesFor(winner, [stat({ corners: 7 }), stat({})]);
    expect(s).toEqual({ home: 7, away: null });
    expect(comparisonResult(s.home, s.away)).toBeNull();
    expect(sidesFor(winner, [stat({ corners: 1 })])).toEqual({ home: null, away: null });
  });

  it("does not confuse a genuine nil with a missing count", () => {
    const s = sidesFor(winner, [stat({ corners: 0 }), stat({ corners: 4 })]);
    expect(comparisonResult(s.home, s.away)).toBe("AWAY");
  });
});

describe("saying what was predicted", () => {
  it("names the team for a comparison, rather than printing HOME", () => {
    expect(describeSelection("WINNER", "HOME", null, "Most corners", "Werder Bremen", "Bologna")).toBe(
      "Werder Bremen - most corners",
    );
    expect(describeSelection("WINNER", "AWAY", null, "Most fouls", "Venezia", "Bologna")).toBe("Bologna - most fouls");
    expect(describeSelection("WINNER", "DRAW", null, "Most offsides", "A", "B")).toBe("Equal offsides");
  });

  it("still reads a total the way it always did", () => {
    // The statistic is not repeated: every surface prints it alongside, and including it here
    // rendered "corners - Over 7.5 match corners" on the app's card.
    expect(describeSelection("TOTAL", "OVER", 9.5, "Match corners", "A", "B")).toBe("Over 9.5");
    expect(describeSelection("TOTAL", "UNDER", 23.5, "Match shots", "A", "B")).toBe("Under 23.5");
  });

  it("labels a comparison as most, not as a side", () => {
    expect(marketLabel(winner)).toBe("Most corners");
    expect(marketLabel(total)).toBe("Match corners");
  });
});
