CREATE TABLE orders (
  id        INTEGER PRIMARY KEY AUTOINCREMENT,
  item_name TEXT    NOT NULL,
  qty       INTEGER NOT NULL DEFAULT 1
);
INSERT INTO orders (item_name, qty) VALUES ('flat white', 2), ('masala chai', 1);
