-- EXPAND: add the new column as nullable, copy existing data. The old version never reads it.
ALTER TABLE orders ADD COLUMN item TEXT;
UPDATE orders SET item = item_name WHERE item IS NULL;
