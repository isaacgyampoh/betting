-- Statistical winner markets: which side records more of a statistic, quoted home/draw/away.
--
-- Both changes are additive and safe on a populated table. `market_structure` carries a default
-- so every row published before winners existed reads back as the TOTAL it was, and `line` drops
-- its NOT NULL because a comparison market has no line - it compares two counts. Nothing is
-- rewritten and no historical prediction changes.
ALTER TABLE "special_picks" ADD COLUMN "market_structure" TEXT NOT NULL DEFAULT 'TOTAL';
ALTER TABLE "special_picks" ALTER COLUMN "line" DROP NOT NULL;
ALTER TABLE "special_pick_odds" ALTER COLUMN "line" DROP NOT NULL;
