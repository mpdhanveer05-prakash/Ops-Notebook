-- C01-LAB15: the Brewbase menu table and its 20 items.
-- Plain SQL that runs unchanged in PostgreSQL (psql -f) and in SQLite (sqlite3 db < file).
-- Re-running it starts again from a fresh table.

DROP TABLE IF EXISTS menu_items;

CREATE TABLE menu_items (
  item_id     INTEGER PRIMARY KEY,
  name        TEXT    NOT NULL UNIQUE,
  category    TEXT    NOT NULL,
  price_cents INTEGER NOT NULL CHECK (price_cents > 0),
  available   TEXT    NOT NULL CHECK (available IN ('yes', 'no'))
);

INSERT INTO menu_items (item_id, name, category, price_cents, available) VALUES
  (1, 'Espresso', 'coffee', 240, 'yes'),
  (2, 'Double espresso', 'coffee', 300, 'yes'),
  (3, 'Americano', 'coffee', 280, 'yes'),
  (4, 'Flat white', 'coffee', 340, 'yes'),
  (5, 'Cappuccino', 'coffee', 330, 'yes'),
  (6, 'Café au lait', 'coffee', 320, 'yes'),
  (7, 'Caffè latte', 'coffee', 350, 'yes'),
  (8, 'Crème brûlée latte', 'coffee', 420, 'yes'),
  (9, 'Mocha', 'coffee', 390, 'yes'),
  (10, 'Cold brew', 'coffee', 360, 'yes'),
  (11, 'Masala chai', 'tea', 310, 'yes'),
  (12, 'Matcha latte', 'tea', 380, 'yes'),
  (13, 'Earl Grey', 'tea', 250, 'yes'),
  (14, 'Hot chocolate', 'other', 320, 'yes'),
  (15, 'Mango lassi', 'other', 350, 'no'),
  (16, 'Croissant', 'food', 220, 'yes'),
  (17, 'Pain au chocolat', 'food', 260, 'yes'),
  (18, 'Banana bread', 'food', 280, 'yes'),
  (19, 'Jalapeño cornbread', 'food', 290, 'no'),
  (20, 'Crêpe with honey', 'food', 450, 'no');
