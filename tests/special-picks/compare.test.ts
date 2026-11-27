import { describe, expect, it } from "vitest";
import { compareTeams, comparisonResult, MIN_COMPARE_SAMPLE } from "@/lib/special-picks/compare";
import type { Observation } from "@/lib/special-picks/assess";

/**
 * Which of two teams records more of a statistic.
 *
 * The thing these tests are really guarding is the sample size. Eight observations against eight
 * make sixty-four pairs, and treating sixty-four as the evidence count would produce confident
 * probabilities out of almost nothing - the same mistake the shrinkage in assess.ts exists to
 * stop, arriving by a different door.
 */
const obs = (values: number[], wasHome: boolean): Observation[] =>
  values.map((value, i) => ({ value, kickoffAt: `2026-11-${String(i + 1).padStart(2, "0")}T12:00:00Z`, wasHome }));

/** Eight each, alternating venue, so venue filtering has too few and falls back. */
const mixed = (values: number[]): Observation[] =>
  values.map((value, i) => ({ value, kickoffAt: `2026-11-${String(i + 1).padStart(2, "0")}T12:00:00Z`, wasHome: i % 2 === 0 }));

describe("comparing two teams on one statistic", () => {
  it("favours the side that records more, without ever claiming certainty", () => {
    // Every home value beats every away value: a clean sweep of all 64 pairings.
    const c = compareTeams(mixed([9, 9, 10, 10, 11, 11, 12, 12]), mixed([2, 2, 3, 3, 4, 4, 5, 5]))!;
    expect(c.observed.HOME).toBe(1);
    // ...and the published figure is not 1.0. Eight matches cannot support certainty.
    expect(c.probability.HOME).toBeCloseTo(0.778, 3);
    expect(c.probability.HOME).toBeLessThan(0.8);
  });

  /**
   * The central guard. If the shrinkage used the 64 pairs instead of the 8 independent matches,
   * a clean sweep would report about 0.95 instead of 0.72.
   */
  it("counts independent matches, not pairings", () => {
    const c = compareTeams(mixed([9, 9, 10, 10, 11, 11, 12, 12]), mixed([2, 2, 3, 3, 4, 4, 5, 5]))!;
    expect(c.sample).toBe(8);
    expect(c.probability.HOME).toBeLessThan(0.8);
  });

  it("splits evenly when the two sides are indistinguishable", () => {
    const same = [5, 6, 7, 8, 5, 6, 7, 8];
    const c = compareTeams(mixed(same), mixed(same))!;
    expect(c.probability.HOME).toBeCloseTo(c.probability.AWAY, 6);
    expect(c.probability.HOME).toBeLessThan(0.5);
  });

  /** On a low-count statistic ties are ordinary, and the market prices them as a third outcome. */
  it("gives real weight to an equal statistical total", () => {
    const c = compareTeams(mixed([1, 2, 2, 3, 1, 2, 2, 3]), mixed([1, 2, 2, 3, 1, 2, 2, 3]))!;
    expect(c.probability.DRAW).toBeGreaterThan(0.2);
  });

  it("always returns three probabilities that sum to one", () => {
    for (const [h, a] of [
      [[9, 9, 10, 10, 11, 11, 12, 12], [2, 2, 3, 3, 4, 4, 5, 5]],
      [[1, 1, 1, 1, 1, 1, 1, 1], [1, 1, 1, 1, 1, 1, 1, 1]],
      [[0, 1, 0, 1, 0, 1, 0, 1], [5, 6, 5, 6, 5, 6, 5, 6]],
    ]) {
      const c = compareTeams(mixed(h), mixed(a))!;
      expect(c.probability.HOME + c.probability.DRAW + c.probability.AWAY).toBeCloseTo(1, 10);
    }
  });

  it("refuses when either side has too little history", () => {
    expect(compareTeams(mixed([5, 5, 5, 5, 5]), mixed([1, 2, 3, 4, 5, 6, 7, 8]))).toBeNull();
    expect(compareTeams(mixed([1, 2, 3, 4, 5, 6, 7, 8]), mixed([5, 5, 5]))).toBeNull();
    expect(compareTeams([], [])).toBeNull();
  });

  it("accepts exactly the minimum sample", () => {
    const n = MIN_COMPARE_SAMPLE;
    expect(compareTeams(mixed(Array(n).fill(5)), mixed(Array(n).fill(3)))).not.toBeNull();
  });
});

describe("home advantage, which is the fixture that is actually being played", () => {
  it("compares the home side's home matches with the away side's away matches when it can", () => {
    // At home the first side records 10; away from home it records 2. The away side is the
    // mirror. A venue-blind comparison would call this even; the venue-matched one must not.
    const h = [...obs([10, 10, 10, 10, 10, 10], true), ...obs([2, 2, 2, 2, 2, 2], false)];
    const a = [...obs([10, 10, 10, 10, 10, 10], true), ...obs([2, 2, 2, 2, 2, 2], false)];
    const c = compareTeams(h, a)!;
    expect(c.venueMatched).toBe(true);
    expect(c.used).toEqual({ home: 6, away: 6 });
    expect(c.mean).toEqual({ home: 10, away: 2 });
    expect(c.probability.HOME).toBeGreaterThan(c.probability.AWAY);
  });

  /**
   * A venue-pure estimate from four matches is worse than a mixed one from ten, so the filter is
   * a preference and the fallback has to say it fell back.
   */
  it("falls back to the full sample when the venue split is too thin, and says so", () => {
    const h = [...obs([10, 10, 10], true), ...obs([9, 9, 9, 9, 9], false)];
    const a = [...obs([1, 1, 1, 1, 1], true), ...obs([2, 2, 2], false)];
    const c = compareTeams(h, a)!;
    expect(c.venueMatched).toBe(false);
    expect(c.used).toEqual({ home: 8, away: 8 });
  });

  it("can be asked to ignore venue entirely", () => {
    const h = [...obs([10, 10, 10, 10, 10, 10], true), ...obs([2, 2, 2, 2, 2, 2], false)];
    const a = [...obs([10, 10, 10, 10, 10, 10], true), ...obs([2, 2, 2, 2, 2, 2], false)];
    const c = compareTeams(h, a, { atVenue: false })!;
    expect(c.venueMatched).toBe(false);
    expect(c.probability.HOME).toBeCloseTo(c.probability.AWAY, 6);
  });
});

describe("settling a comparison from the finished match", () => {
  it("reads the three outcomes off the two counts", () => {
    expect(comparisonResult(7, 3)).toBe("HOME");
    expect(comparisonResult(3, 7)).toBe("AWAY");
    expect(comparisonResult(5, 5)).toBe("DRAW");
    expect(comparisonResult(0, 0)).toBe("DRAW");
  });

  /**
   * The rule that keeps the published record honest. A missing count is not a zero: reading it as
   * one hands the market to whichever side the provider happened to report.
   */
  it("refuses to grade when either count is missing", () => {
    expect(comparisonResult(null, 3)).toBeNull();
    expect(comparisonResult(7, null)).toBeNull();
    expect(comparisonResult(undefined, undefined)).toBeNull();
    expect(comparisonResult(Number.NaN, 2)).toBeNull();
  });

  it("does not treat a zero count as missing", () => {
    expect(comparisonResult(0, 4)).toBe("AWAY");
    expect(comparisonResult(4, 0)).toBe("HOME");
  });
});
