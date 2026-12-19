CREATE TABLE areas (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  category TEXT NOT NULL
);
CREATE TABLE projects (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  area_id INTEGER REFERENCES areas(id),
  start_date TEXT,
  due_date TEXT,
  archived INTEGER NOT NULL
);
CREATE TABLE tasks (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  project_id INTEGER REFERENCES projects(id),
  start_date TEXT,
  due_date TEXT,
  urgency TEXT NOT NULL,
  energy TEXT NOT NULL,
  completed INTEGER NOT NULL,
  inbox INTEGER NOT NULL,
  archived INTEGER NOT NULL
);
CREATE TABLE resources (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  area_id INTEGER REFERENCES areas(id),
  resource_type TEXT NOT NULL,
  source TEXT NOT NULL
);
CREATE TABLE project_resources (
  project_id INTEGER NOT NULL REFERENCES projects(id),
  resource_id INTEGER NOT NULL REFERENCES resources(id),
  PRIMARY KEY (project_id, resource_id)
);
