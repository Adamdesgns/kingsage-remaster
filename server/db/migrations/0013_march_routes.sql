-- The original time and cost of an in-flight legacy order must survive migration.
-- NULL denotes a pre-routes march or a scout. Only new attacks get sightings.
-- store.ts checks the live schema first. Add all three columns atomically.
BEGIN IMMEDIATE;
ALTER TABLE local_marches ADD COLUMN route TEXT CHECK (route IN ('road', 'woods'));
ALTER TABLE local_marches ADD COLUMN spotted_at TEXT;
ALTER TABLE local_marches ADD COLUMN return_from_fraction REAL CHECK (return_from_fraction BETWEEN 0 AND 1);
CREATE INDEX idx_watched_approaches ON local_marches(target_village_id, spotted_at)
  WHERE kind = 'attack' AND status IN ('outbound', 'awaiting_battle') AND battle_id IS NULL;
COMMIT;
