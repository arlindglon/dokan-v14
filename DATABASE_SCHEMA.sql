-- ============================================================================
-- DOKAN POS PRO - COMPLETE SUPABASE (PostgreSQL) DATABASE SCHEMA
-- ============================================================================
-- Version: 6.2.0
-- Generated: 2025
-- Compatible with: Supabase (PostgreSQL 15+)
-- ============================================================================
-- Tables: 25
--   1.  app_users             - User accounts and authentication
--   2.  products              - Product catalog
--   3.  categories            - Product categories
--   4.  customers             - Customer database
--   5.  suppliers             - Supplier database
--   6.  sales                 - Sales records (items as JSONB)
--   7.  purchases             - Purchase records (items as JSONB)
--   8.  expenses              - Expense tracking
--   9.  app_settings          - Application settings (singleton row)
--   10. app_config            - Key-value configuration store
--   11. audit_logs            - Activity/audit logging with version control
--   12. stock_adjustments     - Stock adjustment records
--   13. cash_registers        - Cash register management
--   14. cash_shifts           - Cash shift tracking
--   15. cash_register_transactions - Individual cash transactions
--   16. branches              - Branch/store management
--   17. inventory_history     - Product inventory change history
--   18. print_templates       - Print template management
--   19. backup_history        - Backup history records
--   20. backup_api_tokens     - Backup API authentication tokens
--   21. subscription_limits   - Subscription plan feature limits
--   22. held_orders           - Held/parked POS orders (resume later)
--   23. user_sessions         - User session management
--   24. login_history         - Login attempt tracking
--   25. google_tokens         - Google OAuth token storage
-- ============================================================================


-- ============================================================================
-- 1. APP_USERS - User accounts and role-based access
-- ============================================================================
-- Stores all user accounts with hashed passwords (plaintext in current impl),
-- role-based permissions stored as JSONB, security/lockout fields, and activity tracking.
-- Referenced by: sales.created_by, purchases.created_by, audit_logs.user_id,
--             user_sessions.user_id, login_history.user_id
-- ============================================================================

CREATE TABLE IF NOT EXISTS app_users (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name            TEXT NOT NULL,
    username        TEXT NOT NULL UNIQUE,
    email           TEXT,
    phone           TEXT,
    password        TEXT NOT NULL DEFAULT '123456',
    role            TEXT NOT NULL DEFAULT 'Staff'
                    CHECK (role IN ('Master Admin', 'Admin', 'Manager', 'Staff', 'Seller', 'Viewer')),
    branch_id       UUID REFERENCES branches(id) ON DELETE SET NULL,
    is_active       BOOLEAN NOT NULL DEFAULT true,
    permissions     JSONB DEFAULT '{}'::jsonb,
    last_login      TIMESTAMPTZ,

    -- Security & Auth Fields
    failed_login_attempts   INTEGER NOT NULL DEFAULT 0,
    last_failed_login_at    TIMESTAMPTZ,
    locked_until            TIMESTAMPTZ,
    must_change_password    BOOLEAN NOT NULL DEFAULT false,
    password_reset_token    TEXT,
    password_reset_expires  TIMESTAMPTZ,
    password_changed_at     TIMESTAMPTZ,

    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- RLS: ALTER TABLE app_users ENABLE ROW LEVEL SECURITY;
-- RLS: CREATE POLICY "authenticated_read" ON app_users FOR SELECT TO authenticated USING (true);
-- RLS: CREATE POLICY "admin_all" ON app_users FOR ALL TO authenticated USING (auth.jwt() ->> 'role' = 'admin');

CREATE INDEX IF NOT EXISTS idx_app_users_username ON app_users (username);
CREATE INDEX IF NOT EXISTS idx_app_users_role ON app_users (role);
CREATE INDEX IF NOT EXISTS idx_app_users_is_active ON app_users (is_active);
CREATE INDEX IF NOT EXISTS idx_app_users_created_at ON app_users (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_app_users_locked_until ON app_users (locked_until) WHERE locked_until IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_app_users_password_reset_token ON app_users (password_reset_token) WHERE password_reset_token IS NOT NULL;


-- ============================================================================
-- 2. PRODUCTS - Product catalog
-- ============================================================================
-- Central product table. Stock starts at 0 for new products and can only
-- increase through purchases. sale_price can be 0 (internal/tracking only).
-- Referenced by: sale items (JSONB), purchase items (JSONB), stock_adjustments
-- ============================================================================

CREATE TABLE IF NOT EXISTS products (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name            TEXT NOT NULL,
    sku             TEXT NOT NULL DEFAULT '',
    barcode         TEXT,
    category        TEXT NOT NULL DEFAULT 'Other',
    sub_category    TEXT,
    unit            TEXT NOT NULL DEFAULT 'pcs',
    purchase_price  NUMERIC(12, 2) NOT NULL DEFAULT 0,
    sale_price      NUMERIC(12, 2) NOT NULL DEFAULT 0,
    wholesale_price NUMERIC(12, 2) DEFAULT 0,
    stock           INTEGER NOT NULL DEFAULT 0,
    min_stock       INTEGER NOT NULL DEFAULT 5,
    reorder_level   INTEGER NOT NULL DEFAULT 10,
    max_stock       INTEGER,
    batch_number    TEXT,
    expiry_date     DATE,
    manufacture_date DATE,
    brand           TEXT,
    image_url       TEXT,
    description     TEXT,
    is_active       BOOLEAN NOT NULL DEFAULT true,
    is_featured     BOOLEAN NOT NULL DEFAULT false,
    taxable         BOOLEAN NOT NULL DEFAULT false,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_products_name ON products (name);
CREATE INDEX IF NOT EXISTS idx_products_sku ON products (sku);
CREATE INDEX IF NOT EXISTS idx_products_barcode ON products (barcode);
CREATE INDEX IF NOT EXISTS idx_products_category ON products (category);
CREATE INDEX IF NOT EXISTS idx_products_is_active ON products (is_active);
CREATE INDEX IF NOT EXISTS idx_products_stock ON products (stock);
CREATE INDEX IF NOT EXISTS idx_products_created_at ON products (created_at DESC);


-- ============================================================================
-- 3. CATEGORIES - Product categories
-- ============================================================================
-- Simple category list. Used to populate product category dropdowns.
-- Referenced by: products.category (as TEXT, not FK)
-- ============================================================================

CREATE TABLE IF NOT EXISTS categories (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name            TEXT NOT NULL UNIQUE,
    description     TEXT,
    image           TEXT,
    is_active       BOOLEAN NOT NULL DEFAULT true,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_categories_name ON categories (name);


-- ============================================================================
-- 4. CUSTOMERS - Customer database
-- ============================================================================
-- Stores customer information for sales tracking, dues, and loyalty.
-- Referenced by: sales.customer_id
-- ============================================================================

CREATE TABLE IF NOT EXISTS customers (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name            TEXT NOT NULL,
    phone           TEXT NOT NULL DEFAULT '',
    email           TEXT,
    address         TEXT,
    city            TEXT,
    postal_code     TEXT,
    credit_limit    NUMERIC(12, 2) NOT NULL DEFAULT 0,
    due             NUMERIC(12, 2) NOT NULL DEFAULT 0,
    total_purchases NUMERIC(12, 2) NOT NULL DEFAULT 0,
    loyalty_points  INTEGER NOT NULL DEFAULT 0,
    notes           TEXT,
    is_active       BOOLEAN NOT NULL DEFAULT true,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_customers_name ON customers (name);
CREATE INDEX IF NOT EXISTS idx_customers_phone ON customers (phone);
CREATE INDEX IF NOT EXISTS idx_customers_email ON customers (email);
CREATE INDEX IF NOT EXISTS idx_customers_is_active ON customers (is_active);
CREATE INDEX IF NOT EXISTS idx_customers_created_at ON customers (created_at DESC);


-- ============================================================================
-- 5. SUPPLIERS - Supplier database
-- ============================================================================
-- Supplier information for purchase orders and balance tracking.
-- Referenced by: purchases.supplier_id
-- ============================================================================

CREATE TABLE IF NOT EXISTS suppliers (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name            TEXT NOT NULL,
    company         TEXT,
    contact         TEXT NOT NULL DEFAULT '',
    email           TEXT,
    address         TEXT,
    city            TEXT,
    postal_code     TEXT,
    balance         NUMERIC(12, 2) NOT NULL DEFAULT 0,
    credit_limit    NUMERIC(12, 2) NOT NULL DEFAULT 0,
    total_purchase  NUMERIC(12, 2) NOT NULL DEFAULT 0,
    notes           TEXT,
    is_active       BOOLEAN NOT NULL DEFAULT true,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_suppliers_name ON suppliers (name);
CREATE INDEX IF NOT EXISTS idx_suppliers_contact ON suppliers (contact);
CREATE INDEX IF NOT EXISTS idx_suppliers_is_active ON suppliers (is_active);
CREATE INDEX IF NOT EXISTS idx_suppliers_created_at ON suppliers (created_at DESC);


-- ============================================================================
-- 6. SALES - Sales records
-- ============================================================================
-- Core sales table. Items, payments, and history are stored as JSONB arrays.
-- Stock is decreased in the products table when a sale is created.
-- ============================================================================

CREATE TABLE IF NOT EXISTS sales (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    date                TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    invoice_number      TEXT NOT NULL DEFAULT '',
    customer_id         UUID REFERENCES customers(id) ON DELETE SET NULL,
    customer_name       TEXT NOT NULL DEFAULT 'Walk-in Customer',
    items               JSONB NOT NULL DEFAULT '[]'::jsonb,
    subtotal            NUMERIC(12, 2) NOT NULL DEFAULT 0,
    item_discount       NUMERIC(12, 2) NOT NULL DEFAULT 0,
    cart_discount       NUMERIC(12, 2) NOT NULL DEFAULT 0,
    tax_amount          NUMERIC(12, 2) NOT NULL DEFAULT 0,
    shipping_cost       NUMERIC(12, 2) NOT NULL DEFAULT 0,
    total               NUMERIC(12, 2) NOT NULL DEFAULT 0,
    paid                NUMERIC(12, 2) NOT NULL DEFAULT 0,
    due                 NUMERIC(12, 2) NOT NULL DEFAULT 0,
    change_amount       NUMERIC(12, 2) NOT NULL DEFAULT 0,
    payment_method      TEXT NOT NULL DEFAULT 'Cash',
    payment_status      TEXT NOT NULL DEFAULT 'Pending'
                        CHECK (payment_status IN ('Pending', 'Partial', 'Paid')),
    status              TEXT NOT NULL DEFAULT 'Completed'
                        CHECK (status IN ('Draft', 'Hold', 'Completed', 'Returned', 'Cancelled')),
    notes               TEXT,
    payments            JSONB DEFAULT '[]'::jsonb,
    history             JSONB DEFAULT '[]'::jsonb,
    created_by          UUID REFERENCES app_users(id) ON DELETE SET NULL,
    created_by_name     TEXT,
    salesman_id         UUID REFERENCES app_users(id) ON DELETE SET NULL,
    salesman_name       TEXT,
    branch_id           UUID REFERENCES branches(id) ON DELETE SET NULL,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_sales_date ON sales (date DESC);
CREATE INDEX IF NOT EXISTS idx_sales_invoice_number ON sales (invoice_number);
CREATE INDEX IF NOT EXISTS idx_sales_customer_id ON sales (customer_id);
CREATE INDEX IF NOT EXISTS idx_sales_customer_name ON sales (customer_name);
CREATE INDEX IF NOT EXISTS idx_sales_payment_status ON sales (payment_status);
CREATE INDEX IF NOT EXISTS idx_sales_status ON sales (status);
CREATE INDEX IF NOT EXISTS idx_sales_created_by ON sales (created_by);
CREATE INDEX IF NOT EXISTS idx_sales_branch_id ON sales (branch_id);
CREATE INDEX IF NOT EXISTS idx_sales_created_at ON sales (created_at DESC);


-- ============================================================================
-- 7. PURCHASES - Purchase records
-- ============================================================================
-- Records purchase orders from suppliers. Items and payments stored as JSONB.
-- Stock is increased in the products table when a purchase is created.
-- ============================================================================

CREATE TABLE IF NOT EXISTS purchases (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    date                TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    purchase_number     TEXT NOT NULL DEFAULT '',
    supplier_id         UUID REFERENCES suppliers(id) ON DELETE SET NULL,
    supplier_name       TEXT NOT NULL DEFAULT 'Unknown',
    items               JSONB NOT NULL DEFAULT '[]'::jsonb,
    subtotal            NUMERIC(12, 2) NOT NULL DEFAULT 0,
    discount            NUMERIC(12, 2) NOT NULL DEFAULT 0,
    tax_amount          NUMERIC(12, 2) NOT NULL DEFAULT 0,
    shipping_cost       NUMERIC(12, 2) NOT NULL DEFAULT 0,
    total               NUMERIC(12, 2) NOT NULL DEFAULT 0,
    paid                NUMERIC(12, 2) NOT NULL DEFAULT 0,
    balance             NUMERIC(12, 2) NOT NULL DEFAULT 0,
    payment_status      TEXT NOT NULL DEFAULT 'Pending'
                        CHECK (payment_status IN ('Pending', 'Partial', 'Paid')),
    status              TEXT NOT NULL DEFAULT 'Received'
                        CHECK (status IN ('Draft', 'Ordered', 'Received', 'Partial', 'Cancelled')),
    notes               TEXT,
    payments            JSONB DEFAULT '[]'::jsonb,
    history             JSONB DEFAULT '[]'::jsonb,
    created_by          UUID REFERENCES app_users(id) ON DELETE SET NULL,
    branch_id           UUID REFERENCES branches(id) ON DELETE SET NULL,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_purchases_date ON purchases (date DESC);
CREATE INDEX IF NOT EXISTS idx_purchases_purchase_number ON purchases (purchase_number);
CREATE INDEX IF NOT EXISTS idx_purchases_supplier_id ON purchases (supplier_id);
CREATE INDEX IF NOT EXISTS idx_purchases_supplier_name ON purchases (supplier_name);
CREATE INDEX IF NOT EXISTS idx_purchases_payment_status ON purchases (payment_status);
CREATE INDEX IF NOT EXISTS idx_purchases_status ON purchases (status);
CREATE INDEX IF NOT EXISTS idx_purchases_branch_id ON purchases (branch_id);
CREATE INDEX IF NOT EXISTS idx_purchases_created_at ON purchases (created_at DESC);


-- ============================================================================
-- 8. EXPENSES - Expense tracking
-- ============================================================================
-- Records all business expenses with categories, payment methods, and references.
-- ============================================================================

CREATE TABLE IF NOT EXISTS expenses (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    date            TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    category        TEXT NOT NULL DEFAULT 'Other',
    sub_category    TEXT,
    amount          NUMERIC(12, 2) NOT NULL DEFAULT 0,
    description     TEXT,
    payment_method  TEXT NOT NULL DEFAULT 'Cash',
    reference       TEXT,
    attachment      TEXT,
    branch_id       UUID REFERENCES branches(id) ON DELETE SET NULL,
    created_by      UUID REFERENCES app_users(id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_expenses_date ON expenses (date DESC);
CREATE INDEX IF NOT EXISTS idx_expenses_category ON expenses (category);
CREATE INDEX IF NOT EXISTS idx_expenses_payment_method ON expenses (payment_method);
CREATE INDEX IF NOT EXISTS idx_expenses_branch_id ON expenses (branch_id);
CREATE INDEX IF NOT EXISTS idx_expenses_created_at ON expenses (created_at DESC);


-- ============================================================================
-- 9. APP_SETTINGS - Application settings (singleton row)
-- ============================================================================
-- Single-row settings table. The primary row has id='default-settings'.
-- Contains all shop identity, currency, tax, receipt, and subscription settings.
-- ============================================================================

CREATE TABLE IF NOT EXISTS app_settings (
    id                                  TEXT PRIMARY KEY DEFAULT 'default-settings',

    -- Shop Identity
    shop_name                           TEXT NOT NULL DEFAULT 'Dokan Enterprise',
    shop_logo                           TEXT,
    shop_banner_image                   TEXT,
    shop_address                        TEXT,
    shop_contact                        TEXT,           -- Maps to frontend: shopPhone
    shop_email                          TEXT,
    website                             TEXT,           -- Maps to frontend: shopWebsite
    shop_bio                            TEXT,
    shop_services                       TEXT,
    tax_id                              TEXT,
    registration_no                     TEXT,

    -- Loading Screen
    loading_text                        TEXT DEFAULT 'Loading...',

    -- Currency & Tax
    currency                            TEXT NOT NULL DEFAULT 'BDT',
    currency_symbol                     TEXT NOT NULL DEFAULT '৳',
    tax_rate                            NUMERIC(5, 2) NOT NULL DEFAULT 0,
    tax_enabled                         BOOLEAN NOT NULL DEFAULT false,

    -- Social Media
    facebook                            TEXT,           -- Maps to frontend: facebookUrl
    instagram                           TEXT,           -- Maps to frontend: instagramUrl
    whatsapp                            TEXT,           -- Maps to frontend: whatsappNumber
    youtube_url                         TEXT,           -- Maps to frontend: youtubeUrl

    -- Business Hours
    opening_hours                       TEXT,

    -- Bank Details
    bank_name                           TEXT,
    bank_account_name                   TEXT,
    bank_account_number                 TEXT,
    bank_branch                         TEXT,

    -- Receipt Settings
    receipt_footer                      TEXT,
    invoice_note                        TEXT,

    -- POS Settings
    allow_walk_in_customer              BOOLEAN NOT NULL DEFAULT true,

    -- Subscription Settings
    subscription_plan                   TEXT DEFAULT 'premium'
                                        CHECK (subscription_plan IN ('free', 'basic', 'premium', 'enterprise')),
    subscription_expiry_date            TIMESTAMPTZ,
    subscription_contact_phone          TEXT,
    subscription_contact_email          TEXT,
    subscription_contact_whatsapp       TEXT,

    -- Feature Limits (JSONB for flexible plan limits)
    feature_limits                      JSONB,

    -- Auto Backup Settings
    auto_backup_enabled                 BOOLEAN DEFAULT false,
    backup_frequency                    TEXT DEFAULT 'weekly',
    last_backup_at                      TIMESTAMPTZ,
    daily_backup_time                   TEXT DEFAULT '03:00',
    monthly_backup_day                  INTEGER DEFAULT 1,
    auto_backup_destination             TEXT DEFAULT 'cloud',

    -- Timestamps
    created_at                          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at                          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);


-- ============================================================================
-- 10. APP_CONFIG - Key-value configuration store
-- ============================================================================
-- Flexible key-value store for settings that don't belong in app_settings.
-- Used for: loading screen customization, support settings, footer settings,
-- developer info, tutorials, FAQs, and other dynamic config.
-- is_secret=true values are hidden from frontend API responses.
-- ============================================================================

CREATE TABLE IF NOT EXISTS app_config (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    key             TEXT NOT NULL UNIQUE,
    value           TEXT NOT NULL DEFAULT '',
    category        TEXT,               -- e.g., 'settings', 'support', 'footer', 'developer'
    description     TEXT,
    is_secret       BOOLEAN NOT NULL DEFAULT false,  -- Hide from frontend (e.g., API keys)
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_app_config_key ON app_config (key);
CREATE INDEX IF NOT EXISTS idx_app_config_category ON app_config (category);


-- ============================================================================
-- 11. AUDIT_LOGS - Activity logging with version control
-- ============================================================================
-- Central logging table for all entity changes. Supports version control,
-- entity history tracking, and data restoration to previous versions.
-- ============================================================================

CREATE TABLE IF NOT EXISTS audit_logs (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    entity_type         TEXT NOT NULL,   -- e.g., 'products', 'sales', 'customers'
    entity_id           TEXT NOT NULL,
    action              TEXT NOT NULL
                        CHECK (action IN ('create', 'update', 'delete', 'restore', 'void', 'return')),
    old_data            JSONB,
    new_data            JSONB,
    changes             JSONB,           -- Diff of changed fields
    version_number      INTEGER NOT NULL DEFAULT 1,
    user_id             UUID REFERENCES app_users(id) ON DELETE SET NULL,
    user_name           TEXT,
    user_role           TEXT,
    ip_address          TEXT,
    user_agent          TEXT,
    description         TEXT,
    notes               TEXT,
    restored_from_id    UUID REFERENCES audit_logs(id) ON DELETE SET NULL,
    restored_by_id      UUID REFERENCES app_users(id) ON DELETE SET NULL,
    restored_by_name    TEXT,
    restored_at         TIMESTAMPTZ,
    branch_id           UUID REFERENCES branches(id) ON DELETE SET NULL,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_audit_logs_entity_type ON audit_logs (entity_type);
CREATE INDEX IF NOT EXISTS idx_audit_logs_entity_id ON audit_logs (entity_id);
CREATE INDEX IF NOT EXISTS idx_audit_logs_action ON audit_logs (action);
CREATE INDEX IF NOT EXISTS idx_audit_logs_user_id ON audit_logs (user_id);
CREATE INDEX IF NOT EXISTS idx_audit_logs_user_name ON audit_logs (user_name);
CREATE INDEX IF NOT EXISTS idx_audit_logs_created_at ON audit_logs (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_audit_logs_entity_version ON audit_logs (entity_type, entity_id, version_number);


-- ============================================================================
-- 12. STOCK_ADJUSTMENTS - Stock adjustment records
-- ============================================================================
-- Records manual stock adjustments: increase, decrease, damage, theft,
-- correction. Links to product_id and tracks previous/new stock levels.
-- ============================================================================

CREATE TABLE IF NOT EXISTS stock_adjustments (
    id              TEXT PRIMARY KEY DEFAULT '',  -- Format: adj_timestamp_random
    product_id      UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
    product_name    TEXT,
    sku             TEXT,
    adjustment_type TEXT NOT NULL
                    CHECK (adjustment_type IN ('increase', 'decrease', 'damage', 'theft', 'correction', 'adjustment')),
    quantity        NUMERIC(12, 2) NOT NULL DEFAULT 0,
    previous_stock  NUMERIC(12, 2) NOT NULL DEFAULT 0,
    new_stock       NUMERIC(12, 2) NOT NULL DEFAULT 0,
    reason          TEXT,
    reference       TEXT,
    branch_id       UUID REFERENCES branches(id) ON DELETE SET NULL,
    user_id         UUID REFERENCES app_users(id) ON DELETE SET NULL,
    user_name       TEXT,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_stock_adjustments_product_id ON stock_adjustments (product_id);
CREATE INDEX IF NOT EXISTS idx_stock_adjustments_type ON stock_adjustments (adjustment_type);
CREATE INDEX IF NOT EXISTS idx_stock_adjustments_created_at ON stock_adjustments (created_at DESC);


-- ============================================================================
-- 13. CASH_REGISTERS - Cash register management
-- ============================================================================
-- Manages physical/virtual cash registers per branch.
-- Tracks opening and current balance.
-- ============================================================================

CREATE TABLE IF NOT EXISTS cash_registers (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name            TEXT NOT NULL DEFAULT 'Cash Register',
    branch_id       UUID REFERENCES branches(id) ON DELETE SET NULL,
    opening_balance NUMERIC(12, 2) NOT NULL DEFAULT 0,
    current_balance NUMERIC(12, 2) NOT NULL DEFAULT 0,
    is_active       BOOLEAN NOT NULL DEFAULT true,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_cash_registers_branch_id ON cash_registers (branch_id);
CREATE INDEX IF NOT EXISTS idx_cash_registers_is_active ON cash_registers (is_active);


-- ============================================================================
-- 14. CASH_SHIFTS - Cash shift tracking
-- ============================================================================
-- Tracks cash register shift open/close operations.
-- A user can only have one open shift at a time.
-- ============================================================================

CREATE TABLE IF NOT EXISTS cash_shifts (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    register_id     UUID NOT NULL REFERENCES cash_registers(id) ON DELETE CASCADE,
    user_id         UUID NOT NULL REFERENCES app_users(id) ON DELETE CASCADE,
    user_name       TEXT,
    opening_amount  NUMERIC(12, 2) NOT NULL DEFAULT 0,
    closing_amount  NUMERIC(12, 2),
    expected_closing NUMERIC(12, 2),
    variance        NUMERIC(12, 2),
    opened_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    closed_at       TIMESTAMPTZ,
    status          TEXT NOT NULL DEFAULT 'open'
                    CHECK (status IN ('open', 'closed')),
    notes           TEXT,
    branch_id       UUID REFERENCES branches(id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_cash_shifts_register_id ON cash_shifts (register_id);
CREATE INDEX IF NOT EXISTS idx_cash_shifts_user_id ON cash_shifts (user_id);
CREATE INDEX IF NOT EXISTS idx_cash_shifts_status ON cash_shifts (status);
CREATE INDEX IF NOT EXISTS idx_cash_shifts_opened_at ON cash_shifts (opened_at DESC);


-- ============================================================================
-- 15. CASH_REGISTER_TRANSACTIONS - Individual cash transactions
-- ============================================================================
-- Records every cash movement (sale, refund, cash_in, cash_out, open, close)
-- within a cash register shift. Tracks running balance.
-- ============================================================================

CREATE TABLE IF NOT EXISTS cash_register_transactions (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    shift_id        UUID REFERENCES cash_shifts(id) ON DELETE SET NULL,
    register_id     UUID NOT NULL REFERENCES cash_registers(id) ON DELETE CASCADE,
    transaction_type TEXT NOT NULL
                    CHECK (transaction_type IN ('sale', 'refund', 'cash_in', 'cash_out', 'open', 'close')),
    amount          NUMERIC(12, 2) NOT NULL DEFAULT 0,
    balance_after   NUMERIC(12, 2) NOT NULL DEFAULT 0,
    notes           TEXT,
    reference_type  TEXT,               -- e.g., 'sale', 'purchase', 'expense'
    reference_id    TEXT,               -- UUID of the referenced entity
    created_by      UUID REFERENCES app_users(id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_cash_register_transactions_shift_id ON cash_register_transactions (shift_id);
CREATE INDEX IF NOT EXISTS idx_cash_register_transactions_register_id ON cash_register_transactions (register_id);
CREATE INDEX IF NOT EXISTS idx_cash_register_transactions_type ON cash_register_transactions (transaction_type);
CREATE INDEX IF NOT EXISTS idx_cash_register_transactions_created_at ON cash_register_transactions (created_at DESC);


-- ============================================================================
-- 16. BRANCHES - Branch/store management
-- ============================================================================
-- Multi-branch support. Only one branch can be the default (is_default=true).
-- ============================================================================

CREATE TABLE IF NOT EXISTS branches (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name            TEXT NOT NULL,
    code            TEXT NOT NULL UNIQUE,
    address         TEXT,
    phone           TEXT,
    email           TEXT,
    manager_id      UUID REFERENCES app_users(id) ON DELETE SET NULL,
    logo_url        TEXT,
    is_active       BOOLEAN NOT NULL DEFAULT true,
    is_default      BOOLEAN NOT NULL DEFAULT false,
    opening_time    TEXT DEFAULT '09:00',
    closing_time    TEXT DEFAULT '22:00',
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_branches_code ON branches (code);
CREATE INDEX IF NOT EXISTS idx_branches_is_active ON branches (is_active);
CREATE INDEX IF NOT EXISTS idx_branches_is_default ON branches (is_default);


-- ============================================================================
-- 17. INVENTORY_HISTORY - Product inventory change history
-- ============================================================================
-- Records every stock change event (sale, purchase, adjustment, return, damage)
-- for detailed inventory tracking and reporting.
-- ============================================================================

CREATE TABLE IF NOT EXISTS inventory_history (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    product_id      UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
    product_name    TEXT,
    sku             TEXT,
    action_type     TEXT NOT NULL
                    CHECK (action_type IN ('sale', 'purchase', 'adjustment', 'damage', 'return', 'added')),
    quantity_change NUMERIC(12, 2) NOT NULL DEFAULT 0,
    previous_stock  NUMERIC(12, 2) NOT NULL DEFAULT 0,
    new_stock       NUMERIC(12, 2) NOT NULL DEFAULT 0,
    unit_price      NUMERIC(12, 2) NOT NULL DEFAULT 0,
    total_price     NUMERIC(12, 2) NOT NULL DEFAULT 0,
    notes           TEXT,
    reference       TEXT,
    user_id         UUID REFERENCES app_users(id) ON DELETE SET NULL,
    user_name       TEXT,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_inventory_history_product_id ON inventory_history (product_id);
CREATE INDEX IF NOT EXISTS idx_inventory_history_action_type ON inventory_history (action_type);
CREATE INDEX IF NOT EXISTS idx_inventory_history_created_at ON inventory_history (created_at DESC);


-- ============================================================================
-- 18. PRINT_TEMPLATES - Print template management
-- ============================================================================
-- Stores custom print templates for invoices, receipts, purchase orders, etc.
-- Elements stored as JSONB array of template element objects.
-- is_system=true templates are seeded defaults that cannot be deleted by users.
-- ============================================================================

CREATE TABLE IF NOT EXISTS print_templates (
    id              TEXT PRIMARY KEY DEFAULT '',    -- Can be UUID or random string
    name            TEXT NOT NULL,
    type            TEXT NOT NULL DEFAULT 'invoice'
                    CHECK (type IN ('invoice', 'purchase', 'quotation', 'receipt', 'challan')),
    paper_size      TEXT NOT NULL DEFAULT 'thermal-80'
                    CHECK (paper_size IN ('thermal-58', 'thermal-80', 'a4', 'a5', 'letter')),
    is_default      BOOLEAN NOT NULL DEFAULT false,
    is_active       BOOLEAN NOT NULL DEFAULT true,
    is_system       BOOLEAN NOT NULL DEFAULT false,  -- System templates cannot be deleted
    elements        JSONB DEFAULT '[]'::jsonb,
    custom_css      TEXT,
    header          TEXT,
    footer          TEXT,
    width           INTEGER NOT NULL DEFAULT 80,
    margin          JSONB DEFAULT '{"top": 2, "right": 2, "bottom": 2, "left": 2}'::jsonb,
    created_by      UUID REFERENCES app_users(id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_print_templates_type ON print_templates (type);
CREATE INDEX IF NOT EXISTS idx_print_templates_is_default ON print_templates (is_default);


-- ============================================================================
-- 19. BACKUP_HISTORY - Backup history records
-- ============================================================================
-- Tracks all backup operations (manual, daily, monthly, auto) with metadata.
-- ============================================================================

CREATE TABLE IF NOT EXISTS backup_history (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id             TEXT,                    -- User who triggered the backup
    file_name           TEXT NOT NULL,
    file_size           BIGINT NOT NULL DEFAULT 0,
    backup_type         TEXT NOT NULL DEFAULT 'manual'
                        CHECK (backup_type IN ('manual', 'daily', 'monthly', 'full', 'auto')),
    tables_included     JSONB DEFAULT '[]'::jsonb,
    status              TEXT NOT NULL DEFAULT 'completed'
                        CHECK (status IN ('pending', 'running', 'completed', 'failed')),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_backup_history_type ON backup_history (backup_type);
CREATE INDEX IF NOT EXISTS idx_backup_history_status ON backup_history (status);
CREATE INDEX IF NOT EXISTS idx_backup_history_created_at ON backup_history (created_at DESC);


-- ============================================================================
-- 20. BACKUP_API_TOKENS - Backup API authentication tokens
-- ============================================================================
-- Secure tokens for programmatic backup access (cron jobs, external systems).
-- Tokens can have optional expiry. Token values are stored as hex strings.
-- ============================================================================

CREATE TABLE IF NOT EXISTS backup_api_tokens (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name            TEXT NOT NULL,
    token           TEXT UNIQUE NOT NULL,   -- 64-char hex string
    backup_type     TEXT NOT NULL
                    CHECK (backup_type IN ('daily', 'monthly', 'full', 'all')),
    validity_days   INTEGER,                -- NULL = lifetime/no expiry
    expires_at      TIMESTAMPTZ,
    is_active       BOOLEAN NOT NULL DEFAULT true,
    created_by      TEXT DEFAULT 'master-admin',
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    last_used_at    TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_backup_api_tokens_token ON backup_api_tokens (token);
CREATE INDEX IF NOT EXISTS idx_backup_api_tokens_is_active ON backup_api_tokens (is_active);
CREATE INDEX IF NOT EXISTS idx_backup_api_tokens_backup_type ON backup_api_tokens (backup_type);


-- ============================================================================
-- 21. SUBSCRIPTION_LIMITS - Subscription plan feature limits
-- ============================================================================
-- Stores feature limits per subscription plan (free, basic, premium, enterprise).
-- Controls max counts for products, users, and feature flags.
-- ============================================================================

CREATE TABLE IF NOT EXISTS subscription_limits (
    id                      TEXT PRIMARY KEY DEFAULT 'default',
    plan                    TEXT NOT NULL DEFAULT 'premium'
                            CHECK (plan IN ('free', 'basic', 'premium', 'enterprise')),

    -- Entity limits (-1 = unlimited)
    max_products            INTEGER NOT NULL DEFAULT -1,
    max_customers           INTEGER NOT NULL DEFAULT -1,
    max_suppliers           INTEGER NOT NULL DEFAULT -1,
    max_admins              INTEGER NOT NULL DEFAULT -1,
    max_managers            INTEGER NOT NULL DEFAULT -1,
    max_staff               INTEGER NOT NULL DEFAULT -1,
    max_sellers             INTEGER NOT NULL DEFAULT -1,
    max_viewers             INTEGER NOT NULL DEFAULT -1,

    -- Feature flags
    pos_system              BOOLEAN NOT NULL DEFAULT true,
    sales_purchases         BOOLEAN NOT NULL DEFAULT true,
    customer_management     BOOLEAN NOT NULL DEFAULT true,
    supplier_management     BOOLEAN NOT NULL DEFAULT true,
    advanced_reports        BOOLEAN NOT NULL DEFAULT false,
    auto_backup             BOOLEAN NOT NULL DEFAULT false,
    api_access              BOOLEAN NOT NULL DEFAULT false,
    priority_support        BOOLEAN NOT NULL DEFAULT false,

    created_at              TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ NOT NULL DEFAULT NOW()
);


-- ============================================================================
-- 22. HELD_ORDERS - Held/parked POS orders (resume later)
-- ============================================================================
-- Stores temporarily parked POS orders. Cart state (items, customer, discount)
-- is serialized as JSONB in the 'data' column. Orders can be resumed later
-- from either Standard POS or Scanner POS. Auto-cleanup recommended for
-- orders held longer than 24 hours.
-- ============================================================================

CREATE TABLE IF NOT EXISTS held_orders (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    hold_number     TEXT NOT NULL UNIQUE,       -- e.g., 'HOLD-0001'
    customer_name   TEXT NOT NULL DEFAULT 'Walk-in Customer',
    customer_id     UUID REFERENCES customers(id) ON DELETE SET NULL,
    item_count      INTEGER NOT NULL DEFAULT 0,
    subtotal        NUMERIC(12, 2) NOT NULL DEFAULT 0,
    discount        NUMERIC(12, 2) NOT NULL DEFAULT 0,
    total           NUMERIC(12, 2) NOT NULL DEFAULT 0,
    data            JSONB NOT NULL DEFAULT '{}', -- Serialized cart state
    created_by      UUID REFERENCES app_users(id) ON DELETE SET NULL,
    created_by_name TEXT,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_held_orders_created_at ON held_orders (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_held_orders_customer_id ON held_orders (customer_id);
CREATE INDEX IF NOT EXISTS idx_held_orders_created_by ON held_orders (created_by);


-- ============================================================================
-- 23. USER_SESSIONS - User session management
-- ============================================================================
-- Stores active user sessions for authentication. Each user can have
-- multiple sessions (different devices). Sessions can be invalidated
-- individually or all at once (force logout).
-- ============================================================================

CREATE TABLE IF NOT EXISTS user_sessions (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID NOT NULL REFERENCES app_users(id) ON DELETE CASCADE,
    session_token   TEXT NOT NULL,
    device_info     JSONB,
    ip_address      TEXT,
    user_agent      TEXT,
    is_active       BOOLEAN NOT NULL DEFAULT true,
    expires_at      TIMESTAMPTZ NOT NULL,
    last_activity_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_user_sessions_user_id ON user_sessions (user_id);
CREATE INDEX IF NOT EXISTS idx_user_sessions_is_active ON user_sessions (is_active);
CREATE INDEX IF NOT EXISTS idx_user_sessions_expires_at ON user_sessions (expires_at);


-- ============================================================================
-- 24. LOGIN_HISTORY - Login attempt tracking
-- ============================================================================
-- Records every login attempt (success or failure) for security auditing.
-- Used to track failed login attempts, detect brute force attacks,
-- and maintain an audit trail of user authentication activity.
-- ============================================================================

CREATE TABLE IF NOT EXISTS login_history (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID REFERENCES app_users(id) ON DELETE SET NULL,
    login_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    ip_address      TEXT,
    user_agent      TEXT,
    device_info     JSONB,
    status          TEXT NOT NULL DEFAULT 'failed'
                    CHECK (status IN ('success', 'failed', 'blocked')),
    failure_reason  TEXT
);

CREATE INDEX IF NOT EXISTS idx_login_history_user_id ON login_history (user_id);
CREATE INDEX IF NOT EXISTS idx_login_history_login_at ON login_history (login_at DESC);
CREATE INDEX IF NOT EXISTS idx_login_history_status ON login_history (status);


-- ============================================================================
-- 25. GOOGLE_TOKENS - Google OAuth token storage
-- ============================================================================
-- Stores Google OAuth tokens for Google Drive backup integration.
-- Tokens are refreshed automatically when they expire.
-- One row per user (keyed by user_id string).
-- ============================================================================

CREATE TABLE IF NOT EXISTS google_tokens (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         TEXT NOT NULL UNIQUE,          -- String identifier (e.g., 'default')
    access_token    TEXT NOT NULL,
    refresh_token   TEXT,
    expires_at      TIMESTAMPTZ,
    token_type      TEXT,
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_google_tokens_user_id ON google_tokens (user_id);


-- ============================================================================
-- SEED DATA
-- ============================================================================


-- ----------------------------------------------------------------------------
-- Default Branch (Main)
-- ----------------------------------------------------------------------------
INSERT INTO branches (id, name, code, address, phone, email, is_active, is_default)
VALUES (
    '00000000-0000-0000-0000-000000000001',
    'Main Branch',
    'MAIN',
    '123 Business Avenue, Suite 100, City Center',
    '+880 1234 567890',
    'info@dokan.com',
    true,
    true
) ON CONFLICT (id) DO NOTHING;


-- ----------------------------------------------------------------------------
-- Default Categories
-- ----------------------------------------------------------------------------
INSERT INTO categories (name) VALUES
    ('Electronics'),
    ('Grocery'),
    ('Beverages'),
    ('Fashion'),
    ('Medicine'),
    ('Cosmetics'),
    ('Stationery'),
    ('Household'),
    ('Other')
ON CONFLICT (name) DO NOTHING;


-- ----------------------------------------------------------------------------
-- Default Application Settings
-- ----------------------------------------------------------------------------
INSERT INTO app_settings (
    id, shop_name, shop_address, shop_contact, shop_bio, shop_services,
    currency, currency_symbol, tax_rate, tax_enabled,
    receipt_footer, allow_walk_in_customer, subscription_plan
) VALUES (
    'default-settings',
    'Dokan Enterprise',
    '123 Business Avenue, Suite 100, City Center',
    '+880 1234 567890',
    'Premium Quality - Retail & Wholesale',
    'Smartphones - Laptops - CCTV - Electronics Accessories - Repairing',
    'BDT',
    '৳',
    5,
    false,
    'Thank you for shopping with us!',
    true,
    'premium'
) ON CONFLICT (id) DO NOTHING;


-- ----------------------------------------------------------------------------
-- Default App Config Values
-- ----------------------------------------------------------------------------
-- Loading Screen Settings
INSERT INTO app_config (key, value, category, description) VALUES
    ('loading_title', 'Dokan', 'settings', 'Custom loading screen title'),
    ('loading_subtitle', 'Smart Shop Management', 'settings', 'Custom loading screen subtitle'),
    ('loading_animation_type', 'spinner', 'settings', 'Loading screen animation type')
ON CONFLICT (key) DO NOTHING;

-- App Info
INSERT INTO app_config (key, value, category, description) VALUES
    ('app_name', 'Dokan POS Pro', 'app', 'Application name'),
    ('app_version', '6.1.0', 'app', 'Application version'),
    ('production_domain', '', 'app', 'Production domain'),
    ('release_year', '2024', 'app', 'Release year')
ON CONFLICT (key) DO NOTHING;

-- Support Settings Defaults
INSERT INTO app_config (key, value, category, description) VALUES
    ('support_email', '', 'support', 'Support email address'),
    ('support_phone', '', 'support', 'Support phone number'),
    ('support_address', '', 'support', 'Support address'),
    ('support_hours', '', 'support', 'Support hours'),
    ('support_facebook', '', 'support', 'Support Facebook page'),
    ('support_whatsapp', '', 'support', 'Support WhatsApp number'),
    ('support_youtube', '', 'support', 'Support YouTube channel'),
    ('support_tutorials', '[]', 'support', 'Video tutorials (JSON)'),
    ('support_faqs', '[]', 'support', 'FAQs (JSON)'),
    ('tutorial_categories', '[]', 'support', 'Tutorial categories (JSON)'),
    ('faq_categories', '[]', 'support', 'FAQ categories (JSON)')
ON CONFLICT (key) DO NOTHING;

-- Developer Info
INSERT INTO app_config (key, value, category, description) VALUES
    ('developer_name', 'Dokan Team', 'developer', 'Developer name'),
    ('developer_website', '', 'developer', 'Developer website'),
    ('developer_email', '', 'developer', 'Developer email')
ON CONFLICT (key) DO NOTHING;


-- ----------------------------------------------------------------------------
-- Default Master Admin User
-- Password: #shant0s# (change immediately in production!)
-- ----------------------------------------------------------------------------
INSERT INTO app_users (id, name, username, email, password, role, is_active, permissions) VALUES
(
    '00000000-0000-0000-0000-000000000002',
    'Master Admin',
    'master',
    'mdshantosarker353@gmail.com',
    '#shant0s#',
    'Master Admin',
    true,
    '{
        "dashboard_view": true, "pos_access": true,
        "sales_view": true, "sales_create": true, "sales_edit": true, "sales_delete": true, "sales_return": true,
        "purchases_view": true, "purchases_create": true, "purchases_edit": true, "purchases_delete": true,
        "inventory_view": true, "inventory_create": true, "inventory_edit": true, "inventory_delete": true, "inventory_adjust": true,
        "customers_view": true, "customers_create": true, "customers_edit": true, "customers_delete": true,
        "suppliers_view": true, "suppliers_create": true, "suppliers_edit": true, "suppliers_delete": true,
        "accounting_view": true, "accounting_create": true, "accounting_edit": true, "accounting_delete": true,
        "reports_view": true, "reports_export": true, "cash_register": true, "cash_adjust": true,
        "expenses_view": true, "expenses_create": true, "expenses_edit": true, "expenses_delete": true,
        "branches_view": true, "branches_manage": true, "stock_transfer": true,
        "settings_view": true, "settings_edit": true, "print_templates": true,
        "users_view": true, "users_create": true, "users_edit": true, "users_delete": true, "users_permissions": true,
        "activity_logs": true
    }'::jsonb
) ON CONFLICT DO NOTHING;


-- ----------------------------------------------------------------------------
-- Default Subscription Limits (Premium Plan)
-- ----------------------------------------------------------------------------
INSERT INTO subscription_limits (id, plan, max_products, max_customers, max_suppliers,
    max_admins, max_managers, max_staff, max_sellers, max_viewers,
    pos_system, sales_purchases, customer_management, supplier_management,
    advanced_reports, auto_backup, api_access, priority_support)
VALUES (
    'default',
    'premium',
    -1, -1, 500, 3, 5, 10, 10, 5,
    true, true, true, true, true, true, false, true
) ON CONFLICT (id) DO NOTHING;


-- ============================================================================
-- UPDATED_AT TRIGGER FUNCTION
-- ============================================================================
-- Automatically updates the updated_at column on every row modification.
-- Apply to all tables that have an updated_at column.
-- ============================================================================

CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Apply trigger to all tables with updated_at
DO $$
DECLARE
    tbl TEXT;
BEGIN
    FOR tbl IN SELECT table_name FROM information_schema.columns
               WHERE column_name = 'updated_at'
               AND table_schema = 'public'
    LOOP
        EXECUTE format('
            CREATE TRIGGER set_updated_at
                BEFORE UPDATE ON %I
                FOR EACH ROW
                EXECUTE FUNCTION update_updated_at_column();
        ', tbl);
    END LOOP;
END;
$$;


-- ============================================================================
-- HELPER VIEWS (Optional - for common queries)
-- ============================================================================

-- Daily Sales Summary View
-- CREATE OR REPLACE VIEW daily_sales_summary AS
-- SELECT
--     DATE(date) AS sale_date,
--     COUNT(*) AS total_sales,
--     COALESCE(SUM(total), 0) AS total_revenue,
--     COALESCE(SUM(paid), 0) AS total_paid,
--     COALESCE(SUM(due), 0) AS total_due,
--     COUNT(DISTINCT customer_id) AS unique_customers
-- FROM sales
-- WHERE status = 'Completed'
-- GROUP BY DATE(date);

-- Low Stock Alert View
-- CREATE OR REPLACE VIEW low_stock_products AS
-- SELECT
--     p.id, p.name, p.sku, p.category, p.stock, p.min_stock, p.reorder_level
-- FROM products p
-- WHERE p.is_active = true
--     AND p.stock <= p.reorder_level
-- ORDER BY p.stock ASC;

-- ============================================================================
-- END OF SCHEMA
-- ============================================================================
