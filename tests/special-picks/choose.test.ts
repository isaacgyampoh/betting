import { describe, expect, it } from "vitest";
import { choose, combinedOdds, explainChoice, SPECIAL_BAND, SPECIAL_IDEAL, SPECIAL_LEGS } from "@/lib/services/special-picks";

/**
 * Which matches go on the day's slip.
 *
 * The slip is the product, so the combination is what is chosen - not the best legs, which is how
 * a day's research once went out as 1.08 and 1.23, each defensible alone and together worth 1.33.
 * The rules pull against each other: land near 2.00, never put two lines from one match on the
 * same accumulator, and never add a leg just to reach the target.
 */
const cand = (id: string, kind: string, rating: number, odds: number, probability = 0.8) =>
  ({
    candidate: {
      event: { externalId: id, home: `H${id}`, away: `A${id}`, kickoffAt: new Date(), competition: null, country: null, status: "NOT_STARTED" },
      bookmaker: "sportybet",
      market: { kind, side: "MATCH", period: "FT", structure: "TOTAL" },
      rawMarketName: "x",
      line: 9.5,
      outcome: "OVER",
      odds,
    },
    statsFixtureId: Number(id.replace(/\D/g, "")) || 1,
    rating,
    confidence: "medium",
    probability,
    reason: "",
    evidence: { sample: 8 },
  }) as unknown as Parameters<typeof choose>[0][number];

const total = (picks: ReturnType<typeof choose>) => picks.reduce((t, p) => t * p.candidate.odds, 1);

describe("building the day's slip", () => {
  it("combines two matches whose prices land on the target", () => {
    const got = choose([cand("m1", "CORNERS", 80, 1.45), cand("m2", "SHOTS", 75, 1.4)]);

    expect(got).toHaveLength(2);
    expect(total(got)).toBeCloseTo(2.03, 5);
  });

  it("takes three when three are what reaches the target", () => {
    // No pair gets there: 1.27 x 1.27 is 1.61. All three make 2.05.
    const got = choose([
      cand("m1", "CORNERS", 80, 1.27),
      cand("m2", "SHOTS", 79, 1.27),
      cand("m3", "SHOTS_ON_TARGET", 78, 1.27),
    ]);

    expect(got).toHaveLength(3);
    expect(total(got)).toBeGreaterThanOrEqual(SPECIAL_BAND.min);
  });

  it("never puts more than three on a slip", () => {
    const got = choose([
      cand("m1", "CORNERS", 80, 1.2),
      cand("m2", "SHOTS", 79, 1.2),
      cand("m3", "SHOTS_ON_TARGET", 78, 1.2),
      cand("m4", "CORNERS", 77, 1.2),
      cand("m5", "SHOTS", 76, 1.2),
    ]);
    expect(got.length).toBeLessThanOrEqual(SPECIAL_LEGS.max);
  });

  // Nothing is added to reach the target, and nothing short of it is published.
  it("publishes nothing when no combination reaches the target", () => {
    const got = choose([cand("m1", "CORNERS", 90, 1.2), cand("m2", "SHOTS", 89, 1.2)]);
    expect(got).toEqual([]);
  });

  it("publishes nothing when every combination overshoots the band", () => {
    const got = choose([cand("m1", "CORNERS", 90, 1.9), cand("m2", "SHOTS", 89, 1.9)]);
    expect(got).toEqual([]);
    expect(1.9 * 1.9).toBeGreaterThan(SPECIAL_BAND.max);
  });

  it("never publishes a single selection, however long its price", () => {
    expect(choose([cand("m1", "CORNERS", 95, 2.0)])).toEqual([]);
  });

  // Two lines on one match are nearly one bet, and an accumulator whose legs cannot fail
  // independently is not an accumulator.
  it("never puts two selections from the same match on the slip", () => {
    const got = choose([cand("m1", "CORNERS", 90, 1.45), cand("m1", "SHOTS", 89, 1.4), cand("m2", "CORNERS", 50, 1.4)]);

    expect(new Set(got.map((c) => c.candidate.event.externalId)).size).toBe(got.length);
  });
});

describe("choosing between the combinations that reach it", () => {
  it("prefers the one most likely to come in", () => {
    const got = choose([
      cand("m1", "CORNERS", 60, 1.45, 0.9),
      cand("m2", "SHOTS", 59, 1.4, 0.9),
      cand("m3", "CORNERS", 95, 1.45, 0.7),
      cand("m4", "SHOTS", 94, 1.4, 0.7),
    ]);

    // m3 and m4 rate highest. m1 and m2 are likelier, and the slip is a bet, not a ranking.
    expect(got.map((c) => c.candidate.event.externalId).sort()).toEqual(["m1", "m2"]);
  });

  it("prefers landing inside 1.99-2.01 over merely inside the band", () => {
    const got = choose([
      cand("m1", "CORNERS", 80, 1.42),
      cand("m2", "SHOTS", 79, 1.41),
      cand("m3", "CORNERS", 78, 1.4),
      cand("m4", "SHOTS", 77, 1.5),
    ]);

    const t = total(got);
    expect(t).toBeGreaterThanOrEqual(SPECIAL_IDEAL.min);
    expect(t).toBeLessThanOrEqual(SPECIAL_IDEAL.max);
  });

  it("keeps every published slip inside the band", () => {
    const got = choose([
      cand("m1", "CORNERS", 80, 1.33),
      cand("m2", "SHOTS", 79, 1.5),
      cand("m3", "SHOTS_ON_TARGET", 78, 1.45),
      cand("m4", "CORNERS", 77, 1.2),
    ]);

    expect(got.length).toBeGreaterThanOrEqual(SPECIAL_LEGS.min);
    expect(total(got)).toBeGreaterThanOrEqual(SPECIAL_BAND.min);
    expect(total(got)).toBeLessThanOrEqual(SPECIAL_BAND.max);
  });
});

describe("the combined price", () => {
  it("is the legs multiplied, not added", () => {
    expect(combinedOdds([1.45, 1.4])).toBe(2.03);
    expect(combinedOdds([1.27, 1.27, 1.27])).toBe(2.048);
  });

  it("is one for an empty slip, so a missing leg cannot read as a price", () => {
    expect(combinedOdds([])).toBe(1);
  });
});

/**
 * The four-day drought of 2026-11-23 to 2026-11-26, and why widening the band was the fix.
 *
 * These pin the real measurement rather than the rule in the abstract. On 2026-11-27 the generator
 * found nine selections that passed every quality gate and published nothing, and the reason was
 * not visible anywhere: `choose` returns an empty array both when the research was poor and when
 * the research was fine and no subset of it multiplied into the band, which are opposite problems.
 *
 * The numbers below are the ones the live run actually produced.
 */
describe("the day nine good selections published nothing", () => {
  /** The real shape: nine candidates, six of them on one fixture, three fixtures in all. */
  const realDay = () => [
    cand("brno", "SHOTS", 60.3, 2.31, 0.62),
    cand("brno", "SHOTS_ON_TARGET", 59.6, 2.17, 0.65),
    cand("qadsiah", "SHOTS", 58.5, 2.01, 0.67),
    cand("brno", "SHOTS", 69.2, 1.97, 0.75),
    cand("brno", "SHOTS", 67.0, 1.69, 0.75),
    cand("brno", "SHOTS_ON_TARGET", 61.0, 1.69, 0.7),
    cand("qadsiah", "SHOTS_ON_TARGET", 64.3, 1.65, 0.75),
    cand("brno", "SHOTS", 66.1, 1.5, 0.75),
    cand("alanya", "SHOTS", 60.8, 1.49, 0.73),
  ];

  it("explains the refusal instead of just producing nothing", () => {
    const d = explainChoice(realDay());
    expect(d.candidates).toHaveLength(9);
    // Six of the nine sit on one match, which is what makes the day unwinnable: two lines on one
    // fixture are nearly one bet, so most of the combinations were never available.
    expect(d.fixtures).toBe(3);
    expect(d.combinations.considered).toBe(120);
    expect(d.combinations.sameFixture).toBe(88);
    // Everything legitimate overshot. Nothing was too cheap - the edge gate had already removed
    // the cheap legs, which is precisely why the ceiling became the binding constraint.
    expect(d.combinations.belowBand).toBe(0);
    expect(d.combinations.inBand).toBeGreaterThan(0);
  });

  /**
   * `nearest` is the list of combinations that missed, so that a day which published nothing can
   * still say how close it came. Anything inside the band is not a miss and must not appear in it
   * - under the widened band 2.235 is the slip itself, and listing it as a near miss would be the
   * diagnostic describing its own success as a failure.
   */
  it("lists only the combinations that missed, closest first", () => {
    const d = explainChoice(realDay());
    expect(d.nearest.length).toBeGreaterThan(0);
    for (const n of d.nearest) {
      const inBand = n.total >= SPECIAL_BAND.min - 1e-9 && n.total <= SPECIAL_BAND.max + 1e-9;
      expect(inBand, `${n.total} is inside the band and is not a miss`).toBe(false);
      expect(n.miss).toBeGreaterThan(0);
    }
    expect(d.nearest.map((n) => n.miss)).toEqual([...d.nearest.map((n) => n.miss)].sort((a, b) => a - b));
  });

  it("publishes that pair under the widened band", () => {
    const got = choose(realDay());
    expect(got.length).toBeGreaterThanOrEqual(2);
    expect(total(got)).toBeLessThanOrEqual(SPECIAL_BAND.max + 1e-9);
    expect(total(got)).toBeGreaterThanOrEqual(SPECIAL_BAND.min - 1e-9);
    // Never two lines on the same match, however well they price.
    expect(new Set(got.map((p) => p.candidate.event.externalId)).size).toBe(got.length);
  });

  /**
   * The floor is the half of the band that must not move far. It is what stopped the slip being
   * padded with near-certainties, which is how 1.04 x 1.20 = 1.248 was once a day's work.
   */
  it("still refuses a pair of short prices that adds up to nothing", () => {
    expect(choose([cand("m1", "SHOTS", 80, 1.04, 0.84), cand("m2", "CORNERS", 79, 1.2, 0.89)])).toEqual([]);
  });

  it("still refuses a combination that is no longer about two odds", () => {
    expect(choose([cand("m1", "SHOTS", 80, 1.9, 0.6), cand("m2", "CORNERS", 79, 1.8, 0.6)])).toEqual([]);
  });

  it("counts a day with no candidates at all as a different thing from a day that overshot", () => {
    const empty = explainChoice([]);
    expect(empty.candidates).toHaveLength(0);
    expect(empty.combinations.considered).toBe(0);
    expect(empty.fixtures).toBe(0);
  });
});

/**
 * Comparisons are preferred, but never at the cost of the slip.
 *
 * The instruction pulls two ways: make statistical winners the primary focus, and never choose an
 * inferior winner just to avoid a total. The only honest reconciliation is a tie-break - it
 * decides between equals and is powerless anywhere else.
 */
describe("preferring statistical winners without lowering the bar", () => {
  const winner = (id: string, kind: string, rating: number, odds: number, probability: number) => {
    const c = cand(id, kind, rating, odds, probability) as unknown as { candidate: { market: Record<string, unknown> } };
    c.candidate.market = { ...c.candidate.market, structure: "WINNER" };
    return c as unknown as Parameters<typeof choose>[0][number];
  };

  it("takes the comparison when two slips are otherwise identical", () => {
    const got = choose([
      cand("m1", "CORNERS", 80, 1.4, 0.8),
      cand("m2", "SHOTS", 79, 1.4, 0.8),
      winner("m3", "CORNERS", 80, 1.4, 0.8),
      winner("m4", "SHOTS", 79, 1.4, 0.8),
    ]);
    expect(got).toHaveLength(2);
    expect(got.every((p) => p.candidate.market.structure === "WINNER")).toBe(true);
  });

  /** The guard that matters: a better total still wins. The tie-break sits below the chance. */
  it("never takes a worse comparison over a better total", () => {
    const got = choose([
      cand("m1", "CORNERS", 80, 1.4, 0.9),
      cand("m2", "SHOTS", 79, 1.4, 0.9),
      winner("m3", "CORNERS", 80, 1.4, 0.6),
      winner("m4", "SHOTS", 79, 1.4, 0.6),
    ]);
    expect(got.every((p) => p.candidate.market.structure === "TOTAL")).toBe(true);
  });

  it("still publishes an all-total slip when no comparison qualifies", () => {
    const got = choose([cand("m1", "CORNERS", 80, 1.45, 0.8), cand("m2", "SHOTS", 75, 1.4, 0.8)]);
    expect(got).toHaveLength(2);
    expect(got.every((p) => p.candidate.market.structure === "TOTAL")).toBe(true);
  });

  it("counts qualifying candidates by structure, so the day's mix is visible", () => {
    const d = explainChoice([
      cand("m1", "CORNERS", 80, 1.4, 0.8),
      winner("m2", "SHOTS", 79, 1.4, 0.8),
      winner("m3", "FOULS", 78, 1.4, 0.8),
    ]);
    expect(d.byStructure).toEqual({ TOTAL: 1, WINNER: 2 });
    expect(d.candidates.filter((c) => c.structure === "WINNER")).toHaveLength(2);
  });
});
