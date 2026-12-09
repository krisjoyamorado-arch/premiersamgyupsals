-- Premier Samgyupsal inventory database
-- Target: MySQL 8.0.16+ (MariaDB support for JSON_TABLE/CHECK constraints varies).
-- The PHP API continues to exchange the existing application-state JSON shape;
-- this file stores that state in related tables instead of a JSON state blob.
-- Table triggers are row-level: every affected row is validated, audited, or protected.

CREATE DATABASE IF NOT EXISTS `premier_samgyupsal`
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;
USE `premier_samgyupsal`;

DROP TRIGGER IF EXISTS trg_inventory_state_before_insert;
DROP TRIGGER IF EXISTS trg_inventory_state_before_update;
DROP TRIGGER IF EXISTS trg_inventory_state_after_update;
DROP TRIGGER IF EXISTS trg_inventory_sync_after_insert;
DROP TRIGGER IF EXISTS trg_inventory_sync_after_update;
DROP TRIGGER IF EXISTS trg_stock_transaction_before_insert;
DROP TRIGGER IF EXISTS trg_stock_transaction_before_update;
DROP TRIGGER IF EXISTS trg_stock_transaction_before_delete;
DROP TRIGGER IF EXISTS trg_inventory_item_after_insert;
DROP TRIGGER IF EXISTS trg_inventory_item_after_update;
DROP TRIGGER IF EXISTS trg_inventory_item_after_delete;
DROP TRIGGER IF EXISTS trg_inventory_user_before_insert;
DROP TRIGGER IF EXISTS trg_inventory_user_before_update;
DROP TRIGGER IF EXISTS trg_inventory_user_before_delete;
DROP TRIGGER IF EXISTS trg_item_category_before_insert;
DROP TRIGGER IF EXISTS trg_item_category_before_update;
DROP TRIGGER IF EXISTS trg_measurement_unit_before_insert;
DROP TRIGGER IF EXISTS trg_measurement_unit_before_update;
DROP TRIGGER IF EXISTS trg_supplier_before_insert;
DROP TRIGGER IF EXISTS trg_supplier_before_update;
DROP TRIGGER IF EXISTS trg_inventory_settings_before_update;
DROP TRIGGER IF EXISTS trg_inventory_settings_before_delete;
DROP TRIGGER IF EXISTS trg_inventory_activity_before_update;
DROP TRIGGER IF EXISTS trg_inventory_activity_before_delete;
DROP TRIGGER IF EXISTS trg_inventory_item_audit_before_update;
DROP TRIGGER IF EXISTS trg_inventory_item_audit_before_delete;
DROP TRIGGER IF EXISTS trg_inventory_sync_audit_before_update;
DROP TRIGGER IF EXISTS trg_inventory_sync_audit_before_delete;
DROP TRIGGER IF EXISTS trg_inventory_sync_state_before_delete;

DROP PROCEDURE IF EXISTS sp_get_inventory_state;
DROP PROCEDURE IF EXISTS sp_save_inventory_state;
DROP PROCEDURE IF EXISTS sp_add_inventory_item;
DROP PROCEDURE IF EXISTS sp_update_inventory_item;
DROP PROCEDURE IF EXISTS sp_delete_inventory_item;
DROP PROCEDURE IF EXISTS sp_restock_item;
DROP PROCEDURE IF EXISTS sp_deduct_stock;
DROP PROCEDURE IF EXISTS sp_migrate_legacy_inventory_state;
DROP PROCEDURE IF EXISTS sp_seed_demo_data;

DROP FUNCTION IF EXISTS fn_inventory_item_count;
DROP FUNCTION IF EXISTS fn_inventory_low_stock_count;
DROP FUNCTION IF EXISTS fn_item_stock_status;

CREATE TABLE IF NOT EXISTS item_categories (
  category_id SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
  category_name VARCHAR(80) NOT NULL,
  PRIMARY KEY (category_id),
  UNIQUE KEY uq_item_categories_name (category_name)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS measurement_units (
  unit_id SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
  unit_code VARCHAR(20) NOT NULL,
  PRIMARY KEY (unit_id),
  UNIQUE KEY uq_measurement_units_code (unit_code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS suppliers (
  supplier_id INT UNSIGNED NOT NULL AUTO_INCREMENT,
  supplier_name VARCHAR(120) NOT NULL,
  PRIMARY KEY (supplier_id),
  UNIQUE KEY uq_suppliers_name (supplier_name)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS inventory_users (
  user_id VARCHAR(64) NOT NULL,
  username VARCHAR(30) NOT NULL,
  password VARCHAR(255) NOT NULL,
  full_name VARCHAR(60) NOT NULL,
  role VARCHAR(10) NOT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (user_id),
  UNIQUE KEY uq_inventory_users_username (username),
  CONSTRAINT chk_inventory_users_role CHECK (role IN ('Owner', 'Staff'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS inventory_items (
  item_id VARCHAR(64) NOT NULL,
  item_name VARCHAR(60) NOT NULL,
  category_id SMALLINT UNSIGNED NOT NULL,
  unit_id SMALLINT UNSIGNED NOT NULL,
  supplier_id INT UNSIGNED NULL,
  quantity_on_hand DECIMAL(12,3) NOT NULL DEFAULT 0.000,
  minimum_quantity DECIMAL(12,3) NOT NULL DEFAULT 0.000,
  expiry_date DATE NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (item_id),
  UNIQUE KEY uq_inventory_items_name (item_name),
  KEY ix_inventory_items_category (category_id),
  KEY ix_inventory_items_unit (unit_id),
  KEY ix_inventory_items_supplier (supplier_id),
  CONSTRAINT fk_inventory_items_category FOREIGN KEY (category_id)
    REFERENCES item_categories (category_id) ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_inventory_items_unit FOREIGN KEY (unit_id)
    REFERENCES measurement_units (unit_id) ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_inventory_items_supplier FOREIGN KEY (supplier_id)
    REFERENCES suppliers (supplier_id) ON UPDATE CASCADE ON DELETE SET NULL,
  CONSTRAINT chk_inventory_items_quantity CHECK (quantity_on_hand >= 0),
  CONSTRAINT chk_inventory_items_minimum CHECK (minimum_quantity >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS inventory_item_audit (
  audit_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  item_id VARCHAR(64) NOT NULL,
  operation_type VARCHAR(10) NOT NULL,
  old_item_name VARCHAR(60) NULL,
  new_item_name VARCHAR(60) NULL,
  old_category_id SMALLINT UNSIGNED NULL,
  new_category_id SMALLINT UNSIGNED NULL,
  old_unit_id SMALLINT UNSIGNED NULL,
  new_unit_id SMALLINT UNSIGNED NULL,
  old_supplier_id INT UNSIGNED NULL,
  new_supplier_id INT UNSIGNED NULL,
  old_quantity_on_hand DECIMAL(12,3) NULL,
  new_quantity_on_hand DECIMAL(12,3) NULL,
  old_minimum_quantity DECIMAL(12,3) NULL,
  new_minimum_quantity DECIMAL(12,3) NULL,
  old_expiry_date DATE NULL,
  new_expiry_date DATE NULL,
  changed_at TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (audit_id),
  KEY ix_inventory_item_audit_item_date (item_id, changed_at),
  CONSTRAINT chk_inventory_item_audit_operation
    CHECK (operation_type IN ('INSERT', 'UPDATE', 'DELETE', 'SNAPSHOT'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS stock_transactions (
  transaction_id VARCHAR(64) NOT NULL,
  item_id VARCHAR(64) NULL,
  item_name_snapshot VARCHAR(60) NOT NULL,
  movement_type VARCHAR(3) NOT NULL,
  quantity DECIMAL(12,3) NOT NULL,
  note VARCHAR(255) NOT NULL DEFAULT '',
  is_waste TINYINT(1) NOT NULL DEFAULT 0,
  transaction_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  recorded_by_user_id VARCHAR(64) NULL,
  recorded_by_name VARCHAR(60) NOT NULL DEFAULT 'Demo',
  PRIMARY KEY (transaction_id),
  KEY ix_stock_transactions_item_date (item_id, transaction_at),
  KEY ix_stock_transactions_date_type (transaction_at, movement_type),
  KEY ix_stock_transactions_user (recorded_by_user_id),
  CONSTRAINT fk_stock_transactions_item FOREIGN KEY (item_id)
    REFERENCES inventory_items (item_id) ON UPDATE CASCADE ON DELETE SET NULL,
  CONSTRAINT fk_stock_transactions_user FOREIGN KEY (recorded_by_user_id)
    REFERENCES inventory_users (user_id) ON UPDATE CASCADE ON DELETE SET NULL,
  CONSTRAINT chk_stock_transactions_type CHECK (movement_type IN ('in', 'out')),
  CONSTRAINT chk_stock_transactions_quantity CHECK (quantity > 0),
  CONSTRAINT chk_stock_transactions_waste CHECK (is_waste IN (0, 1))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS inventory_settings (
  settings_id TINYINT UNSIGNED NOT NULL,
  expiry_warning_days SMALLINT UNSIGNED NOT NULL DEFAULT 7,
  PRIMARY KEY (settings_id),
  CONSTRAINT chk_inventory_settings_singleton CHECK (settings_id = 1),
  CONSTRAINT chk_inventory_settings_expiry CHECK (expiry_warning_days BETWEEN 1 AND 365)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS inventory_activity (
  activity_id VARCHAR(64) NOT NULL,
  activity_text VARCHAR(255) NOT NULL,
  activity_type VARCHAR(20) NOT NULL DEFAULT 'info',
  activity_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (activity_id),
  KEY ix_inventory_activity_date (activity_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS inventory_sync_state (
  singleton_id TINYINT UNSIGNED NOT NULL,
  revision BIGINT UNSIGNED NOT NULL DEFAULT 0,
  updated_at TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (singleton_id),
  CONSTRAINT chk_inventory_sync_singleton CHECK (singleton_id = 1)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS inventory_sync_audit (
  audit_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  revision BIGINT UNSIGNED NOT NULL,
  item_count INT UNSIGNED NOT NULL,
  low_stock_count INT UNSIGNED NOT NULL,
  changed_at TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (audit_id),
  KEY ix_inventory_sync_audit_revision (revision)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

INSERT IGNORE INTO inventory_settings (settings_id, expiry_warning_days) VALUES (1, 7);
INSERT IGNORE INTO inventory_sync_state (singleton_id, revision) VALUES (1, 0);

DELIMITER $$

CREATE FUNCTION fn_inventory_item_count()
RETURNS INT UNSIGNED
READS SQL DATA
BEGIN
  DECLARE item_total INT UNSIGNED DEFAULT 0;
  SELECT COUNT(*) INTO item_total FROM inventory_items;
  RETURN item_total;
END$$

CREATE FUNCTION fn_inventory_low_stock_count()
RETURNS INT UNSIGNED
READS SQL DATA
BEGIN
  DECLARE low_stock_total INT UNSIGNED DEFAULT 0;
  SELECT COUNT(*) INTO low_stock_total
  FROM inventory_items
  WHERE quantity_on_hand <= minimum_quantity;
  RETURN low_stock_total;
END$$

CREATE FUNCTION fn_item_stock_status(p_item_id VARCHAR(64))
RETURNS VARCHAR(20)
NOT DETERMINISTIC
READS SQL DATA
BEGIN
  DECLARE current_quantity DECIMAL(12,3);
  DECLARE minimum_quantity DECIMAL(12,3);
  DECLARE current_expiry DATE;
  DECLARE warning_days SMALLINT UNSIGNED DEFAULT 7;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET current_quantity = NULL;

  SELECT quantity_on_hand, inventory_items.minimum_quantity, expiry_date
    INTO current_quantity, minimum_quantity, current_expiry
  FROM inventory_items
  WHERE item_id = p_item_id;

  IF current_quantity IS NULL THEN
    RETURN 'Not found';
  END IF;
  IF current_quantity <= 0 THEN
    RETURN 'Out of stock';
  END IF;
  IF current_expiry IS NOT NULL AND current_expiry < CURRENT_DATE() THEN
    RETURN 'Expired';
  END IF;
  IF current_quantity <= minimum_quantity THEN
    RETURN 'Low stock';
  END IF;

  SELECT expiry_warning_days INTO warning_days
  FROM inventory_settings
  WHERE settings_id = 1;
  IF current_expiry IS NOT NULL
     AND current_expiry <= DATE_ADD(CURRENT_DATE(), INTERVAL warning_days DAY) THEN
    RETURN 'Expiring soon';
  END IF;
  RETURN 'In stock';
END$$

CREATE TRIGGER trg_stock_transaction_before_insert
BEFORE INSERT ON stock_transactions
FOR EACH ROW
BEGIN
  DECLARE affected_rows INT DEFAULT 0;

  IF COALESCE(@inventory_state_sync, 0) <> 1 THEN
    IF NEW.item_id IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A stock movement must reference an inventory item';
    END IF;

    IF NEW.movement_type = 'out' THEN
      UPDATE inventory_items
      SET quantity_on_hand = quantity_on_hand - NEW.quantity
      WHERE item_id = NEW.item_id AND quantity_on_hand >= NEW.quantity;
      SET affected_rows = ROW_COUNT();
      IF affected_rows = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Insufficient stock for this deduction';
      END IF;
    ELSE
      UPDATE inventory_items
      SET quantity_on_hand = quantity_on_hand + NEW.quantity
      WHERE item_id = NEW.item_id;
      SET affected_rows = ROW_COUNT();
      IF affected_rows = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inventory item not found for restock';
      END IF;
    END IF;
  END IF;
END$$

CREATE TRIGGER trg_stock_transaction_before_update
BEFORE UPDATE ON stock_transactions
FOR EACH ROW
BEGIN
  DECLARE affected_rows INT DEFAULT 0;

  IF COALESCE(@inventory_state_sync, 0) <> 1 THEN
    IF NEW.item_id IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A stock movement must reference an inventory item';
    END IF;

    IF OLD.item_id IS NOT NULL THEN
      IF OLD.movement_type = 'in' THEN
        UPDATE inventory_items
        SET quantity_on_hand = quantity_on_hand - OLD.quantity
        WHERE item_id = OLD.item_id AND quantity_on_hand >= OLD.quantity;
        SET affected_rows = ROW_COUNT();
        IF affected_rows = 0 THEN
          SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot revise this restock because its stock has since been used';
        END IF;
      ELSE
        UPDATE inventory_items
        SET quantity_on_hand = quantity_on_hand + OLD.quantity
        WHERE item_id = OLD.item_id;
      END IF;
    END IF;

    IF NEW.movement_type = 'out' THEN
      UPDATE inventory_items
      SET quantity_on_hand = quantity_on_hand - NEW.quantity
      WHERE item_id = NEW.item_id AND quantity_on_hand >= NEW.quantity;
      SET affected_rows = ROW_COUNT();
      IF affected_rows = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Insufficient stock for this deduction';
      END IF;
    ELSE
      UPDATE inventory_items
      SET quantity_on_hand = quantity_on_hand + NEW.quantity
      WHERE item_id = NEW.item_id;
      SET affected_rows = ROW_COUNT();
      IF affected_rows = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inventory item not found for restock';
      END IF;
    END IF;
  END IF;
END$$

CREATE TRIGGER trg_stock_transaction_before_delete
BEFORE DELETE ON stock_transactions
FOR EACH ROW
BEGIN
  DECLARE affected_rows INT DEFAULT 0;

  IF COALESCE(@inventory_state_sync, 0) <> 1 AND OLD.item_id IS NOT NULL THEN
    IF OLD.movement_type = 'in' THEN
      UPDATE inventory_items
      SET quantity_on_hand = quantity_on_hand - OLD.quantity
      WHERE item_id = OLD.item_id AND quantity_on_hand >= OLD.quantity;
      SET affected_rows = ROW_COUNT();
      IF affected_rows = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot delete this restock because its stock has since been used';
      END IF;
    ELSE
      UPDATE inventory_items
      SET quantity_on_hand = quantity_on_hand + OLD.quantity
      WHERE item_id = OLD.item_id;
    END IF;
  END IF;
END$$

CREATE TRIGGER trg_inventory_item_after_insert
AFTER INSERT ON inventory_items
FOR EACH ROW
BEGIN
  IF COALESCE(@inventory_state_sync, 0) <> 1 THEN
    INSERT INTO inventory_item_audit (
      item_id, operation_type,
      old_item_name, new_item_name,
      old_category_id, new_category_id,
      old_unit_id, new_unit_id,
      old_supplier_id, new_supplier_id,
      old_quantity_on_hand, new_quantity_on_hand,
      old_minimum_quantity, new_minimum_quantity,
      old_expiry_date, new_expiry_date
    ) VALUES (
      NEW.item_id, 'INSERT',
      NULL, NEW.item_name,
      NULL, NEW.category_id,
      NULL, NEW.unit_id,
      NULL, NEW.supplier_id,
      NULL, NEW.quantity_on_hand,
      NULL, NEW.minimum_quantity,
      NULL, NEW.expiry_date
    );

    UPDATE inventory_sync_state
    SET revision = revision + 1
    WHERE singleton_id = 1;
  END IF;
END$$

CREATE TRIGGER trg_inventory_item_after_update
AFTER UPDATE ON inventory_items
FOR EACH ROW
BEGIN
  IF COALESCE(@inventory_state_sync, 0) <> 1
     AND NOT (
       OLD.item_name <=> NEW.item_name
       AND OLD.category_id <=> NEW.category_id
       AND OLD.unit_id <=> NEW.unit_id
       AND OLD.supplier_id <=> NEW.supplier_id
       AND OLD.quantity_on_hand <=> NEW.quantity_on_hand
       AND OLD.minimum_quantity <=> NEW.minimum_quantity
       AND OLD.expiry_date <=> NEW.expiry_date
     ) THEN
    INSERT INTO inventory_item_audit (
      item_id, operation_type,
      old_item_name, new_item_name,
      old_category_id, new_category_id,
      old_unit_id, new_unit_id,
      old_supplier_id, new_supplier_id,
      old_quantity_on_hand, new_quantity_on_hand,
      old_minimum_quantity, new_minimum_quantity,
      old_expiry_date, new_expiry_date
    ) VALUES (
      NEW.item_id, 'UPDATE',
      OLD.item_name, NEW.item_name,
      OLD.category_id, NEW.category_id,
      OLD.unit_id, NEW.unit_id,
      OLD.supplier_id, NEW.supplier_id,
      OLD.quantity_on_hand, NEW.quantity_on_hand,
      OLD.minimum_quantity, NEW.minimum_quantity,
      OLD.expiry_date, NEW.expiry_date
    );

    UPDATE inventory_sync_state
    SET revision = revision + 1
    WHERE singleton_id = 1;
  END IF;
END$$

CREATE TRIGGER trg_inventory_item_after_delete
AFTER DELETE ON inventory_items
FOR EACH ROW
BEGIN
  IF COALESCE(@inventory_state_sync, 0) <> 1 THEN
    INSERT INTO inventory_item_audit (
      item_id, operation_type,
      old_item_name, new_item_name,
      old_category_id, new_category_id,
      old_unit_id, new_unit_id,
      old_supplier_id, new_supplier_id,
      old_quantity_on_hand, new_quantity_on_hand,
      old_minimum_quantity, new_minimum_quantity,
      old_expiry_date, new_expiry_date
    ) VALUES (
      OLD.item_id, 'DELETE',
      OLD.item_name, NULL,
      OLD.category_id, NULL,
      OLD.unit_id, NULL,
      OLD.supplier_id, NULL,
      OLD.quantity_on_hand, NULL,
      OLD.minimum_quantity, NULL,
      OLD.expiry_date, NULL
    );

    UPDATE inventory_sync_state
    SET revision = revision + 1
    WHERE singleton_id = 1;
  END IF;
END$$

CREATE TRIGGER trg_inventory_user_before_insert
BEFORE INSERT ON inventory_users
FOR EACH ROW
BEGIN
  SET NEW.username = LOWER(TRIM(NEW.username));
  SET NEW.full_name = TRIM(NEW.full_name);
  SET NEW.role = TRIM(NEW.role);

  IF NEW.username = '' OR NEW.full_name = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Username and full name cannot be blank';
  END IF;
  IF NEW.role NOT IN ('Owner', 'Staff') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'User role must be Owner or Staff';
  END IF;
END$$

CREATE TRIGGER trg_inventory_user_before_update
BEFORE UPDATE ON inventory_users
FOR EACH ROW
BEGIN
  DECLARE other_owner_count INT UNSIGNED DEFAULT 0;

  SET NEW.username = LOWER(TRIM(NEW.username));
  SET NEW.full_name = TRIM(NEW.full_name);
  SET NEW.role = TRIM(NEW.role);

  IF NEW.username = '' OR NEW.full_name = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Username and full name cannot be blank';
  END IF;
  IF NEW.role NOT IN ('Owner', 'Staff') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'User role must be Owner or Staff';
  END IF;

  IF COALESCE(@inventory_state_sync, 0) <> 1
     AND OLD.role = 'Owner' AND NEW.role <> 'Owner' THEN
    SELECT COUNT(*) INTO other_owner_count
    FROM inventory_users
    WHERE role = 'Owner' AND user_id <> OLD.user_id;
    IF other_owner_count = 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'The last Owner account cannot be demoted';
    END IF;
  END IF;
END$$

CREATE TRIGGER trg_inventory_user_before_delete
BEFORE DELETE ON inventory_users
FOR EACH ROW
BEGIN
  DECLARE other_owner_count INT UNSIGNED DEFAULT 0;

  IF COALESCE(@inventory_state_sync, 0) <> 1 AND OLD.role = 'Owner' THEN
    SELECT COUNT(*) INTO other_owner_count
    FROM inventory_users
    WHERE role = 'Owner' AND user_id <> OLD.user_id;
    IF other_owner_count = 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'The last Owner account cannot be deleted';
    END IF;
  END IF;
END$$

CREATE TRIGGER trg_item_category_before_insert
BEFORE INSERT ON item_categories
FOR EACH ROW
BEGIN
  SET NEW.category_name = TRIM(NEW.category_name);
  IF NEW.category_name = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Category name cannot be blank';
  END IF;
END$$

CREATE TRIGGER trg_item_category_before_update
BEFORE UPDATE ON item_categories
FOR EACH ROW
BEGIN
  SET NEW.category_name = TRIM(NEW.category_name);
  IF NEW.category_name = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Category name cannot be blank';
  END IF;
END$$

CREATE TRIGGER trg_measurement_unit_before_insert
BEFORE INSERT ON measurement_units
FOR EACH ROW
BEGIN
  SET NEW.unit_code = TRIM(NEW.unit_code);
  IF NEW.unit_code = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unit code cannot be blank';
  END IF;
END$$

CREATE TRIGGER trg_measurement_unit_before_update
BEFORE UPDATE ON measurement_units
FOR EACH ROW
BEGIN
  SET NEW.unit_code = TRIM(NEW.unit_code);
  IF NEW.unit_code = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unit code cannot be blank';
  END IF;
END$$

CREATE TRIGGER trg_supplier_before_insert
BEFORE INSERT ON suppliers
FOR EACH ROW
BEGIN
  SET NEW.supplier_name = TRIM(NEW.supplier_name);
  IF NEW.supplier_name = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Supplier name cannot be blank';
  END IF;
END$$

CREATE TRIGGER trg_supplier_before_update
BEFORE UPDATE ON suppliers
FOR EACH ROW
BEGIN
  SET NEW.supplier_name = TRIM(NEW.supplier_name);
  IF NEW.supplier_name = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Supplier name cannot be blank';
  END IF;
END$$

CREATE TRIGGER trg_inventory_settings_before_update
BEFORE UPDATE ON inventory_settings
FOR EACH ROW
BEGIN
  IF NEW.settings_id <> 1 OR NEW.expiry_warning_days NOT BETWEEN 1 AND 365 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inventory settings must use ID 1 and an expiry window from 1 to 365 days';
  END IF;
END$$

CREATE TRIGGER trg_inventory_settings_before_delete
BEFORE DELETE ON inventory_settings
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'The required inventory settings row cannot be deleted';
END$$

CREATE TRIGGER trg_inventory_activity_before_update
BEFORE UPDATE ON inventory_activity
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inventory activity history is append-only';
END$$

CREATE TRIGGER trg_inventory_activity_before_delete
BEFORE DELETE ON inventory_activity
FOR EACH ROW
BEGIN
  IF COALESCE(@inventory_state_sync, 0) <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inventory activity history can only be replaced by the state sync procedure';
  END IF;
END$$

CREATE TRIGGER trg_inventory_item_audit_before_update
BEFORE UPDATE ON inventory_item_audit
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inventory item audit history is append-only';
END$$

CREATE TRIGGER trg_inventory_item_audit_before_delete
BEFORE DELETE ON inventory_item_audit
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inventory item audit history cannot be deleted';
END$$

CREATE TRIGGER trg_inventory_sync_audit_before_update
BEFORE UPDATE ON inventory_sync_audit
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inventory sync audit history is append-only';
END$$

CREATE TRIGGER trg_inventory_sync_audit_before_delete
BEFORE DELETE ON inventory_sync_audit
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inventory sync audit history cannot be deleted';
END$$

CREATE TRIGGER trg_inventory_sync_state_before_delete
BEFORE DELETE ON inventory_sync_state
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'The required inventory sync state row cannot be deleted';
END$$

CREATE TRIGGER trg_inventory_sync_after_insert
AFTER INSERT ON inventory_sync_state
FOR EACH ROW
BEGIN
  INSERT INTO inventory_sync_audit (revision, item_count, low_stock_count)
  VALUES (NEW.revision, fn_inventory_item_count(), fn_inventory_low_stock_count());
END$$

CREATE TRIGGER trg_inventory_sync_after_update
AFTER UPDATE ON inventory_sync_state
FOR EACH ROW
BEGIN
  INSERT INTO inventory_sync_audit (revision, item_count, low_stock_count)
  VALUES (NEW.revision, fn_inventory_item_count(), fn_inventory_low_stock_count());
END$$

CREATE PROCEDURE sp_get_inventory_state()
BEGIN
  SELECT
    JSON_OBJECT(
      'items', COALESCE((
        SELECT JSON_ARRAYAGG(JSON_OBJECT(
          'id', i.item_id,
          'name', i.item_name,
          'category', c.category_name,
          'unit', u.unit_code,
          'quantity', i.quantity_on_hand,
          'minLevel', i.minimum_quantity,
          'supplier', s.supplier_name,
          'expiryDate', DATE_FORMAT(i.expiry_date, '%Y-%m-%d'),
          'createdAt', CONCAT(LEFT(DATE_FORMAT(i.created_at, '%Y-%m-%dT%H:%i:%s.%f'), 23), 'Z'),
          'stockStatus', fn_item_stock_status(i.item_id)
        ))
        FROM inventory_items AS i
        INNER JOIN item_categories AS c ON c.category_id = i.category_id
        INNER JOIN measurement_units AS u ON u.unit_id = i.unit_id
        LEFT JOIN suppliers AS s ON s.supplier_id = i.supplier_id
      ), JSON_ARRAY()),
      'transactions', COALESCE((
        SELECT JSON_ARRAYAGG(JSON_OBJECT(
          'id', t.transaction_id,
          'itemId', t.item_id,
          'itemName', t.item_name_snapshot,
          'type', t.movement_type,
          'quantity', t.quantity,
          'note', t.note,
          'date', CONCAT(LEFT(DATE_FORMAT(t.transaction_at, '%Y-%m-%dT%H:%i:%s.%f'), 23), 'Z'),
          'isWaste', t.is_waste,
          'recordedBy', t.recorded_by_name,
          'recordedByUserId', t.recorded_by_user_id
        ))
        FROM stock_transactions AS t
      ), JSON_ARRAY()),
      'users', COALESCE((
        SELECT JSON_ARRAYAGG(JSON_OBJECT(
          'id', u.user_id,
          'username', u.username,
          'password', u.password,
          'name', u.full_name,
          'role', u.role
        ))
        FROM inventory_users AS u
      ), JSON_ARRAY()),
      'settings', COALESCE((
        SELECT JSON_OBJECT('expiryWarningDays', s.expiry_warning_days)
        FROM inventory_settings AS s
        WHERE s.settings_id = 1
      ), JSON_OBJECT('expiryWarningDays', 7)),
      'activity', COALESCE((
        SELECT JSON_ARRAYAGG(JSON_OBJECT(
          'id', a.activity_id,
          'text', a.activity_text,
          'type', a.activity_type,
          'date', CONCAT(LEFT(DATE_FORMAT(a.activity_at, '%Y-%m-%dT%H:%i:%s.%f'), 23), 'Z')
        ))
        FROM inventory_activity AS a
      ), JSON_ARRAY())
    ) AS payload,
    sync.revision,
    sync.updated_at
  FROM inventory_sync_state AS sync
  WHERE sync.singleton_id = 1;
END$$

CREATE PROCEDURE sp_save_inventory_state(IN p_payload LONGTEXT)
BEGIN
  DECLARE expiry_days SMALLINT UNSIGNED DEFAULT 7;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SET @inventory_state_sync = NULL;
    RESIGNAL;
  END;

  IF p_payload IS NULL OR JSON_VALID(p_payload) <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inventory state must be valid JSON';
  END IF;
  IF COALESCE(JSON_TYPE(JSON_EXTRACT(p_payload, '$.items')), 'NULL') <> 'ARRAY'
     OR COALESCE(JSON_TYPE(JSON_EXTRACT(p_payload, '$.users')), 'NULL') <> 'ARRAY' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inventory state must contain items and users arrays';
  END IF;

  SET expiry_days = COALESCE(
    CAST(JSON_UNQUOTE(JSON_EXTRACT(p_payload, '$.settings.expiryWarningDays')) AS UNSIGNED),
    7
  );
  IF expiry_days < 1 OR expiry_days > 365 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Expiry warning days must be between 1 and 365';
  END IF;

  START TRANSACTION;
  -- The browser submits an authoritative snapshot, so do not apply its ledger twice.
  SET @inventory_state_sync = 1;

  DELETE FROM stock_transactions;
  DELETE FROM inventory_activity;
  DELETE FROM inventory_items;
  DELETE FROM inventory_users;

  INSERT INTO item_categories (category_name)
  SELECT DISTINCT category_name
  FROM JSON_TABLE(p_payload, '$.items[*]' COLUMNS(
    category_name VARCHAR(80) PATH '$.category' ERROR ON EMPTY ERROR ON ERROR
  )) AS item_data
  ON DUPLICATE KEY UPDATE category_name = VALUES(category_name);

  INSERT INTO measurement_units (unit_code)
  SELECT DISTINCT unit_code
  FROM JSON_TABLE(p_payload, '$.items[*]' COLUMNS(
    unit_code VARCHAR(20) PATH '$.unit' ERROR ON EMPTY ERROR ON ERROR
  )) AS item_data
  ON DUPLICATE KEY UPDATE unit_code = VALUES(unit_code);

  INSERT INTO suppliers (supplier_name)
  SELECT DISTINCT supplier_name
  FROM JSON_TABLE(p_payload, '$.items[*]' COLUMNS(
    supplier_name VARCHAR(120) PATH '$.supplier' NULL ON EMPTY NULL ON ERROR
  )) AS item_data
  WHERE NULLIF(TRIM(supplier_name), '') IS NOT NULL
  ON DUPLICATE KEY UPDATE supplier_name = VALUES(supplier_name);

  INSERT INTO inventory_users (user_id, username, password, full_name, role)
  SELECT user_id, username, password_value, full_name, user_role
  FROM JSON_TABLE(p_payload, '$.users[*]' COLUMNS(
    user_id VARCHAR(64) PATH '$.id' ERROR ON EMPTY ERROR ON ERROR,
    username VARCHAR(30) PATH '$.username' ERROR ON EMPTY ERROR ON ERROR,
    password_value VARCHAR(255) PATH '$.password' ERROR ON EMPTY ERROR ON ERROR,
    full_name VARCHAR(60) PATH '$.name' ERROR ON EMPTY ERROR ON ERROR,
    user_role VARCHAR(10) PATH '$.role' ERROR ON EMPTY ERROR ON ERROR
  )) AS user_data;

  INSERT INTO inventory_items (
    item_id, item_name, category_id, unit_id, supplier_id,
    quantity_on_hand, minimum_quantity, expiry_date, created_at
  )
  SELECT
    item_data.item_id,
    item_data.item_name,
    category.category_id,
    unit.unit_id,
    supplier.supplier_id,
    item_data.quantity_on_hand,
    item_data.minimum_quantity,
    STR_TO_DATE(NULLIF(item_data.expiry_date, ''), '%Y-%m-%d'),
    COALESCE(
      STR_TO_DATE(
        REPLACE(REPLACE(LEFT(item_data.created_at, 23), 'T', ' '), 'Z', ''),
        '%Y-%m-%d %H:%i:%s.%f'
      ),
      CURRENT_TIMESTAMP(3)
    )
  FROM JSON_TABLE(p_payload, '$.items[*]' COLUMNS(
    item_id VARCHAR(64) PATH '$.id' ERROR ON EMPTY ERROR ON ERROR,
    item_name VARCHAR(60) PATH '$.name' ERROR ON EMPTY ERROR ON ERROR,
    category_name VARCHAR(80) PATH '$.category' ERROR ON EMPTY ERROR ON ERROR,
    unit_code VARCHAR(20) PATH '$.unit' ERROR ON EMPTY ERROR ON ERROR,
    supplier_name VARCHAR(120) PATH '$.supplier' NULL ON EMPTY NULL ON ERROR,
    quantity_on_hand DECIMAL(12,3) PATH '$.quantity' ERROR ON EMPTY ERROR ON ERROR,
    minimum_quantity DECIMAL(12,3) PATH '$.minLevel' ERROR ON EMPTY ERROR ON ERROR,
    expiry_date VARCHAR(10) PATH '$.expiryDate' NULL ON EMPTY NULL ON ERROR,
    created_at VARCHAR(40) PATH '$.createdAt' NULL ON EMPTY NULL ON ERROR
  )) AS item_data
  INNER JOIN item_categories AS category
    ON category.category_name = item_data.category_name
  INNER JOIN measurement_units AS unit
    ON unit.unit_code = item_data.unit_code
  LEFT JOIN suppliers AS supplier
    ON supplier.supplier_name = NULLIF(TRIM(item_data.supplier_name), '');

  INSERT INTO stock_transactions (
    transaction_id, item_id, item_name_snapshot, movement_type,
    quantity, note, is_waste, transaction_at, recorded_by_user_id, recorded_by_name
  )
  SELECT
    transaction_data.transaction_id,
    item_data.item_id,
    transaction_data.item_name,
    transaction_data.movement_type,
    transaction_data.quantity,
    COALESCE(transaction_data.note, ''),
    COALESCE(transaction_data.is_waste, 0),
    COALESCE(
      STR_TO_DATE(
        REPLACE(REPLACE(LEFT(transaction_data.transaction_at, 23), 'T', ' '), 'Z', ''),
        '%Y-%m-%d %H:%i:%s.%f'
      ),
      CURRENT_TIMESTAMP(3)
    ),
    recorded_user.user_id,
    COALESCE(NULLIF(transaction_data.recorded_by_name, ''), 'Demo')
  FROM JSON_TABLE(p_payload, '$.transactions[*]' COLUMNS(
    transaction_id VARCHAR(64) PATH '$.id' ERROR ON EMPTY ERROR ON ERROR,
    item_id VARCHAR(64) PATH '$.itemId' NULL ON EMPTY NULL ON ERROR,
    item_name VARCHAR(60) PATH '$.itemName' ERROR ON EMPTY ERROR ON ERROR,
    movement_type VARCHAR(3) PATH '$.type' ERROR ON EMPTY ERROR ON ERROR,
    quantity DECIMAL(12,3) PATH '$.quantity' ERROR ON EMPTY ERROR ON ERROR,
    note VARCHAR(255) PATH '$.note' NULL ON EMPTY NULL ON ERROR,
    is_waste TINYINT PATH '$.isWaste' DEFAULT '0' ON EMPTY NULL ON ERROR,
    transaction_at VARCHAR(40) PATH '$.date' NULL ON EMPTY NULL ON ERROR,
    recorded_by_user_id VARCHAR(64) PATH '$.recordedByUserId' NULL ON EMPTY NULL ON ERROR,
    recorded_by_name VARCHAR(60) PATH '$.recordedBy' NULL ON EMPTY NULL ON ERROR
  )) AS transaction_data
  LEFT JOIN inventory_items AS item_data
    ON item_data.item_id = transaction_data.item_id
  LEFT JOIN inventory_users AS recorded_user
    ON recorded_user.user_id = transaction_data.recorded_by_user_id;

  INSERT INTO inventory_activity (activity_id, activity_text, activity_type, activity_at)
  SELECT
    activity_data.activity_id,
    activity_data.activity_text,
    COALESCE(NULLIF(activity_data.activity_type, ''), 'info'),
    COALESCE(
      STR_TO_DATE(
        REPLACE(REPLACE(LEFT(activity_data.activity_at, 23), 'T', ' '), 'Z', ''),
        '%Y-%m-%d %H:%i:%s.%f'
      ),
      CURRENT_TIMESTAMP(3)
    )
  FROM JSON_TABLE(p_payload, '$.activity[*]' COLUMNS(
    activity_id VARCHAR(64) PATH '$.id' ERROR ON EMPTY ERROR ON ERROR,
    activity_text VARCHAR(255) PATH '$.text' ERROR ON EMPTY ERROR ON ERROR,
    activity_type VARCHAR(20) PATH '$.type' NULL ON EMPTY NULL ON ERROR,
    activity_at VARCHAR(40) PATH '$.date' NULL ON EMPTY NULL ON ERROR
  )) AS activity_data;

  UPDATE inventory_settings
  SET expiry_warning_days = expiry_days
  WHERE settings_id = 1;

  INSERT INTO inventory_sync_state (singleton_id, revision)
  VALUES (1, 1)
  ON DUPLICATE KEY UPDATE
    revision = revision + 1,
    updated_at = CURRENT_TIMESTAMP(3);

  SET @inventory_state_sync = NULL;
  COMMIT;

  SELECT revision
  FROM inventory_sync_state
  WHERE singleton_id = 1;
END$$

CREATE PROCEDURE sp_add_inventory_item(
  IN p_item_id VARCHAR(64),
  IN p_item_name VARCHAR(60),
  IN p_category_name VARCHAR(80),
  IN p_unit_code VARCHAR(20),
  IN p_quantity DECIMAL(12,3),
  IN p_minimum_quantity DECIMAL(12,3),
  IN p_supplier_name VARCHAR(120),
  IN p_expiry_date DATE
)
BEGIN
  DECLARE category_id_value SMALLINT UNSIGNED;
  DECLARE unit_id_value SMALLINT UNSIGNED;
  DECLARE supplier_id_value INT UNSIGNED DEFAULT NULL;

  IF p_quantity < 0 OR p_minimum_quantity < 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inventory quantities cannot be negative';
  END IF;
  INSERT INTO item_categories (category_name) VALUES (TRIM(p_category_name))
    ON DUPLICATE KEY UPDATE category_name = VALUES(category_name);
  INSERT INTO measurement_units (unit_code) VALUES (TRIM(p_unit_code))
    ON DUPLICATE KEY UPDATE unit_code = VALUES(unit_code);
  SELECT category_id INTO category_id_value FROM item_categories
    WHERE category_name = TRIM(p_category_name);
  SELECT unit_id INTO unit_id_value FROM measurement_units
    WHERE unit_code = TRIM(p_unit_code);

  IF NULLIF(TRIM(p_supplier_name), '') IS NOT NULL THEN
    INSERT INTO suppliers (supplier_name) VALUES (TRIM(p_supplier_name))
      ON DUPLICATE KEY UPDATE supplier_name = VALUES(supplier_name);
    SELECT supplier_id INTO supplier_id_value FROM suppliers
      WHERE supplier_name = TRIM(p_supplier_name);
  END IF;

  INSERT INTO inventory_items (
    item_id, item_name, category_id, unit_id, supplier_id,
    quantity_on_hand, minimum_quantity, expiry_date
  ) VALUES (
    p_item_id, TRIM(p_item_name), category_id_value, unit_id_value, supplier_id_value,
    p_quantity, p_minimum_quantity, p_expiry_date
  );
END$$

CREATE PROCEDURE sp_update_inventory_item(
  IN p_item_id VARCHAR(64),
  IN p_item_name VARCHAR(60),
  IN p_category_name VARCHAR(80),
  IN p_unit_code VARCHAR(20),
  IN p_quantity DECIMAL(12,3),
  IN p_minimum_quantity DECIMAL(12,3),
  IN p_supplier_name VARCHAR(120),
  IN p_expiry_date DATE
)
BEGIN
  DECLARE category_id_value SMALLINT UNSIGNED;
  DECLARE unit_id_value SMALLINT UNSIGNED;
  DECLARE supplier_id_value INT UNSIGNED DEFAULT NULL;

  IF NOT EXISTS (SELECT 1 FROM inventory_items WHERE item_id = p_item_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inventory item not found';
  END IF;
  IF p_quantity < 0 OR p_minimum_quantity < 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inventory quantities cannot be negative';
  END IF;
  INSERT INTO item_categories (category_name) VALUES (TRIM(p_category_name))
    ON DUPLICATE KEY UPDATE category_name = VALUES(category_name);
  INSERT INTO measurement_units (unit_code) VALUES (TRIM(p_unit_code))
    ON DUPLICATE KEY UPDATE unit_code = VALUES(unit_code);
  SELECT category_id INTO category_id_value FROM item_categories
    WHERE category_name = TRIM(p_category_name);
  SELECT unit_id INTO unit_id_value FROM measurement_units
    WHERE unit_code = TRIM(p_unit_code);

  IF NULLIF(TRIM(p_supplier_name), '') IS NOT NULL THEN
    INSERT INTO suppliers (supplier_name) VALUES (TRIM(p_supplier_name))
      ON DUPLICATE KEY UPDATE supplier_name = VALUES(supplier_name);
    SELECT supplier_id INTO supplier_id_value FROM suppliers
      WHERE supplier_name = TRIM(p_supplier_name);
  END IF;

  UPDATE inventory_items
  SET item_name = TRIM(p_item_name),
      category_id = category_id_value,
      unit_id = unit_id_value,
      supplier_id = supplier_id_value,
      quantity_on_hand = p_quantity,
      minimum_quantity = p_minimum_quantity,
      expiry_date = p_expiry_date
  WHERE item_id = p_item_id;
END$$

CREATE PROCEDURE sp_delete_inventory_item(IN p_item_id VARCHAR(64))
BEGIN
  DELETE FROM inventory_items WHERE item_id = p_item_id;
  IF ROW_COUNT() = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inventory item not found';
  END IF;
END$$

CREATE PROCEDURE sp_restock_item(
  IN p_item_id VARCHAR(64),
  IN p_quantity DECIMAL(12,3),
  IN p_note VARCHAR(255),
  IN p_user_id VARCHAR(64)
)
BEGIN
  DECLARE item_name_value VARCHAR(60);
  DECLARE user_name_value VARCHAR(60) DEFAULT 'Demo';

  IF p_quantity <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Restock quantity must be greater than zero';
  END IF;
  SELECT item_name INTO item_name_value FROM inventory_items WHERE item_id = p_item_id;
  IF item_name_value IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inventory item not found';
  END IF;
  IF p_user_id IS NOT NULL THEN
    SELECT full_name INTO user_name_value FROM inventory_users WHERE user_id = p_user_id;
  END IF;

  INSERT INTO stock_transactions (
    transaction_id, item_id, item_name_snapshot, movement_type,
    quantity, note, recorded_by_user_id, recorded_by_name
  ) VALUES (
    UUID(), p_item_id, item_name_value, 'in', p_quantity,
    COALESCE(p_note, 'Stock delivery'), p_user_id, COALESCE(user_name_value, 'Demo')
  );
END$$

CREATE PROCEDURE sp_deduct_stock(
  IN p_item_id VARCHAR(64),
  IN p_quantity DECIMAL(12,3),
  IN p_note VARCHAR(255),
  IN p_user_id VARCHAR(64),
  IN p_is_waste TINYINT
)
BEGIN
  DECLARE item_name_value VARCHAR(60);
  DECLARE user_name_value VARCHAR(60) DEFAULT 'Demo';

  IF p_quantity <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Deduction quantity must be greater than zero';
  END IF;
  SELECT item_name INTO item_name_value FROM inventory_items WHERE item_id = p_item_id;
  IF item_name_value IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inventory item not found';
  END IF;
  IF p_user_id IS NOT NULL THEN
    SELECT full_name INTO user_name_value FROM inventory_users WHERE user_id = p_user_id;
  END IF;

  INSERT INTO stock_transactions (
    transaction_id, item_id, item_name_snapshot, movement_type,
    quantity, note, is_waste, recorded_by_user_id, recorded_by_name
  ) VALUES (
    UUID(), p_item_id, item_name_value, 'out', p_quantity,
    COALESCE(p_note, 'Kitchen usage'), COALESCE(p_is_waste, 0),
    p_user_id, COALESCE(user_name_value, 'Demo')
  );
END$$

-- One-time migration from the earlier JSON-blob schema, if it is installed.
CREATE PROCEDURE sp_migrate_legacy_inventory_state()
BEGIN
  DECLARE legacy_exists INT DEFAULT 0;

  SELECT COUNT(*) INTO legacy_exists
  FROM information_schema.columns
  WHERE table_schema = DATABASE()
    AND table_name = 'inventory_app_state'
    AND column_name = 'payload';

  IF legacy_exists > 0 THEN
    SET @legacy_inventory_payload = NULL;
    SET @legacy_inventory_sql =
      'SELECT payload INTO @legacy_inventory_payload FROM inventory_app_state WHERE state_id = 1';
    PREPARE legacy_state_stmt FROM @legacy_inventory_sql;
    EXECUTE legacy_state_stmt;
    DEALLOCATE PREPARE legacy_state_stmt;
    IF @legacy_inventory_payload IS NOT NULL THEN
      CALL sp_save_inventory_state(@legacy_inventory_payload);
    END IF;
  END IF;

  SELECT COUNT(*) INTO legacy_exists
  FROM information_schema.columns
  WHERE table_schema = DATABASE()
    AND table_name = 'inventory_state_audit'
    AND column_name = 'low_stock_count';

  IF legacy_exists > 0 THEN
    SET @legacy_audit_sql =
      'INSERT INTO inventory_sync_audit (revision, item_count, low_stock_count, changed_at) SELECT revision, item_count, low_stock_count, changed_at FROM inventory_state_audit';
    PREPARE legacy_audit_stmt FROM @legacy_audit_sql;
    EXECUTE legacy_audit_stmt;
    DEALLOCATE PREPARE legacy_audit_stmt;
  END IF;
END$$

CREATE PROCEDURE sp_seed_demo_data()
BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SET @inventory_state_sync = NULL;
    RESIGNAL;
  END;

  IF fn_inventory_item_count() = 0
     AND NOT EXISTS (SELECT 1 FROM inventory_users) THEN
    START TRANSACTION;
    SET @inventory_state_sync = 1;

    INSERT INTO inventory_users (user_id, username, password, full_name, role)
    VALUES
      ('user-owner', 'owner', 'owner123', 'Premier Owner', 'Owner'),
      ('user-staff', 'staff', 'staff123', 'Kitchen Staff', 'Staff');

    CALL sp_add_inventory_item(
      'item-1', 'Pork Belly', 'Meat', 'kg', 18.500, 8.000,
      'Davao Meat Hub', DATE_ADD(CURDATE(), INTERVAL 12 DAY)
    );
    CALL sp_add_inventory_item(
      'item-2', 'Beef Short Ribs', 'Meat', 'kg', 7.000, 6.000,
      'Davao Meat Hub', DATE_ADD(CURDATE(), INTERVAL 8 DAY)
    );
    CALL sp_add_inventory_item(
      'item-3', 'Chicken', 'Meat', 'kg', 10.000, 7.000,
      'Golden Poultry', DATE_ADD(CURDATE(), INTERVAL 5 DAY)
    );
    CALL sp_add_inventory_item(
      'item-4', 'Kimchi', 'Side Dish', 'kg', 12.000, 5.000,
      'Seoul Foods Davao', DATE_ADD(CURDATE(), INTERVAL 18 DAY)
    );
    CALL sp_add_inventory_item(
      'item-5', 'Lettuce', 'Side Dish', 'pcs', 8.000, 10.000,
      'Baguio Fresh Produce', DATE_ADD(CURDATE(), INTERVAL 2 DAY)
    );
    CALL sp_add_inventory_item(
      'item-6', 'Ssamjang', 'Sauce', 'tub', 14.000, 5.000,
      'Seoul Foods Davao', DATE_ADD(CURDATE(), INTERVAL 90 DAY)
    );
    CALL sp_add_inventory_item(
      'item-7', 'Rice', 'Supplies', 'kg', 32.000, 12.000,
      'Davao Grain Trading', DATE_ADD(CURDATE(), INTERVAL 180 DAY)
    );
    CALL sp_add_inventory_item(
      'item-8', 'Cooking Oil', 'Supplies', 'L', 9.000, 10.000,
      'City Wholesale', DATE_ADD(CURDATE(), INTERVAL 150 DAY)
    );
    CALL sp_add_inventory_item(
      'item-9', 'LPG', 'Supplies', 'tank', 4.000, 2.000,
      'Davao Gas Depot', NULL
    );
    CALL sp_add_inventory_item(
      'item-10', 'Iced Tea', 'Beverage', 'L', 0.000, 6.000,
      'Davao Beverage Co.', DATE_ADD(CURDATE(), INTERVAL 30 DAY)
    );
    CALL sp_add_inventory_item(
      'item-11', 'Garlic', 'Side Dish', 'kg', 3.000, 4.000,
      'Baguio Fresh Produce', DATE_SUB(CURDATE(), INTERVAL 2 DAY)
    );

    -- Seed the demo ledger without changing the already-seeded item balances.
    INSERT INTO stock_transactions (
      transaction_id, item_id, item_name_snapshot, movement_type,
      quantity, note, transaction_at, recorded_by_user_id, recorded_by_name
    ) VALUES
      ('txn-demo-1', 'item-1', 'Pork Belly', 'in', 20.000,
       'Opening stock', CURRENT_TIMESTAMP(3) - INTERVAL 2 DAY, 'user-owner', 'Premier Owner'),
      ('txn-demo-2', 'item-1', 'Pork Belly', 'out', 1.500,
       'Kitchen usage', CURRENT_TIMESTAMP(3) - INTERVAL 1 DAY, 'user-staff', 'Kitchen Staff'),
      ('txn-demo-3', 'item-4', 'Kimchi', 'in', 12.000,
       'Opening stock', CURRENT_TIMESTAMP(3) - INTERVAL 1 DAY, 'user-owner', 'Premier Owner'),
      ('txn-demo-4', 'item-5', 'Lettuce', 'out', 2.000,
       'Kitchen usage', CURRENT_TIMESTAMP(3), 'user-staff', 'Kitchen Staff');

    INSERT INTO inventory_activity (activity_id, activity_text, activity_type)
    VALUES
      ('act-demo-1', 'Demo inventory initialized · 11 starter items', 'info'),
      ('act-demo-2', 'Opening stock history initialized', 'info'),
      ('act-demo-3', 'Owner and staff demo accounts created', 'info');

    UPDATE inventory_sync_state
    SET revision = revision + 1
    WHERE singleton_id = 1;

    SET @inventory_state_sync = NULL;
    COMMIT;
  END IF;
END$$

DELIMITER ;

CALL sp_migrate_legacy_inventory_state();
DROP PROCEDURE sp_migrate_legacy_inventory_state;
DROP TABLE IF EXISTS inventory_app_state;
DROP TABLE IF EXISTS inventory_state_audit;
CALL sp_seed_demo_data();
DROP PROCEDURE sp_seed_demo_data;

INSERT INTO inventory_item_audit (
  item_id, operation_type,
  new_item_name, new_category_id, new_unit_id, new_supplier_id,
  new_quantity_on_hand, new_minimum_quantity, new_expiry_date
)
SELECT
  item.item_id, 'SNAPSHOT',
  item.item_name, item.category_id, item.unit_id, item.supplier_id,
  item.quantity_on_hand, item.minimum_quantity, item.expiry_date
FROM inventory_items AS item
WHERE NOT EXISTS (
  SELECT 1
  FROM inventory_item_audit AS audit
  WHERE audit.item_id = item.item_id
    AND audit.operation_type = 'SNAPSHOT'
);

-- Example verification and usage:
-- CALL sp_get_inventory_state();
-- SELECT fn_inventory_item_count() AS item_count,
--        fn_inventory_low_stock_count() AS low_stock_count;
-- SELECT item_id, item_name, fn_item_stock_status(item_id) AS stock_status
-- FROM inventory_items;
-- CALL sp_restock_item('item-1', 2.000, 'Delivery received', 'user-owner');
-- CALL sp_deduct_stock('item-1', 1.000, 'Kitchen usage', 'user-staff', 0);
-- SELECT item_id, quantity_on_hand FROM inventory_items WHERE item_id = 'item-1';
-- SELECT * FROM stock_transactions ORDER BY transaction_at DESC;
-- SELECT * FROM inventory_item_audit ORDER BY changed_at DESC;
-- Trigger demonstration (uses an item already loaded into the database):
-- SET @sample_transaction_id = UUID();
-- INSERT INTO stock_transactions
--   (transaction_id, item_id, item_name_snapshot, movement_type, quantity, note)
-- VALUES (@sample_transaction_id, 'item-1', 'Pork Belly', 'out', 1.000, 'Trigger demo');
-- SELECT quantity_on_hand FROM inventory_items WHERE item_id = 'item-1';
-- UPDATE stock_transactions SET quantity = 0.500
-- WHERE transaction_id = @sample_transaction_id;
-- SELECT quantity_on_hand FROM inventory_items WHERE item_id = 'item-1';
-- DELETE FROM stock_transactions WHERE transaction_id = @sample_transaction_id;
-- SELECT quantity_on_hand FROM inventory_items WHERE item_id = 'item-1';
-- The sample calls above expect the IDs from the loaded app state.
