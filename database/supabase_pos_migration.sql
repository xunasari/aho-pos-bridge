-- ==============================================================================
-- AHO RESTAURANT POS - MULTI-BRANCH SUPABASE MIGRATION (ISOLATED `pos` SCHEMA)
-- Target Supabase Project: xetwdxvoisypyzgylkeb
-- Completely isolated from Grand Oasis Hotel's `public.*` schema tables.
-- ==============================================================================

CREATE SCHEMA IF NOT EXISTS pos;
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ------------------------------------------------------------------------------
-- 1. BRANCHES / RESTAURANTS
-- ------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS pos.restaurants (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_code varchar NOT NULL UNIQUE,
  branch_code varchar(60) NOT NULL UNIQUE,
  name varchar NOT NULL,
  phone varchar,
  email varchar,
  address text,
  logo_url text,
  currency varchar DEFAULT 'USD',
  language varchar DEFAULT 'en',
  hotel_integration_enabled boolean NOT NULL DEFAULT false,
  is_active boolean DEFAULT true,
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now()
);

-- ------------------------------------------------------------------------------
-- 2. PRINTERS & ROUTING
-- ------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS pos.printers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL REFERENCES pos.restaurants(id),
  name text NOT NULL,
  ip_address text NOT NULL,
  port integer NOT NULL DEFAULT 9100 CHECK (port BETWEEN 1 AND 65535),
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT printers_name_not_empty CHECK (length(btrim(name)) > 0),
  CONSTRAINT printers_restaurant_name_key UNIQUE (restaurant_id, name)
);

CREATE TABLE IF NOT EXISTS pos.printer_responsibilities (
  printer_id uuid NOT NULL REFERENCES pos.printers(id) ON DELETE CASCADE,
  responsibility text NOT NULL CHECK (responsibility IN ('FOOD', 'DRINK', 'HOOKAH', 'RECEIPT', 'REPORT')),
  PRIMARY KEY (printer_id, responsibility)
);

CREATE INDEX IF NOT EXISTS printers_restaurant_active_idx
  ON pos.printers (restaurant_id, is_active);

-- ------------------------------------------------------------------------------
-- 3. USERS (Branch-scoped uniqueness: UNIQUE (restaurant_id, username))
-- ------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS pos.users (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL REFERENCES pos.restaurants(id),
  full_name varchar NOT NULL,
  username varchar NOT NULL,
  password varchar NOT NULL,
  role varchar NOT NULL,
  phone varchar,
  email varchar,
  is_active boolean DEFAULT true,
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now(),
  CONSTRAINT users_restaurant_username_key UNIQUE (restaurant_id, username)
);

-- ------------------------------------------------------------------------------
-- 4. MENU CATEGORIES & MULTI-TIER ITEMS
-- ------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS pos.menu_categories (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL REFERENCES pos.restaurants(id),
  name varchar NOT NULL,
  icon varchar,
  sort_order integer DEFAULT 0,
  is_active boolean DEFAULT true,
  created_at timestamptz DEFAULT now()
);

CREATE TABLE IF NOT EXISTS pos.menu_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL REFERENCES pos.restaurants(id),
  category_id uuid NOT NULL REFERENCES pos.menu_categories(id),
  name varchar NOT NULL,
  description text,
  price numeric NOT NULL,
  image_url text,
  is_available boolean DEFAULT true,
  sort_order integer DEFAULT 0,
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now(),
  price_normal numeric NOT NULL DEFAULT 0,
  price_special numeric NOT NULL DEFAULT 0,
  price_vip numeric NOT NULL DEFAULT 0
);

-- ------------------------------------------------------------------------------
-- 5. TABLES & ORDERS (With Hotel Folio Charge Tracking)
-- ------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS pos.restaurant_tables (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL REFERENCES pos.restaurants(id),
  table_number integer NOT NULL,
  table_name varchar,
  seats integer DEFAULT 4,
  status varchar DEFAULT 'Available',
  is_active boolean DEFAULT true,
  created_at timestamptz DEFAULT now(),
  CONSTRAINT restaurant_tables_branch_num_key UNIQUE (restaurant_id, table_number)
);

CREATE TABLE IF NOT EXISTS pos.orders (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL REFERENCES pos.restaurants(id),
  table_id uuid NOT NULL REFERENCES pos.restaurant_tables(id),
  waiter_id uuid REFERENCES pos.users(id),
  order_number bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  status varchar DEFAULT 'Open',
  subtotal numeric DEFAULT 0,
  discount numeric DEFAULT 0,
  tax numeric DEFAULT 0,
  total numeric DEFAULT 0,
  payment_status varchar DEFAULT 'Unpaid',
  payment_method varchar,
  notes text,
  hotel_room_number varchar(10),
  hotel_folio_id varchar(120),
  charged_to_room boolean NOT NULL DEFAULT false,
  hotel_charge_ref varchar(120) UNIQUE,
  created_at timestamptz DEFAULT now(),
  closed_at timestamptz
);

CREATE INDEX IF NOT EXISTS orders_restaurant_status_idx
  ON pos.orders (restaurant_id, status, created_at DESC);

CREATE TABLE IF NOT EXISTS pos.order_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id uuid NOT NULL REFERENCES pos.orders(id),
  menu_item_id uuid NOT NULL REFERENCES pos.menu_items(id),
  quantity integer NOT NULL DEFAULT 1,
  unit_price numeric NOT NULL,
  total_price numeric NOT NULL,
  notes text,
  created_at timestamptz DEFAULT now(),
  price_type varchar NOT NULL DEFAULT 'normal' CHECK (price_type IN ('normal', 'special', 'vip')),
  sent_to_kitchen boolean NOT NULL DEFAULT false,
  printed_quantity integer NOT NULL DEFAULT 0
);

-- ------------------------------------------------------------------------------
-- 6. EXPENSES, SUPPLIERS & PURCHASES (Strictly Scoped by restaurant_id)
-- ------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS pos.expense_categories (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL REFERENCES pos.restaurants(id),
  name text NOT NULL,
  created_at timestamptz DEFAULT now()
);

CREATE TABLE IF NOT EXISTS pos.expenses (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL REFERENCES pos.restaurants(id),
  category_id uuid REFERENCES pos.expense_categories(id),
  description text,
  amount numeric NOT NULL,
  expense_date date NOT NULL DEFAULT CURRENT_DATE,
  created_at timestamptz DEFAULT now()
);

CREATE TABLE IF NOT EXISTS pos.suppliers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL REFERENCES pos.restaurants(id),
  name text NOT NULL,
  phone text,
  address text,
  notes text,
  created_at timestamptz DEFAULT now()
);

CREATE INDEX IF NOT EXISTS suppliers_restaurant_idx
  ON pos.suppliers (restaurant_id);

CREATE TABLE IF NOT EXISTS pos.purchases (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL REFERENCES pos.restaurants(id),
  supplier_id uuid REFERENCES pos.suppliers(id),
  item_name text NOT NULL,
  category text,
  quantity numeric DEFAULT 1,
  unit text,
  unit_price numeric DEFAULT 0,
  total_price numeric NOT NULL,
  paid boolean DEFAULT false,
  purchase_date timestamptz DEFAULT now(),
  notes text,
  created_at timestamptz DEFAULT now(),
  supplier_name text
);

CREATE INDEX IF NOT EXISTS purchases_restaurant_date_idx
  ON pos.purchases (restaurant_id, purchase_date DESC);

CREATE TABLE IF NOT EXISTS pos.supplier_payments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL REFERENCES pos.restaurants(id),
  supplier_id uuid REFERENCES pos.suppliers(id),
  amount numeric NOT NULL,
  payment_date timestamptz DEFAULT now(),
  notes text,
  created_at timestamptz DEFAULT now()
);

CREATE INDEX IF NOT EXISTS supplier_payments_restaurant_idx
  ON pos.supplier_payments (restaurant_id);

CREATE TABLE IF NOT EXISTS pos.restaurant_settings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_id uuid UNIQUE REFERENCES pos.restaurants(id),
  logo_url text,
  updated_at timestamptz DEFAULT now()
);

-- ------------------------------------------------------------------------------
-- 7. SUPABASE DATA API DEFENSE-IN-DEPTH (RLS enabled when `anon` role exists)
-- ------------------------------------------------------------------------------
DO $$
DECLARE
  tbl text;
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    FOREACH tbl IN ARRAY ARRAY[
      'restaurants', 'printers', 'printer_responsibilities', 'users',
      'menu_categories', 'menu_items', 'restaurant_tables', 'orders',
      'order_items', 'expense_categories', 'expenses', 'suppliers',
      'purchases', 'supplier_payments', 'restaurant_settings'
    ] LOOP
      EXECUTE format('ALTER TABLE pos.%I ENABLE ROW LEVEL SECURITY', tbl);
    END LOOP;
  END IF;
END $$;

-- ------------------------------------------------------------------------------
-- 8. INITIAL BRANCH SEEDING (Karbala In-Hotel + Standalone Karbala & Duhok)
-- ------------------------------------------------------------------------------
INSERT INTO pos.restaurants (
  id, restaurant_code, branch_code, name, address, currency, language, hotel_integration_enabled, is_active
)
VALUES
  (
    '0e8715e7-ccf7-4e26-8bd0-4bd8572f9fd1',
    'KARBALA_HOTEL',
    'karbala-hotel',
    'Grand Oasis Hotel Restaurant (Karbala)',
    'Karbala Al-Muqaddasa - Inside Grand Oasis Hotel',
    'USD',
    'ar',
    true,
    true
  ),
  (
    '11111111-1111-4111-8111-111111111102',
    'KARBALA_BRANCH',
    'karbala-branch',
    'Karbala Standalone Restaurant Branch',
    'Karbala Al-Muqaddasa, Iraq',
    'IQD',
    'ar',
    false,
    true
  ),
  (
    '11111111-1111-4111-8111-111111111103',
    'DUHOK_BRANCH',
    'duhok-branch',
    'Duhok Standalone Restaurant Branch',
    'Duhok, Kurdistan Region, Iraq',
    'IQD',
    'ar',
    false,
    true
  )
ON CONFLICT (branch_code) DO NOTHING;
