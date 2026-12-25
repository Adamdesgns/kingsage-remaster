-- Keep the committed effects beside the engine outcome. Older battles have
-- no receipt, so their original losses and replay remain available on their own.
ALTER TABLE local_battle_sessions ADD COLUMN settlement_json TEXT;
