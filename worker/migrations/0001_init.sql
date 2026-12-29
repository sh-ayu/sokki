-- epoch: このデータベース固有の印。作り直すと変わり、端末は最初から照合し直す。
CREATE TABLE meta (k INTEGER PRIMARY KEY CHECK (k = 1), rev INTEGER NOT NULL, epoch TEXT NOT NULL);
INSERT INTO meta VALUES (1, 0, lower(hex(randomblob(8))));
CREATE TABLE items (
  id TEXT PRIMARY KEY,
  text TEXT NOT NULL,
  created INTEGER NOT NULL,
  updated INTEGER NOT NULL,
  flags INTEGER NOT NULL, -- 1: done, 2: archived, 4: deleted
  rev INTEGER NOT NULL
) WITHOUT ROWID;
CREATE INDEX items_rev ON items (rev);
