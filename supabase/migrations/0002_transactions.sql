-- AquaFlow 0002: accounting, production, purchasing, sales, expenses
create table public.accounts (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies,
  code text not null, name text not null,
  type text not null check (type in ('asset','liability','equity','income','expense')),
  is_money boolean not null default false,
  unique (company_id, code), unique (company_id, id)
);
create table public.journal_entries (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies,
  entry_date date not null, memo text not null,
  source_type text not null, source_id uuid not null,
  reverses uuid unique,   -- an entry can be reversed only once
  created_by uuid not null, created_at timestamptz not null default now(),
  unique (company_id, id),
  foreign key (company_id, reverses) references public.journal_entries (company_id, id)
);
create index on public.journal_entries (company_id, entry_date);
create index on public.journal_entries (source_id);
create table public.journal_lines (
  id bigint generated always as identity primary key,
  company_id uuid not null, entry_id uuid not null, account_id uuid not null,
  debit numeric(16,2) not null default 0 check (debit >= 0),
  credit numeric(16,2) not null default 0 check (credit >= 0),
  check ((debit > 0) <> (credit > 0)),
  foreign key (company_id, entry_id) references public.journal_entries (company_id, id),
  foreign key (company_id, account_id) references public.accounts (company_id, id)
);
create index on public.journal_lines (entry_id);
create index on public.journal_lines (account_id);
create table public.period_closes (
  company_id uuid primary key references public.companies,
  closed_through date not null, closed_by uuid not null
);
create table public.document_counters (
  company_id uuid not null references public.companies, kind text not null, value bigint not null,
  primary key (company_id, kind)
);

create table public.goods_receipts (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies,
  number text not null, supplier_id uuid not null, supplier_invoice text,
  total numeric(14,2) not null check (total > 0),
  paid numeric(14,2) not null default 0 check (paid >= 0 and paid <= total),
  request_id uuid not null, created_by uuid not null, created_at timestamptz not null default now(),
  unique (company_id, request_id), unique (company_id, number), unique (company_id, id),
  foreign key (company_id, supplier_id) references public.suppliers (company_id, id)
);
create table public.goods_receipt_items (
  company_id uuid not null, receipt_id uuid not null, material_id uuid not null,
  quantity numeric(14,3) not null check (quantity > 0),
  amount numeric(14,2) not null check (amount > 0),
  foreign key (company_id, receipt_id) references public.goods_receipts (company_id, id),
  foreign key (company_id, material_id) references public.raw_materials (company_id, id)
);

create table public.production_batches (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies,
  batch_no text not null, product_id uuid not null, warehouse_id uuid not null,
  production_date date not null,
  bags_produced int not null check (bags_produced > 0),
  bags_rejected int not null default 0 check (bags_rejected >= 0),
  sachets_rejected int not null default 0 check (sachets_rejected >= 0),
  sachets_per_bag int not null,
  total_sachets bigint generated always as (bags_produced::bigint * sachets_per_bag) stored,
  started_at timestamptz, ended_at timestamptz,
  downtime_minutes int not null default 0 check (downtime_minutes >= 0), downtime_reason text,
  machine text, operator_name text, supervisor_name text, notes text,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  inspected_by uuid, inspected_at timestamptz, inspection_remarks text,
  request_id uuid not null, created_by uuid not null, created_at timestamptz not null default now(),
  check (bags_rejected <= bags_produced), check (ended_at is null or ended_at >= started_at),
  unique (company_id, batch_no), unique (company_id, request_id), unique (company_id, id),
  foreign key (company_id, product_id) references public.products (company_id, id),
  foreign key (company_id, warehouse_id) references public.warehouses (company_id, id)
);
create table public.batch_materials (
  company_id uuid not null, batch_id uuid not null, material_id uuid not null,
  quantity numeric(14,3) not null check (quantity > 0),
  primary key (batch_id, material_id),
  foreign key (company_id, batch_id) references public.production_batches (company_id, id),
  foreign key (company_id, material_id) references public.raw_materials (company_id, id)
);
create table public.batch_costs (
  company_id uuid not null, batch_id uuid primary key,
  material_cost numeric(14,2) not null, other_cost numeric(14,2) not null,
  foreign key (company_id, batch_id) references public.production_batches (company_id, id)
);

create table public.sales (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies,
  receipt_no text not null, customer_id uuid, warehouse_id uuid not null,
  price_type text not null check (price_type in ('wholesale','retail')),
  subtotal numeric(14,2) not null, discount numeric(14,2) not null default 0 check (discount >= 0),
  tax numeric(14,2) not null default 0, total numeric(14,2) not null check (total > 0),
  paid numeric(14,2) not null default 0 check (paid >= 0 and paid <= total),
  status text not null default 'completed' check (status in ('completed','void')),
  void_reason text,
  request_id uuid not null, created_by uuid not null, created_at timestamptz not null default now(),
  unique (company_id, request_id), unique (company_id, receipt_no), unique (company_id, id),
  foreign key (company_id, customer_id) references public.customers (company_id, id),
  foreign key (company_id, warehouse_id) references public.warehouses (company_id, id)
);
create index on public.sales (company_id, created_at desc);
create index on public.sales (customer_id) where status = 'completed';
create table public.sale_items (
  company_id uuid not null, sale_id uuid not null, product_id uuid not null,
  bags int not null check (bags > 0), unit_price numeric(14,2) not null,
  primary key (sale_id, product_id),
  foreign key (company_id, sale_id) references public.sales (company_id, id),
  foreign key (company_id, product_id) references public.products (company_id, id)
);
create table public.sale_costs (
  company_id uuid not null, sale_id uuid not null, product_id uuid not null,
  cost numeric(14,2) not null,
  primary key (sale_id, product_id),
  foreign key (company_id, sale_id) references public.sales (company_id, id)
);
create table public.payments (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies,
  sale_id uuid not null, amount numeric(14,2) not null check (amount > 0),
  method text not null check (method in ('cash','momo','bank')), reference text,
  at_sale boolean not null default false,
  request_id uuid not null, created_by uuid not null, created_at timestamptz not null default now(),
  unique (company_id, request_id),
  foreign key (company_id, sale_id) references public.sales (company_id, id)
);
create table public.expenses (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies,
  title text not null, account_id uuid not null, amount numeric(14,2) not null check (amount > 0),
  expense_date date not null, method text not null check (method in ('cash','momo','bank')),
  recipient text, description text, receipt_path text,
  status text not null check (status in ('pending','posted','rejected')),
  approved_by uuid,
  request_id uuid not null, created_by uuid not null, created_at timestamptz not null default now(),
  unique (company_id, request_id),
  foreign key (company_id, account_id) references public.accounts (company_id, id)
);
create table public.audit_logs (
  id bigint generated always as identity primary key,
  company_id uuid not null, user_id uuid, action text not null, table_name text not null,
  record jsonb not null, created_at timestamptz not null default now()
);
create index on public.audit_logs (company_id, created_at desc);
