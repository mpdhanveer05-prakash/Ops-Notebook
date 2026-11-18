-- CONTRACT: remove the old column. Run only after no running version reads or writes item_name.
ALTER TABLE orders DROP COLUMN item_name;
