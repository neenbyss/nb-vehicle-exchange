-- nb-vehicle-exchange - schema mirror of server/db/migrations.lua.
-- Import this file by hand only when Config.Database.autoMigrate is false.
-- Every table belongs to this resource and is never shared with framework tables.

SET NAMES utf8mb4;

CREATE TABLE IF NOT EXISTS `nb_vehicle_exchange_vehicles` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `plate` VARCHAR(12) NOT NULL,
    `plate_norm` VARCHAR(12) NOT NULL,
    `model` VARCHAR(64) NOT NULL,
    `model_label` VARCHAR(100) NULL,
    `class` TINYINT UNSIGNED NULL,
    `category` VARCHAR(32) NULL,
    `color` VARCHAR(32) NULL,
    `mileage` INT UNSIGNED NULL,
    `engine_health` DECIMAL(5,2) NULL,
    `body_health` DECIMAL(5,2) NULL,
    `mods` JSON NULL,
    `photo_url` VARCHAR(512) NULL,
    `owner_type` ENUM('player','dealer','none') NOT NULL DEFAULT 'player',
    `owner_ref` VARCHAR(64) NULL,
    `owner_name` VARCHAR(100) NULL,
    `registration_status` VARCHAR(24) NOT NULL DEFAULT 'active',
    `transfer_status` VARCHAR(24) NOT NULL DEFAULT 'available',
    `source` VARCHAR(24) NOT NULL DEFAULT 'exchange',
    `vehicle_ref` VARCHAR(64) NULL,
    `acquired_at` BIGINT UNSIGNED NULL,
    `created_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    `updated_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_plate_norm` (`plate_norm`),
    KEY `idx_owner` (`owner_type`, `owner_ref`),
    KEY `idx_model` (`model`),
    KEY `idx_vehicle_ref` (`vehicle_ref`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `nb_vehicle_exchange_vehicle_plates` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `vehicle_id` INT UNSIGNED NOT NULL,
    `plate` VARCHAR(12) NOT NULL,
    `plate_norm` VARCHAR(12) NOT NULL,
    `active` TINYINT(1) NOT NULL DEFAULT 1,
    `created_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    `replaced_at` BIGINT UNSIGNED NULL,
    PRIMARY KEY (`id`),
    KEY `idx_plate_norm` (`plate_norm`),
    KEY `idx_vehicle` (`vehicle_id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `nb_vehicle_exchange_vehicle_events` (
    `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    `vehicle_id` INT UNSIGNED NOT NULL,
    `type` VARCHAR(32) NOT NULL,
    `origin` VARCHAR(24) NOT NULL DEFAULT 'system',
    `actor_identifier` VARCHAR(64) NULL,
    `actor_name` VARCHAR(100) NULL,
    `dealer_id` INT UNSIGNED NULL,
    `contract_id` INT UNSIGNED NULL,
    `details` JSON NULL,
    `created_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (`id`),
    KEY `idx_vehicle` (`vehicle_id`, `id`),
    KEY `idx_contract` (`contract_id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `nb_vehicle_exchange_dealers` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `name` VARCHAR(80) NOT NULL,
    `description` TEXT NULL,
    `logo` VARCHAR(255) NULL,
    `accent` VARCHAR(16) NULL,
    `location` JSON NULL,
    `attention` JSON NULL,
    `society` VARCHAR(64) NULL,
    `society_account` VARCHAR(64) NULL,
    `owner_identifier` VARCHAR(64) NULL,
    `owner_name` VARCHAR(100) NULL,
    `manager_identifier` VARCHAR(64) NULL,
    `status` VARCHAR(16) NOT NULL DEFAULT 'draft',
    `draft` JSON NULL,
    `settings` JSON NULL,
    `balance` BIGINT NOT NULL DEFAULT 0,
    `created_by` VARCHAR(64) NULL,
    `created_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    `updated_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    `published_at` BIGINT UNSIGNED NULL,
    PRIMARY KEY (`id`),
    KEY `idx_status` (`status`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `nb_vehicle_exchange_slots` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `dealer_id` INT UNSIGNED NOT NULL,
    `code` VARCHAR(24) NOT NULL,
    `coords` JSON NOT NULL,
    `heading` DECIMAL(8,2) NOT NULL DEFAULT 0,
    `status` VARCHAR(16) NOT NULL DEFAULT 'available',
    `vehicle_id` INT UNSIGNED NULL,
    `created_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    `updated_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (`id`),
    KEY `idx_dealer` (`dealer_id`),
    KEY `idx_vehicle` (`vehicle_id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `nb_vehicle_exchange_employees` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `dealer_id` INT UNSIGNED NOT NULL,
    `identifier` VARCHAR(64) NOT NULL,
    `name` VARCHAR(100) NOT NULL,
    `role` VARCHAR(24) NOT NULL DEFAULT 'receptionist',
    `permissions` JSON NULL,
    `status` VARCHAR(16) NOT NULL DEFAULT 'active',
    `hired_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    `fired_at` BIGINT UNSIGNED NULL,
    `created_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    `updated_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_dealer_identifier` (`dealer_id`, `identifier`),
    KEY `idx_identifier` (`identifier`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `nb_vehicle_exchange_employee_events` (
    `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    `employee_id` INT UNSIGNED NOT NULL,
    `dealer_id` INT UNSIGNED NOT NULL,
    `event` VARCHAR(24) NOT NULL,
    `detail` JSON NULL,
    `actor_identifier` VARCHAR(64) NULL,
    `actor_name` VARCHAR(100) NULL,
    `created_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (`id`),
    KEY `idx_employee` (`employee_id`, `id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `nb_vehicle_exchange_inventory` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `dealer_id` INT UNSIGNED NOT NULL,
    `vehicle_id` INT UNSIGNED NOT NULL,
    `status` VARCHAR(24) NOT NULL DEFAULT 'available',
    `source` VARCHAR(16) NOT NULL DEFAULT 'purchase',
    `acquisition_price` INT UNSIGNED NOT NULL DEFAULT 0,
    `listed_price` INT UNSIGNED NOT NULL DEFAULT 0,
    `min_price` INT UNSIGNED NOT NULL DEFAULT 0,
    `consignment` JSON NULL,
    `acquired_from` VARCHAR(100) NULL,
    `employee_id` INT UNSIGNED NULL,
    `slot_id` INT UNSIGNED NULL,
    `contract_id` INT UNSIGNED NULL,
    `sale_contract_id` INT UNSIGNED NULL,
    `created_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    `updated_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    `sold_at` BIGINT UNSIGNED NULL,
    `closed_at` BIGINT UNSIGNED NULL,
    PRIMARY KEY (`id`),
    KEY `idx_dealer_status` (`dealer_id`, `status`),
    KEY `idx_vehicle` (`vehicle_id`),
    KEY `idx_slot` (`slot_id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `nb_vehicle_exchange_negotiations` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `type` VARCHAR(24) NOT NULL,
    `dealer_id` INT UNSIGNED NULL,
    `vehicle_id` INT UNSIGNED NOT NULL,
    `inventory_id` INT UNSIGNED NULL,
    `seller_identifier` VARCHAR(64) NULL,
    `seller_name` VARCHAR(100) NULL,
    `buyer_identifier` VARCHAR(64) NULL,
    `buyer_name` VARCHAR(100) NULL,
    `employee_id` INT UNSIGNED NULL,
    `employee_identifier` VARCHAR(64) NULL,
    `employee_name` VARCHAR(100) NULL,
    `status` VARCHAR(24) NOT NULL DEFAULT 'pending',
    `initial_price` INT UNSIGNED NOT NULL DEFAULT 0,
    `current_price` INT UNSIGNED NOT NULL DEFAULT 0,
    `last_actor_side` VARCHAR(12) NULL,
    `approval` JSON NULL,
    `meta` JSON NULL,
    `expires_at` BIGINT UNSIGNED NULL,
    `contract_id` INT UNSIGNED NULL,
    `created_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    `updated_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    `closed_at` BIGINT UNSIGNED NULL,
    PRIMARY KEY (`id`),
    KEY `idx_vehicle_status` (`vehicle_id`, `status`),
    KEY `idx_dealer_status` (`dealer_id`, `status`),
    KEY `idx_seller` (`seller_identifier`),
    KEY `idx_buyer` (`buyer_identifier`),
    KEY `idx_employee` (`employee_identifier`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `nb_vehicle_exchange_offers` (
    `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    `negotiation_id` INT UNSIGNED NOT NULL,
    `side` VARCHAR(12) NOT NULL,
    `actor_identifier` VARCHAR(64) NULL,
    `actor_name` VARCHAR(100) NULL,
    `action` VARCHAR(16) NOT NULL,
    `amount` INT UNSIGNED NULL,
    `note` VARCHAR(255) NULL,
    `created_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (`id`),
    KEY `idx_negotiation` (`negotiation_id`, `id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `nb_vehicle_exchange_contracts` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `number` VARCHAR(32) NOT NULL DEFAULT '',
    `type` VARCHAR(32) NOT NULL,
    `status` VARCHAR(24) NOT NULL DEFAULT 'pending_signature',
    `version` INT UNSIGNED NOT NULL DEFAULT 1,
    `dealer_id` INT UNSIGNED NULL,
    `dealer_name` VARCHAR(80) NULL,
    `vehicle_id` INT UNSIGNED NULL,
    `inventory_id` INT UNSIGNED NULL,
    `negotiation_id` INT UNSIGNED NULL,
    `plate` VARCHAR(12) NULL,
    `model` VARCHAR(64) NULL,
    `model_label` VARCHAR(100) NULL,
    `vehicle_ref` VARCHAR(64) NULL,
    `seller_identifier` VARCHAR(64) NULL,
    `seller_name` VARCHAR(100) NULL,
    `buyer_identifier` VARCHAR(64) NULL,
    `buyer_name` VARCHAR(100) NULL,
    `employee_id` INT UNSIGNED NULL,
    `employee_identifier` VARCHAR(64) NULL,
    `employee_name` VARCHAR(100) NULL,
    `price` INT UNSIGNED NOT NULL DEFAULT 0,
    `payment_method` VARCHAR(24) NOT NULL DEFAULT 'bank',
    `channel` VARCHAR(16) NOT NULL DEFAULT 'negotiated',
    `cost_basis` INT UNSIGNED NULL,
    `dealer_revenue` INT UNSIGNED NULL,
    `owner_payout` INT UNSIGNED NULL,
    `commission_amount` INT UNSIGNED NOT NULL DEFAULT 0,
    `commission_pending` TINYINT(1) NOT NULL DEFAULT 0,
    `commission` JSON NULL,
    `conditions` JSON NULL,
    `content` JSON NOT NULL,
    `signatures` JSON NOT NULL,
    `created_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    `updated_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    `completed_at` BIGINT UNSIGNED NULL,
    `expires_at` BIGINT UNSIGNED NULL,
    `physical_contract_id` INT UNSIGNED NULL,
    PRIMARY KEY (`id`),
    KEY `idx_number` (`number`),
    KEY `idx_status_type` (`status`, `type`),
    KEY `idx_dealer` (`dealer_id`, `created_at`),
    KEY `idx_seller` (`seller_identifier`),
    KEY `idx_buyer` (`buyer_identifier`),
    KEY `idx_employee` (`employee_identifier`),
    KEY `idx_plate` (`plate`),
    KEY `idx_vehicle` (`vehicle_id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `nb_vehicle_exchange_contract_corrections` (
    `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    `contract_id` INT UNSIGNED NOT NULL,
    `admin_identifier` VARCHAR(64) NOT NULL,
    `admin_name` VARCHAR(100) NULL,
    `reason` VARCHAR(255) NOT NULL,
    `before_json` JSON NULL,
    `after_json` JSON NULL,
    `created_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (`id`),
    KEY `idx_contract` (`contract_id`, `id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `nb_vehicle_exchange_movements` (
    `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    `dealer_id` INT UNSIGNED NOT NULL,
    `type` VARCHAR(32) NOT NULL,
    `amount` BIGINT NOT NULL DEFAULT 0,
    `balance_after` BIGINT NULL,
    `reference_type` VARCHAR(24) NULL,
    `reference_id` BIGINT UNSIGNED NULL,
    `contract_id` INT UNSIGNED NULL,
    `employee_id` INT UNSIGNED NULL,
    `description` VARCHAR(255) NULL,
    `meta` JSON NULL,
    `created_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (`id`),
    KEY `idx_dealer_created` (`dealer_id`, `created_at`),
    KEY `idx_contract` (`contract_id`),
    KEY `idx_type` (`type`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `nb_vehicle_exchange_commissions` (
    `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    `dealer_id` INT UNSIGNED NOT NULL,
    `employee_id` INT UNSIGNED NULL,
    `employee_identifier` VARCHAR(64) NULL,
    `employee_name` VARCHAR(100) NULL,
    `contract_id` INT UNSIGNED NULL,
    `movement_id` BIGINT UNSIGNED NULL,
    `kind` VARCHAR(16) NOT NULL DEFAULT 'sale',
    `base_amount` INT UNSIGNED NOT NULL DEFAULT 0,
    `rate` DECIMAL(8,3) NOT NULL DEFAULT 0,
    `rule_type` VARCHAR(24) NOT NULL DEFAULT 'none',
    `amount` INT UNSIGNED NOT NULL DEFAULT 0,
    `status` VARCHAR(16) NOT NULL DEFAULT 'pending',
    `created_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    `paid_at` BIGINT UNSIGNED NULL,
    `paid_by` VARCHAR(100) NULL,
    PRIMARY KEY (`id`),
    KEY `idx_dealer_status` (`dealer_id`, `status`),
    KEY `idx_employee` (`employee_identifier`),
    KEY `idx_contract` (`contract_id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `nb_vehicle_exchange_audit` (
    `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    `admin_identifier` VARCHAR(64) NOT NULL,
    `admin_name` VARCHAR(100) NULL,
    `action` VARCHAR(48) NOT NULL,
    `reason` VARCHAR(255) NULL,
    `before_json` JSON NULL,
    `after_json` JSON NULL,
    `reference_type` VARCHAR(32) NULL,
    `reference_id` VARCHAR(64) NULL,
    `created_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (`id`),
    KEY `idx_created` (`created_at`),
    KEY `idx_reference` (`reference_type`, `reference_id`),
    KEY `idx_action` (`action`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `nb_vehicle_exchange_operations` (
    `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    `op_key` VARCHAR(96) NOT NULL,
    `type` VARCHAR(32) NOT NULL,
    `status` VARCHAR(16) NOT NULL DEFAULT 'started',
    `step` VARCHAR(32) NOT NULL DEFAULT 'init',
    `payload` JSON NULL,
    `result` JSON NULL,
    `error` VARCHAR(255) NULL,
    `created_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    `updated_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_op_key` (`op_key`),
    KEY `idx_status` (`status`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
