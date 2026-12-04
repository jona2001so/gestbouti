-- Schéma MySQL pour Gest-Boutique
-- Base de données: gestboutique

CREATE DATABASE IF NOT EXISTS gestboutique CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE gestboutique;

-- Table des boutiques
CREATE TABLE IF NOT EXISTS stores (
    id VARCHAR(36) PRIMARY KEY,
    display_id VARCHAR(10) UNIQUE NOT NULL,
    name VARCHAR(255) NOT NULL,
    admin_login VARCHAR(255) NOT NULL,
    admin_password VARCHAR(255) NOT NULL,
    email VARCHAR(255),
    phone VARCHAR(50),
    backup_enabled BOOLEAN DEFAULT TRUE,
    total_orders INT DEFAULT 0,
    total_revenue DECIMAL(15,2) DEFAULT 0,
    is_verified BOOLEAN DEFAULT TRUE,
    last_activity_at DATETIME,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_display_id (display_id),
    UNIQUE KEY uq_admin_login (admin_login)
);

-- Table des secrétaires
CREATE TABLE IF NOT EXISTS secretaries (
    id VARCHAR(36) PRIMARY KEY,
    store_id VARCHAR(36) NOT NULL,
    name VARCHAR(255) NOT NULL,
    login VARCHAR(255) NOT NULL,
    password VARCHAR(255) NOT NULL,
    email VARCHAR(255),
    role VARCHAR(50) DEFAULT 'secretaire',
    can_view_dashboard BOOLEAN DEFAULT TRUE,
    can_manage_products BOOLEAN DEFAULT FALSE,
    can_manage_clients BOOLEAN DEFAULT TRUE,
    can_manage_orders BOOLEAN DEFAULT TRUE,
    can_manage_pos BOOLEAN DEFAULT TRUE,
    can_manage_stock BOOLEAN DEFAULT FALSE,
    can_view_reports BOOLEAN DEFAULT FALSE,
    can_view_history BOOLEAN DEFAULT FALSE,
    can_manage_settings BOOLEAN DEFAULT FALSE,
    can_manage_secretaries BOOLEAN DEFAULT FALSE,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (store_id) REFERENCES stores(id) ON DELETE CASCADE,
    INDEX idx_store_id (store_id),
    UNIQUE KEY uq_login (login)
);

-- Table des sessions d'appareils
-- Limite : admin = 2 appareils, secrétaire/surveillant = 1 appareil.
-- Le plus ancien appareil est déconnecté quand la limite est dépassée.
CREATE TABLE IF NOT EXISTS sessions (
    id VARCHAR(36) PRIMARY KEY,
    account_type VARCHAR(10) NOT NULL,
    account_id VARCHAR(36) NOT NULL,
    store_id VARCHAR(36) NOT NULL,
    device_id VARCHAR(64) NOT NULL,
    token_hash CHAR(64) NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    last_seen_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY uq_account_device (account_type, account_id, device_id),
    INDEX idx_account (account_type, account_id),
    INDEX idx_token_hash (token_hash),
    INDEX idx_device (device_id),
    FOREIGN KEY (store_id) REFERENCES stores(id) ON DELETE CASCADE
);

-- Table des catégories
-- PK composite (store_id, id) : chaque boutique possède ses propres ids locaux (entiers)
-- ce qui empêche l'écrasement croisé entre comptes.
CREATE TABLE IF NOT EXISTS categories (
    store_id VARCHAR(36) NOT NULL,
    id VARCHAR(36) NOT NULL,
    name VARCHAR(255) NOT NULL,
    description TEXT,
    color VARCHAR(20),
    icon VARCHAR(50),
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (store_id, id),
    FOREIGN KEY (store_id) REFERENCES stores(id) ON DELETE CASCADE,
    INDEX idx_store_id (store_id)
);

-- Table des clients
CREATE TABLE IF NOT EXISTS clients (
    store_id VARCHAR(36) NOT NULL,
    id VARCHAR(36) NOT NULL,
    name VARCHAR(255) NOT NULL,
    phone VARCHAR(50),
    email VARCHAR(255),
    address TEXT,
    balance DECIMAL(15,2) DEFAULT 0,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (store_id, id),
    FOREIGN KEY (store_id) REFERENCES stores(id) ON DELETE CASCADE,
    INDEX idx_store_id (store_id)
);

-- Table des produits
CREATE TABLE IF NOT EXISTS products (
    store_id VARCHAR(36) NOT NULL,
    id VARCHAR(36) NOT NULL,
    name VARCHAR(255) NOT NULL,
    description TEXT,
    barcode VARCHAR(100),
    price DECIMAL(15,2) NOT NULL,
    cost_price DECIMAL(15,2),
    category_id VARCHAR(36),
    stock_quantity INT DEFAULT 0,
    detail_stock INT DEFAULT 0,
    min_stock INT DEFAULT 0,
    image_path VARCHAR(500),
    is_active BOOLEAN DEFAULT TRUE,
    discount_tiers JSON,
    package_tiers JSON,
    manual_discount_max DECIMAL(15,2),
    fixed_discount DECIMAL(15,2),
    packages_count INT DEFAULT 1,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (store_id, id),
    FOREIGN KEY (store_id) REFERENCES stores(id) ON DELETE CASCADE,
    INDEX idx_store_id (store_id),
    INDEX idx_barcode (barcode),
    INDEX idx_category_id (category_id)
);

-- Table des mouvements de stock
CREATE TABLE IF NOT EXISTS stock_movements (
    store_id VARCHAR(36) NOT NULL,
    id VARCHAR(36) NOT NULL,
    product_id VARCHAR(36) NOT NULL,
    type VARCHAR(20) NOT NULL,
    quantity DECIMAL(15,2) NOT NULL,
    previous_stock DECIMAL(15,2),
    new_stock DECIMAL(15,2),
    reason TEXT,
    reference VARCHAR(255),
    user_id VARCHAR(36),
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (store_id, id),
    FOREIGN KEY (store_id) REFERENCES stores(id) ON DELETE CASCADE,
    INDEX idx_store_id (store_id),
    INDEX idx_product_id (product_id)
);

-- Table des commandes
CREATE TABLE IF NOT EXISTS orders (
    store_id VARCHAR(36) NOT NULL,
    id VARCHAR(36) NOT NULL,
    order_number VARCHAR(50) NOT NULL,
    status INT DEFAULT 0,
    subtotal DECIMAL(15,2) NOT NULL,
    tax DECIMAL(15,2) DEFAULT 0,
    discount DECIMAL(15,2) DEFAULT 0,
    total DECIMAL(15,2) NOT NULL,
    total_profit DECIMAL(15,2) DEFAULT 0,
    payment_method VARCHAR(50),
    customer_name VARCHAR(255),
    customer_id VARCHAR(36),
    seller_name VARCHAR(255),
    payment_status INT DEFAULT 0,
    amount_paid DECIMAL(15,2) DEFAULT 0,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (store_id, id),
    FOREIGN KEY (store_id) REFERENCES stores(id) ON DELETE CASCADE,
    INDEX idx_store_id (store_id),
    INDEX idx_order_number (order_number),
    INDEX idx_customer_id (customer_id)
);

-- Table des articles de commande
CREATE TABLE IF NOT EXISTS order_items (
    store_id VARCHAR(36) NOT NULL,
    id VARCHAR(36) NOT NULL,
    order_id VARCHAR(36) NOT NULL,
    product_id VARCHAR(36) NOT NULL,
    product_name VARCHAR(255),
    quantity DECIMAL(15,2) NOT NULL,
    unit_price DECIMAL(15,2) NOT NULL,
    total_price DECIMAL(15,2) NOT NULL,
    cost_price DECIMAL(15,2),
    sell_by_package BOOLEAN DEFAULT FALSE,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (store_id, id),
    FOREIGN KEY (store_id) REFERENCES stores(id) ON DELETE CASCADE,
    INDEX idx_store_id (store_id),
    INDEX idx_order_id (order_id),
    INDEX idx_sto_order (store_id, order_id)
);

-- Table des paramètres
CREATE TABLE IF NOT EXISTS settings (
    id VARCHAR(36) PRIMARY KEY,
    store_id VARCHAR(36) NOT NULL,
    company_name VARCHAR(255),
    is_dark_mode BOOLEAN DEFAULT FALSE,
    logo_base64 LONGTEXT,
    smtp_email VARCHAR(255),
    smtp_password VARCHAR(255),
    smtp_host VARCHAR(255),
    smtp_port VARCHAR(10),
    invoice_type VARCHAR(20),
    ticket_width VARCHAR(10),
    ticket_comment TEXT,
    auto_print VARCHAR(10),
    printer_mac_address VARCHAR(64),
    printer_name VARCHAR(255),
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (store_id) REFERENCES stores(id) ON DELETE CASCADE,
    INDEX idx_store_id (store_id)
);

-- Table des abonnements
CREATE TABLE IF NOT EXISTS subscriptions (
    id VARCHAR(36) PRIMARY KEY,
    store_id VARCHAR(36) NOT NULL,
    is_active BOOLEAN DEFAULT FALSE,
    plan_type INT DEFAULT 0,
    is_annual BOOLEAN DEFAULT FALSE,
    start_date DATETIME,
    expiry_date DATETIME,
    last_payment_date DATETIME,
    extra_secretaries_count INT DEFAULT 0,
    auto_renew BOOLEAN DEFAULT TRUE,
    is_trial BOOLEAN DEFAULT FALSE,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (store_id) REFERENCES stores(id) ON DELETE CASCADE,
    INDEX idx_store_id (store_id)
);

-- Table des rapports
CREATE TABLE IF NOT EXISTS reports (
    id VARCHAR(36) PRIMARY KEY,
    store_id VARCHAR(36) NOT NULL,
    report_key VARCHAR(255),
    data JSON,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (store_id) REFERENCES stores(id) ON DELETE CASCADE,
    INDEX idx_store_id (store_id),
    INDEX idx_report_key (report_key)
);

-- Table des paiements
CREATE TABLE IF NOT EXISTS payment_records (
    store_id VARCHAR(36) NOT NULL,
    id VARCHAR(36) NOT NULL,
    order_id VARCHAR(36),
    amount DECIMAL(15,2) NOT NULL,
    type VARCHAR(50),
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (store_id, id),
    FOREIGN KEY (store_id) REFERENCES stores(id) ON DELETE CASCADE,
    INDEX idx_store_id (store_id),
    INDEX idx_order_id (order_id),
    INDEX idx_sto_order (store_id, order_id)
);

-- Table des codes de vérification email
CREATE TABLE IF NOT EXISTS verification_codes (
    id VARCHAR(36) PRIMARY KEY,
    email VARCHAR(255) NOT NULL,
    code VARCHAR(6) NOT NULL,
    purpose VARCHAR(50) DEFAULT 'signup',
    store_data TEXT,
    attempts INT DEFAULT 0,
    used BOOLEAN DEFAULT FALSE,
    expires_at DATETIME NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_email (email),
    INDEX idx_code (code)
);

-- Table des codes d'activation
CREATE TABLE IF NOT EXISTS activation_codes (
    id VARCHAR(36) PRIMARY KEY,
    code VARCHAR(19) UNIQUE NOT NULL,
    store_id VARCHAR(36),
    plan_type INT DEFAULT 3,
    is_annual BOOLEAN DEFAULT FALSE,
    used BOOLEAN DEFAULT FALSE,
    used_at DATETIME,
    used_by VARCHAR(36),
    expires_at DATETIME NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_code (code),
    INDEX idx_store_id (store_id)
);
