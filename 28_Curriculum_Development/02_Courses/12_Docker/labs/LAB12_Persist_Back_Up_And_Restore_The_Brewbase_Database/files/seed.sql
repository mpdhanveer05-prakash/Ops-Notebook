-- C12-LAB12 seed data: 25 confirmed Brewbase orders (invented teaching data).
CREATE TABLE orders (
  id serial PRIMARY KEY,
  item text NOT NULL,
  qty integer NOT NULL,
  status text NOT NULL DEFAULT 'PENDING'
);
INSERT INTO orders (item, qty, status)
SELECT (ARRAY['espresso', 'latte', 'cold-brew', 'croissant'])[1 + g % 4], 1 + g % 3, 'CONFIRMED'
FROM generate_series(1, 25) AS g;
