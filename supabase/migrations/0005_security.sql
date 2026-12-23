-- AquaFlow 0005: immutability, audit, RLS, grants, new-company seeding

create function app.forbid() returns trigger language plpgsql as
$$ begin raise exception '% records are permanent; use a reversal', tg_table_name; end $$;
do $$ declare t text; begin
  foreach t in array array['journal_entries','journal_lines','inventory_movements','payments','audit_logs','sale_items','batch_materials'] loop
    execute format('create trigger no_change before update or delete on public.%I for each row execute function app.forbid()', t);
  end loop;
  foreach t in array array['sales','expenses','goods_receipts','production_batches'] loop
    execute format('create trigger no_delete before delete on public.%I for each row execute function app.forbid()', t);
  end loop;
end $$;

-- Every journal entry must balance at commit time, whatever wrote it.
create function app.check_balanced() returns trigger language plpgsql set search_path = '' as $$
begin
  if (select sum(debit) <> sum(credit) from public.journal_lines where entry_id = new.entry_id) then
    raise exception 'Journal entry does not balance';
  end if;
  return null;
end $$;
create constraint trigger balanced after insert on public.journal_lines
  deferrable initially deferred for each row execute function app.check_balanced();

create function app.audit() returns trigger language plpgsql security definer set search_path = '' as $$
declare r jsonb := to_jsonb(case when tg_op = 'DELETE' then old else new end);
begin
  insert into public.audit_logs (company_id, user_id, action, table_name, record)
  values (coalesce((r->>'company_id')::uuid, (r->>'id')::uuid), auth.uid(), tg_op, tg_table_name, r);
  return null;
end $$;
do $$ declare t text; begin
  foreach t in array array['companies','roles','role_permissions','profiles','warehouses','products','customers','customer_prices',
    'suppliers','goods_receipts','production_batches','sales','payments','expenses','period_closes'] loop
    execute format('create trigger audit after insert or update or delete on public.%I for each row execute function app.audit()', t);
  end loop;
end $$;

-- Lock everything, then open exactly what is needed.
revoke all on all tables in schema public from anon, authenticated;
revoke execute on all functions in schema public from public, anon, authenticated;
revoke execute on all functions in schema app from public, anon, authenticated;
grant usage on schema app to authenticated;
grant execute on function app.company_id(), app.can(text) to authenticated;

do $$ declare r record; begin
  -- reads: own company AND the listed permission (null = any active employee)
  for r in select * from (values
    ('roles',null),('role_permissions',null),('warehouses',null),('products',null),('inventory_balances','inventory.view'),
    ('inventory_movements','inventory.view'),('customers','sales.view'),('customer_prices','sales.view'),('sales','sales.view'),
    ('sale_items','sales.view'),('payments','sales.view'),('suppliers','purchasing.view'),('raw_materials','production.view'),
    ('production_batches','production.view'),('batch_materials','production.view'),
    ('material_costs','finance.view'),('product_costs','finance.view'),('batch_costs','finance.view'),('sale_costs','finance.view'),
    ('accounts','expenses.create'),('journal_entries','finance.view'),('journal_lines','finance.view'),('period_closes','finance.view'),
    ('goods_receipts','finance.view'),('goods_receipt_items','finance.view'),('audit_logs','audit.view')) v(t,p)
  loop
    execute format('alter table public.%I enable row level security', r.t);
    execute format('grant select on public.%I to authenticated', r.t);
    execute format('create policy read on public.%I for select to authenticated using (company_id = app.company_id() %s)',
      r.t, case when r.p is null then '' else format('and app.can(%L)', r.p) end);
  end loop;
  -- direct writes: master data only. Money and stock go through functions.
  for r in select * from (values ('warehouses','settings.manage'),('products','settings.manage'),('customers','customers.manage'),
    ('customer_prices','settings.manage'),('suppliers','purchasing.receive'),('roles','users.manage'),('role_permissions','users.manage')) v(t,p)
  loop
    execute format('grant insert, update on public.%I to authenticated', r.t);
    execute format('create policy add on public.%I for insert to authenticated with check (company_id = app.company_id() and app.can(%L))', r.t, r.p);
    execute format('create policy change on public.%I for update to authenticated using (company_id = app.company_id() and app.can(%L)) with check (company_id = app.company_id() and app.can(%L))', r.t, r.p, r.p);
  end loop;
end $$;
grant delete on public.role_permissions to authenticated;
create policy remove on public.role_permissions for delete to authenticated using (company_id = app.company_id() and app.can('users.manage'));

-- quantity is deliberately not writable
grant insert (company_id, code, name, unit, reorder_level, supplier_id), update (code, name, unit, reorder_level, supplier_id)
  on public.raw_materials to authenticated;
create policy add on public.raw_materials for insert to authenticated with check (company_id = app.company_id() and app.can('purchasing.receive'));
create policy change on public.raw_materials for update to authenticated using (company_id = app.company_id() and app.can('purchasing.receive')) with check (company_id = app.company_id() and app.can('purchasing.receive'));

alter table public.expenses enable row level security;
grant select on public.expenses to authenticated;
create policy read on public.expenses for select to authenticated
  using (company_id = app.company_id() and (created_by = auth.uid() or app.can('finance.view') or app.can('expenses.approve')));

alter table public.companies enable row level security;
grant select, update on public.companies to authenticated;
create policy read on public.companies for select to authenticated using (id = app.company_id());
create policy change on public.companies for update to authenticated using (id = app.company_id() and app.can('settings.manage')) with check (id = app.company_id() and app.can('settings.manage'));

alter table public.profiles enable row level security;
grant select, insert, update on public.profiles to authenticated;
create policy read on public.profiles for select to authenticated using (company_id = app.company_id() and (user_id = auth.uid() or app.can('users.manage')));
create policy add on public.profiles for insert to authenticated with check (company_id = app.company_id() and app.can('users.manage'));
create policy change on public.profiles for update to authenticated using (company_id = app.company_id() and app.can('users.manage')) with check (company_id = app.company_id() and app.can('users.manage'));

alter table public.permissions enable row level security;
grant select on public.permissions to authenticated;
create policy read on public.permissions for select to authenticated using (true);
alter table public.document_counters enable row level security;  -- no policies: functions only

do $$ declare f record; begin
  for f in select oid::regprocedure s from pg_proc where pronamespace = 'public'::regnamespace and prosecdef loop
    execute format('grant execute on function %s to authenticated', f.s);
  end loop;
end $$;

insert into public.permissions values
 ('settings.manage','Company, products, warehouses, prices'),('users.manage','Users and roles'),('audit.view','View audit log'),
 ('production.view','View production'),('production.record','Record batches'),('production.approve','Approve or reject batches'),
 ('inventory.view','View stock'),('inventory.adjust','Damage and stocktake adjustments'),
 ('purchasing.view','View suppliers'),('purchasing.receive','Receive goods, manage materials'),
 ('sales.view','View sales and customers'),('sales.create','Make sales'),('sales.discount','Give discounts'),('sales.void','Void sales'),
 ('sales.receive_payment','Record customer payments'),('customers.manage','Manage customers and credit limits'),
 ('expenses.create','Submit expenses'),('expenses.approve','Approve expenses'),
 ('finance.view','View costs, ledger and reports'),('finance.pay','Pay suppliers'),
 ('accounting.journal','Post manual journals'),('accounting.close','Close periods'),
 ('delivery.view','View all deliveries and staff names'),('delivery.manage','Plan, load and close deliveries'),
 ('fleet.manage','Vehicles and vehicle costs'),('payroll.manage','Employees and payroll'),
 ('maintenance.manage','Machines and maintenance'),('assets.manage','Fixed assets and depreciation');

-- Run once per deployment (SQL editor / service role), after creating the owner in Supabase Auth.
create function app.create_company(p_name text, p_owner uuid, p_owner_name text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare c uuid; r record; rid uuid;
begin
  insert into public.companies (name) values (p_name) returning id into c;
  for r in select * from (values
    ('Owner / Administrator', (select array_agg(code) from public.permissions)),
    ('General Manager', (select array_agg(code) from public.permissions where code not in ('users.manage','accounting.close'))),
    ('Accountant', array['audit.view','inventory.view','purchasing.view','sales.view','sales.receive_payment','production.view','expenses.create','expenses.approve','finance.view','finance.pay','accounting.journal','accounting.close','payroll.manage','assets.manage','delivery.view']),
    ('Production Supervisor', array['production.view','production.record','production.approve','inventory.view','expenses.create','maintenance.manage']),
    ('Production Operator', array['production.view','production.record']),
    ('Sales Attendant', array['sales.view','sales.create','sales.receive_payment','inventory.view','customers.manage']),
    ('Storekeeper', array['inventory.view','inventory.adjust','production.view','purchasing.view','purchasing.receive','expenses.create']),
    ('Driver', array['expenses.create']),
    ('Delivery Manager', array['inventory.view','sales.view','sales.create','sales.receive_payment','expenses.create','delivery.view','delivery.manage','fleet.manage'])) v(name, perms)
  loop
    insert into public.roles (company_id, name) values (c, r.name) returning id into rid;
    insert into public.role_permissions select c, rid, unnest(r.perms);
    if r.name = 'Owner / Administrator' then insert into public.profiles values (p_owner, c, rid, p_owner_name, true); end if;
  end loop;
  insert into public.accounts (company_id, code, name, type, is_money)
  select c, v.* from (values
    ('1000','Cash','asset',true),('1010','Mobile Money','asset',true),('1020','Bank','asset',true),
    ('1100','Accounts receivable','asset',false),('1200','Raw materials','asset',false),('1210','Work in progress','asset',false),
    ('1220','Finished goods','asset',false),('1500','Fixed assets','asset',false),('1590','Accumulated depreciation','asset',false),
    ('2000','Accounts payable','liability',false),('2100','Tax payable','liability',false),('2200','Payroll liabilities','liability',false),
    ('3000','Owner capital','equity',false),('3100','Retained earnings','equity',false),
    ('4000','Sales revenue','income',false),('4100','Delivery income','income',false),
    ('5000','Cost of goods sold','expense',false),('5100','Production losses and stock damage','expense',false),
    ('6000','Electricity','expense',false),('6010','Fuel','expense',false),('6020','Salaries','expense',false),
    ('6030','Packaging materials','expense',false),('6040','Water treatment','expense',false),('6050','Maintenance','expense',false),
    ('6060','Transportation','expense',false),('6070','Rent','expense',false),('6080','Taxes and levies','expense',false),
    ('6090','Communication','expense',false),('6100','Administrative','expense',false),('6110','Miscellaneous','expense',false),
    ('6200','Depreciation','expense',false)) v;
  insert into public.warehouses (company_id, name) values (c, 'Main warehouse');
  return c;
end $$;
revoke execute on function app.create_company(text, uuid, text) from public, anon, authenticated;
