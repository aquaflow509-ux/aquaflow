-- AquaFlow 0001: companies, users, roles, master data
create schema if not exists app;

create table public.companies (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) > 0),
  logo_url text, address text, phones text[] not null default '{}', email text,
  location text, registration_details text,
  currency char(3) not null default 'GHS',
  receipt_footer text,
  tax_rate numeric(6,3) not null default 0 check (tax_rate between 0 and 100),
  tax_name text not null default 'Tax',
  expense_approval_threshold numeric(14,2) not null default 1000 check (expense_approval_threshold >= 0),
  preferences jsonb not null default '{}',
  created_at timestamptz not null default now()
);

create table public.roles (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies,
  name text not null,
  unique (company_id, name), unique (company_id, id)
);
create table public.permissions (code text primary key, description text not null);
create table public.role_permissions (
  company_id uuid not null, role_id uuid not null,
  permission text not null references public.permissions,
  primary key (role_id, permission),
  foreign key (company_id, role_id) references public.roles (company_id, id) on delete cascade
);
create table public.profiles (
  user_id uuid primary key references auth.users,
  company_id uuid not null references public.companies,
  role_id uuid not null,
  full_name text not null,
  active boolean not null default true,
  foreign key (company_id, role_id) references public.roles (company_id, id)
);

create table public.warehouses (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies,
  name text not null, location text, active boolean not null default true,
  unique (company_id, name), unique (company_id, id)
);
create table public.products (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies,
  code text not null, name text not null,
  sachet_ml int not null check (sachet_ml > 0),
  sachets_per_bag int not null check (sachets_per_bag > 0),
  wholesale_price numeric(14,2) not null check (wholesale_price >= 0),
  retail_price numeric(14,2) not null check (retail_price >= 0),
  min_stock int not null default 0 check (min_stock >= 0),
  active boolean not null default true,
  unique (company_id, code), unique (company_id, id)
);
create table public.customers (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies,
  name text not null, business_name text, phone text, location text,
  category text not null check (category in ('walk_in','wholesale','distributor','retailer','shop','institution')),
  credit_limit numeric(14,2) not null default 0 check (credit_limit >= 0),
  active boolean not null default true,
  unique (company_id, id)
);
create table public.customer_prices (
  company_id uuid not null, customer_id uuid not null, product_id uuid not null,
  price numeric(14,2) not null check (price >= 0),
  primary key (customer_id, product_id),
  foreign key (company_id, customer_id) references public.customers (company_id, id),
  foreign key (company_id, product_id) references public.products (company_id, id)
);
create table public.suppliers (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies,
  name text not null, phone text,
  unique (company_id, id)
);
create table public.raw_materials (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies,
  code text not null, name text not null, unit text not null,
  quantity numeric(14,3) not null default 0 check (quantity >= 0),
  reorder_level numeric(14,3) not null default 0 check (reorder_level >= 0),
  supplier_id uuid,
  unique (company_id, code), unique (company_id, id),
  foreign key (company_id, supplier_id) references public.suppliers (company_id, id)
);
-- Costs live apart from the items so that RLS can hide them from non-finance roles.
create table public.material_costs (
  company_id uuid not null, material_id uuid primary key,
  avg_cost numeric(16,6) not null default 0, stock_value numeric(16,2) not null default 0 check (stock_value >= 0),
  foreign key (company_id, material_id) references public.raw_materials (company_id, id)
);
create table public.product_costs (
  company_id uuid not null, product_id uuid primary key,
  stock_value numeric(16,2) not null default 0 check (stock_value >= 0),
  foreign key (company_id, product_id) references public.products (company_id, id)
);
create table public.inventory_balances (
  company_id uuid not null, warehouse_id uuid not null, product_id uuid not null,
  bags int not null default 0 check (bags >= 0),   -- negative stock is impossible
  primary key (warehouse_id, product_id),
  foreign key (company_id, warehouse_id) references public.warehouses (company_id, id),
  foreign key (company_id, product_id) references public.products (company_id, id)
);
create table public.inventory_movements (
  id bigint generated always as identity primary key,
  company_id uuid not null, warehouse_id uuid not null, product_id uuid not null,
  bags int not null check (bags <> 0),
  reason text not null check (reason in ('production','sale','sale_void','damage','stocktake')),
  source_id uuid not null, note text,
  created_by uuid not null, created_at timestamptz not null default now(),
  foreign key (company_id, warehouse_id) references public.warehouses (company_id, id),
  foreign key (company_id, product_id) references public.products (company_id, id)
);
create index on public.inventory_movements (company_id, created_at desc);
create index on public.inventory_movements (product_id, warehouse_id);
