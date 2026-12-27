CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE public.restaurants (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  restaurant_code varchar NOT NULL UNIQUE,
  name varchar NOT NULL,
  phone varchar,
  email varchar,
  address text,
  logo_url text,
  currency varchar DEFAULT 'USD',
  language varchar DEFAULT 'en',
  is_active boolean DEFAULT true,
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now(),
  CONSTRAINT restaurants_pkey PRIMARY KEY (id)
);

CREATE TABLE public.printers (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL,
  name text NOT NULL,
  ip_address text NOT NULL,
  port integer NOT NULL DEFAULT 9100,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT printers_pkey PRIMARY KEY (id),
  CONSTRAINT printers_restaurant_id_fkey
    FOREIGN KEY (restaurant_id)
    REFERENCES public.restaurants(id),
  CONSTRAINT printers_name_not_empty CHECK (length(btrim(name)) > 0),
  CONSTRAINT printers_port_range CHECK (port BETWEEN 1 AND 65535),
  CONSTRAINT printers_restaurant_name_key UNIQUE (restaurant_id, name)
);

CREATE TABLE public.printer_responsibilities (
  printer_id uuid NOT NULL,
  responsibility text NOT NULL,
  CONSTRAINT printer_responsibilities_pkey PRIMARY KEY (printer_id, responsibility),
  CONSTRAINT printer_responsibilities_printer_id_fkey
    FOREIGN KEY (printer_id)
    REFERENCES public.printers(id)
    ON DELETE CASCADE,
  CONSTRAINT printer_responsibilities_allowed_values
    CHECK (responsibility IN ('FOOD', 'DRINK', 'HOOKAH', 'RECEIPT', 'REPORT'))
);

CREATE INDEX printers_restaurant_active_idx
  ON public.printers (restaurant_id, is_active);

CREATE TABLE public.users (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL,
  full_name varchar NOT NULL,
  username varchar NOT NULL UNIQUE,
  password varchar NOT NULL,
  role varchar NOT NULL,
  phone varchar,
  email varchar,
  is_active boolean DEFAULT true,
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now(),
  CONSTRAINT users_pkey PRIMARY KEY (id),
  CONSTRAINT users_restaurant_id_fkey
    FOREIGN KEY (restaurant_id)
    REFERENCES public.restaurants(id)
);

CREATE TABLE public.menu_categories (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL,
  name varchar NOT NULL,
  icon varchar,
  sort_order integer DEFAULT 0,
  is_active boolean DEFAULT true,
  created_at timestamptz DEFAULT now(),
  CONSTRAINT menu_categories_pkey PRIMARY KEY (id),
  CONSTRAINT menu_categories_restaurant_id_fkey
    FOREIGN KEY (restaurant_id)
    REFERENCES public.restaurants(id)
);

CREATE TABLE public.menu_items (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL,
  category_id uuid NOT NULL,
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
  price_vip numeric NOT NULL DEFAULT 0,
  CONSTRAINT menu_items_pkey PRIMARY KEY (id),
  CONSTRAINT menu_items_restaurant_id_fkey
    FOREIGN KEY (restaurant_id)
    REFERENCES public.restaurants(id),
  CONSTRAINT menu_items_category_id_fkey
    FOREIGN KEY (category_id)
    REFERENCES public.menu_categories(id)
);

CREATE TABLE public.restaurant_tables (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL,
  table_number integer NOT NULL,
  table_name varchar,
  seats integer DEFAULT 4,
  status varchar DEFAULT 'Available',
  is_active boolean DEFAULT true,
  created_at timestamptz DEFAULT now(),
  CONSTRAINT restaurant_tables_pkey PRIMARY KEY (id),
  CONSTRAINT restaurant_tables_restaurant_id_fkey
    FOREIGN KEY (restaurant_id)
    REFERENCES public.restaurants(id)
);

CREATE TABLE public.orders (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL,
  table_id uuid NOT NULL,
  waiter_id uuid,
  order_number bigint GENERATED ALWAYS AS IDENTITY NOT NULL,
  status varchar DEFAULT 'Open',
  subtotal numeric DEFAULT 0,
  discount numeric DEFAULT 0,
  tax numeric DEFAULT 0,
  total numeric DEFAULT 0,
  payment_status varchar DEFAULT 'Unpaid',
  payment_method varchar,
  notes text,
  created_at timestamptz DEFAULT now(),
  closed_at timestamptz,
  CONSTRAINT orders_pkey PRIMARY KEY (id),
  CONSTRAINT orders_restaurant_id_fkey
    FOREIGN KEY (restaurant_id)
    REFERENCES public.restaurants(id),
  CONSTRAINT orders_table_id_fkey
    FOREIGN KEY (table_id)
    REFERENCES public.restaurant_tables(id),
  CONSTRAINT orders_waiter_id_fkey
    FOREIGN KEY (waiter_id)
    REFERENCES public.users(id)
);

CREATE TABLE public.order_items (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  order_id uuid NOT NULL,
  menu_item_id uuid NOT NULL,
  quantity integer NOT NULL DEFAULT 1,
  unit_price numeric NOT NULL,
  total_price numeric NOT NULL,
  notes text,
  created_at timestamptz DEFAULT now(),
  price_type varchar NOT NULL DEFAULT 'normal'
    CHECK (price_type IN ('normal', 'special', 'vip')),
  sent_to_kitchen boolean NOT NULL DEFAULT false,
  printed_quantity integer NOT NULL DEFAULT 0,
  CONSTRAINT order_items_pkey PRIMARY KEY (id),
  CONSTRAINT order_items_order_id_fkey
    FOREIGN KEY (order_id)
    REFERENCES public.orders(id),
  CONSTRAINT order_items_menu_item_id_fkey
    FOREIGN KEY (menu_item_id)
    REFERENCES public.menu_items(id)
);

CREATE TABLE public.expense_categories (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL,
  name text NOT NULL,
  created_at timestamptz DEFAULT now(),
  CONSTRAINT expense_categories_pkey PRIMARY KEY (id)
);

CREATE TABLE public.expenses (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL,
  category_id uuid,
  description text,
  amount numeric NOT NULL,
  expense_date date NOT NULL DEFAULT CURRENT_DATE,
  created_at timestamptz DEFAULT now(),
  CONSTRAINT expenses_pkey PRIMARY KEY (id),
  CONSTRAINT expenses_category_id_fkey
    FOREIGN KEY (category_id)
    REFERENCES public.expense_categories(id)
);

CREATE TABLE public.suppliers (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  name text NOT NULL,
  phone text,
  address text,
  notes text,
  created_at timestamptz DEFAULT now(),
  CONSTRAINT suppliers_pkey PRIMARY KEY (id)
);

CREATE TABLE public.purchases (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  supplier_id uuid,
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
  supplier_name text,
  CONSTRAINT purchases_pkey PRIMARY KEY (id),
  CONSTRAINT purchases_supplier_id_fkey
    FOREIGN KEY (supplier_id)
    REFERENCES public.suppliers(id)
);

CREATE TABLE public.supplier_payments (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  supplier_id uuid,
  amount numeric NOT NULL,
  payment_date timestamptz DEFAULT now(),
  notes text,
  created_at timestamptz DEFAULT now(),
  CONSTRAINT supplier_payments_pkey PRIMARY KEY (id),
  CONSTRAINT supplier_payments_supplier_id_fkey
    FOREIGN KEY (supplier_id)
    REFERENCES public.suppliers(id)
);

CREATE TABLE public.restaurant_settings (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  restaurant_id uuid,
  logo_url text,
  updated_at timestamptz DEFAULT now(),
  CONSTRAINT restaurant_settings_pkey PRIMARY KEY (id)
);
