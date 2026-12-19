ALTER TABLE areas ADD COLUMN done INTEGER NOT NULL DEFAULT 0;
ALTER TABLE areas ADD COLUMN archived INTEGER NOT NULL DEFAULT 0;
ALTER TABLE areas ADD COLUMN start_date TEXT;
ALTER TABLE areas ADD COLUMN due_date TEXT;
ALTER TABLE areas ADD COLUMN created_at TEXT NOT NULL DEFAULT '';
ALTER TABLE areas ADD COLUMN updated_at TEXT NOT NULL DEFAULT '';
UPDATE areas SET created_at = datetime('now'), updated_at = datetime('now');

ALTER TABLE projects ADD COLUMN done INTEGER NOT NULL DEFAULT 0;
ALTER TABLE projects ADD COLUMN created_at TEXT NOT NULL DEFAULT '';
ALTER TABLE projects ADD COLUMN updated_at TEXT NOT NULL DEFAULT '';
UPDATE projects SET created_at = datetime('now'), updated_at = datetime('now');

ALTER TABLE tasks ADD COLUMN created_at TEXT NOT NULL DEFAULT '';
ALTER TABLE tasks ADD COLUMN updated_at TEXT NOT NULL DEFAULT '';
UPDATE tasks SET created_at = datetime('now'), updated_at = datetime('now');

ALTER TABLE resources ADD COLUMN archived INTEGER NOT NULL DEFAULT 0;
ALTER TABLE resources ADD COLUMN created_at TEXT NOT NULL DEFAULT '';
ALTER TABLE resources ADD COLUMN updated_at TEXT NOT NULL DEFAULT '';
UPDATE resources SET created_at = datetime('now'), updated_at = datetime('now');
