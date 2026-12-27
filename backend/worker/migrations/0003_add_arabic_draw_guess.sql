PRAGMA foreign_keys=OFF;
CREATE TABLE rooms_new (
  code TEXT PRIMARY KEY,
  game TEXT NOT NULL CHECK (game IN ('Memory','XO','Hangman','Mastermind','Connect 4','Ludo','Battleship','Dots & Boxes','ارسم وخمّن')),
  players TEXT NOT NULL,
  turn TEXT NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('waiting','playing','finished')),
  public_state TEXT NOT NULL,
  private_state TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  version INTEGER NOT NULL DEFAULT 0
);
INSERT INTO rooms_new (code,game,players,turn,status,public_state,private_state,created_at,updated_at,version)
SELECT code,game,players,turn,status,public_state,private_state,created_at,updated_at,version FROM rooms;
DROP TABLE rooms;
ALTER TABLE rooms_new RENAME TO rooms;
CREATE INDEX IF NOT EXISTS idx_rooms_created_at ON rooms(created_at);
PRAGMA foreign_keys=ON;
