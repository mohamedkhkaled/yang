CREATE TABLE IF NOT EXISTS rooms (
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
CREATE INDEX IF NOT EXISTS idx_rooms_created_at ON rooms(created_at);
