-- AquaFlow 0006: staff, maintenance, fleet, purchasing orders, deliveries, payroll, assets, reconciliation
create table public.employees (
  id uuid primary key default gen_random_uuid(), company_id uuid not null references public.companies,
  full_name text not null, phone text, address text,
  department text not null check (department in ('Production','Sales','Accounts','Warehouse','Distribution','Administration')),
  position text, hired_on date, status text not null default 'active' check (status in ('active','suspended','left')),
  unique (company_id, id)
);
create table public.employee_pay (  -- separate so names are visible without salaries
  company_id uuid not null, employee_id uuid primary key, salary numeric(14,2) not null check (salary >= 0),
  foreign key (company_id, employee_id) references public.employees (company_id, id)
);
alter table public.profiles add column employee_id uuid,
  add foreign key (company_id, employee_id) references public.employees (company_id, id);
alter table public.warehouses add column is_transit boolean not null default false;

create table public.machines (
  id uuid primary key default gen_random_uuid(), company_id uuid not null references public.companies,
  name text not null, unique (company_id, name), unique (company_id, id)
);
create table public.machine_maintenance (
  id uuid primary key default gen_random_uuid(), company_id uuid not null, machine_id uuid not null,
  done_on date not null, kind text not null, repairs text, cost numeric(14,2) not null default 0 check (cost >= 0),
  technician text, next_due date, downtime_minutes int not null default 0 check (downtime_minutes >= 0),
  request_id uuid not null, unique (company_id, request_id),
  foreign key (company_id, machine_id) references public.machines (company_id, id)
);
create table public.quality_tests (
  id uuid primary key default gen_random_uuid(), company_id uuid not null, batch_id uuid not null,
  tested_on date not null default current_date, inspector text not null, treatment_checks text,
  ph numeric(4,2) check (ph between 0 and 14), tds_ppm numeric(8,2), residual_chlorine numeric(6,3),
  microbial_result text, result text not null check (result in ('pass','fail')), remarks text,
  foreign key (company_id, batch_id) references public.production_batches (company_id, id)
);
create table public.vehicles (
  id uuid primary key default gen_random_uuid(), company_id uuid not null references public.companies,
  registration text not null, type text, capacity_bags int not null check (capacity_bags > 0), driver_id uuid,
  insurance_expiry date, roadworthy_expiry date,
  status text not null default 'available' check (status in ('available','in_use','maintenance','retired')),
  unique (company_id, registration), unique (company_id, id),
  foreign key (company_id, driver_id) references public.employees (company_id, id)
);
create table public.purchase_orders (
  id uuid primary key default gen_random_uuid(), company_id uuid not null references public.companies,
  number text not null, supplier_id uuid not null, status text not null default 'open' check (status in ('open','received','cancelled')),
  total numeric(14,2) not null, receipt_id uuid, request_id uuid not null, created_at timestamptz not null default now(),
  unique (company_id, request_id), unique (company_id, id),
  foreign key (company_id, supplier_id) references public.suppliers (company_id, id),
  foreign key (company_id, receipt_id) references public.goods_receipts (company_id, id)
);
create table public.purchase_order_items (
  company_id uuid not null, order_id uuid not null, material_id uuid not null,
  quantity numeric(14,3) not null check (quantity > 0), amount numeric(14,2) not null check (amount > 0),
  foreign key (company_id, order_id) references public.purchase_orders (company_id, id),
  foreign key (company_id, material_id) references public.raw_materials (company_id, id)
);
create table public.deliveries (
  id uuid primary key default gen_random_uuid(), company_id uuid not null references public.companies,
  number text not null, customer_id uuid not null, warehouse_id uuid not null, destination text not null,
  vehicle_id uuid, driver_id uuid, assistant_id uuid,
  price_type text not null default 'wholesale' check (price_type in ('wholesale','retail')),
  status text not null default 'pending' check (status in ('pending','assigned','loaded','in_transit','delivered','partially_delivered','returned','cancelled')),
  sale_id uuid, returns_inspected boolean not null default false,
  request_id uuid not null, created_at timestamptz not null default now(), completed_at timestamptz,
  unique (company_id, request_id), unique (company_id, number), unique (company_id, id),
  foreign key (company_id, customer_id) references public.customers (company_id, id),
  foreign key (company_id, warehouse_id) references public.warehouses (company_id, id),
  foreign key (company_id, vehicle_id) references public.vehicles (company_id, id),
  constraint deliveries_driver_fk foreign key (company_id, driver_id) references public.employees (company_id, id),
  constraint deliveries_assistant_fk foreign key (company_id, assistant_id) references public.employees (company_id, id),
  foreign key (company_id, sale_id) references public.sales (company_id, id)
);
create table public.delivery_items (
  company_id uuid not null, delivery_id uuid not null, product_id uuid not null,
  bags int not null check (bags > 0), delivered int not null default 0, returned int not null default 0, damaged int not null default 0,
  check (delivered >= 0 and returned >= 0 and damaged >= 0 and delivered + returned + damaged <= bags),
  primary key (delivery_id, product_id),
  foreign key (company_id, delivery_id) references public.deliveries (company_id, id),
  foreign key (company_id, product_id) references public.products (company_id, id)
);
create table public.vehicle_logs (
  id uuid primary key default gen_random_uuid(), company_id uuid not null, vehicle_id uuid not null, delivery_id uuid,
  kind text not null check (kind in ('fuel','maintenance','repair','other')), done_on date not null,
  litres numeric(10,2), odometer_km numeric(12,1), amount numeric(14,2) not null check (amount > 0), note text,
  request_id uuid not null, unique (company_id, request_id),
  foreign key (company_id, vehicle_id) references public.vehicles (company_id, id),
  foreign key (company_id, delivery_id) references public.deliveries (company_id, id)
);
create table public.payroll (
  id uuid primary key default gen_random_uuid(), company_id uuid not null, employee_id uuid not null,
  month date not null, salary numeric(14,2) not null, allowances numeric(14,2) not null default 0 check (allowances >= 0),
  deductions numeric(14,2) not null default 0 check (deductions >= 0),
  net numeric(14,2) not null check (net >= 0), created_at timestamptz not null default now(),
  unique (company_id, employee_id, month),
  foreign key (company_id, employee_id) references public.employees (company_id, id)
);
create table public.fixed_assets (
  id uuid primary key default gen_random_uuid(), company_id uuid not null references public.companies,
  name text not null, bought_on date not null, cost numeric(14,2) not null check (cost > 0),
  salvage numeric(14,2) not null default 0 check (salvage >= 0 and salvage <= cost),
  life_months int not null check (life_months > 0), depreciated numeric(14,2) not null default 0,
  request_id uuid not null, unique (company_id, request_id), unique (company_id, id)
);
create table public.depreciation_runs (
  company_id uuid not null, asset_id uuid not null, month date not null, amount numeric(14,2) not null,
  primary key (asset_id, month), foreign key (company_id, asset_id) references public.fixed_assets (company_id, id)
);
create table public.reconciliations (
  id uuid primary key default gen_random_uuid(), company_id uuid not null, account_id uuid not null,
  statement_date date not null, statement_balance numeric(16,2) not null, book_balance numeric(16,2) not null,
  difference numeric(16,2) generated always as (statement_balance - book_balance) stored,
  note text, created_by uuid not null, created_at timestamptz not null default now(),
  foreign key (company_id, account_id) references public.accounts (company_id, id)
);
create table public.payment_reversals (
  payment_id uuid primary key references public.payments, company_id uuid not null,
  reason text not null, created_by uuid not null, created_at timestamptz not null default now()
);
alter table public.inventory_movements drop constraint inventory_movements_reason_check,
  add check (reason in ('production','sale','sale_void','damage','stocktake','transfer','dispatch','return','opening'));

create function app.employee_id() returns uuid language sql stable security definer set search_path = '' as
$$ select employee_id from public.profiles where user_id = auth.uid() and active $$;

-- Stock on vehicles lives in a hidden "In transit" location that only delivery operations may use.
create function app.transit(c uuid) returns uuid language plpgsql security definer set search_path = '' as $$
declare w uuid;
begin
  select id into w from public.warehouses where company_id = c and is_transit;
  if w is null then insert into public.warehouses (company_id, name, is_transit) values (c, 'In transit', true) returning id into w; end if;
  return w;
end $$;
create function app.guard_transit() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if coalesce(current_setting('app.delivery', true),'') <> 'on'
     and exists (select 1 from public.warehouses where id = new.warehouse_id and is_transit) then
    raise exception 'Stock in transit is managed through deliveries';
  end if;
  return new;
end $$;
create trigger guard_transit before insert on public.inventory_movements for each row execute function app.guard_transit();

create function app.spend(c uuid, d date, memo text, code text, amount numeric, method text, sid uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform app.post(c, d, memo, 'cost', sid, jsonb_build_array(
    jsonb_build_object('account', app.account(c,code), 'debit', amount),
    jsonb_build_object('account', app.money_account(c,method), 'credit', amount)));
end $$;

create function public.record_maintenance(p_request uuid, p jsonb, p_method text default 'cash')
returns void language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('maintenance.manage'); v uuid; amt numeric := round(coalesce((p->>'cost')::numeric,0),2);
begin
  perform app.lock_request(c, p_request);
  if exists (select 1 from public.machine_maintenance where company_id = c and request_id = p_request) then return; end if;
  insert into public.machine_maintenance (company_id, machine_id, done_on, kind, repairs, cost, technician, next_due, downtime_minutes, request_id)
  values (c, (p->>'machine_id')::uuid, (p->>'done_on')::date, p->>'kind', p->>'repairs', amt, p->>'technician',
          (p->>'next_due')::date, coalesce((p->>'downtime_minutes')::int,0), p_request) returning id into v;
  if amt > 0 then perform app.spend(c, (p->>'done_on')::date, 'Machine maintenance', '6050', amt, p_method, v); end if;
end $$;

create function public.record_vehicle_cost(p_request uuid, p jsonb, p_method text default 'cash')
returns void language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('fleet.manage'); v uuid; amt numeric := round((p->>'amount')::numeric,2);
begin
  perform app.lock_request(c, p_request);
  if exists (select 1 from public.vehicle_logs where company_id = c and request_id = p_request) then return; end if;
  insert into public.vehicle_logs (company_id, vehicle_id, delivery_id, kind, done_on, litres, odometer_km, amount, note, request_id)
  values (c, (p->>'vehicle_id')::uuid, (p->>'delivery_id')::uuid, p->>'kind', (p->>'done_on')::date,
          (p->>'litres')::numeric, (p->>'odometer_km')::numeric, amt, p->>'note', p_request) returning id into v;
  perform app.spend(c, (p->>'done_on')::date, 'Vehicle ' || (p->>'kind'),
    case p->>'kind' when 'fuel' then '6010' when 'other' then '6060' else '6050' end, amt, p_method, v);
end $$;

create function public.create_purchase_order(p_request uuid, p_supplier uuid, p_items jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('purchasing.receive'); v uuid;
begin
  perform app.lock_request(c, p_request);
  select id into v from public.purchase_orders where company_id = c and request_id = p_request;
  if v is not null then return v; end if;
  if coalesce(jsonb_array_length(p_items),0) = 0 then raise exception 'At least one item is required'; end if;
  insert into public.purchase_orders (company_id, number, supplier_id, total, request_id)
  select c, app.next_no(c,'po','PO'), p_supplier, sum(round((x->>'amount')::numeric,2)), p_request
  from jsonb_array_elements(p_items) x returning id into v;
  insert into public.purchase_order_items
  select c, v, (x->>'material_id')::uuid, (x->>'quantity')::numeric, round((x->>'amount')::numeric,2) from jsonb_array_elements(p_items) x;
  return v;
end $$;

-- Receives an order in full. For part shipments, cancel it and use receive_goods with the actual quantities.
create function public.receive_purchase_order(p_request uuid, p_order uuid, p_invoice text)
returns void language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('purchasing.receive'); o public.purchase_orders; r uuid;
begin
  select * into o from public.purchase_orders where id = p_order and company_id = c for update;
  if o.id is null or o.status <> 'open' then raise exception 'No open order found'; end if;
  r := public.receive_goods(p_request, o.supplier_id, p_invoice,
    (select jsonb_agg(jsonb_build_object('material_id', material_id, 'quantity', quantity, 'amount', amount))
     from public.purchase_order_items where order_id = o.id));
  update public.purchase_orders set status = 'received', receipt_id = r where id = o.id;
end $$;

create function public.cancel_purchase_order(p_order uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('purchasing.receive');
begin
  update public.purchase_orders set status = 'cancelled' where id = p_order and company_id = c and status = 'open';
  if not found then raise exception 'No open order found'; end if;
end $$;

create function public.transfer_stock(p_request uuid, p_from uuid, p_to uuid, p_product uuid, p_bags int)
returns void language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('inventory.adjust');
begin
  perform app.lock_request(c, p_request);
  if exists (select 1 from public.inventory_movements where company_id = c and source_id = p_request) then return; end if;
  if coalesce(p_bags,0) <= 0 or p_from = p_to then raise exception 'Choose two locations and a positive quantity'; end if;
  perform app.move_stock(c, p_from, p_product, -p_bags, 'transfer', p_request);
  perform app.move_stock(c, p_to, p_product, p_bags, 'transfer', p_request);
end $$;

-- p: customer_id, warehouse_id, destination, price_type, vehicle_id, driver_id, assistant_id
create function public.create_delivery(p_request uuid, p jsonb, p_items jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('delivery.manage'); v uuid;
begin
  perform app.lock_request(c, p_request);
  select id into v from public.deliveries where company_id = c and request_id = p_request;
  if v is not null then return v; end if;
  if coalesce(jsonb_array_length(p_items),0) = 0 then raise exception 'At least one item is required'; end if;
  if exists (select 1 from public.warehouses where id = (p->>'warehouse_id')::uuid and is_transit) then
    raise exception 'Choose a real warehouse'; end if;
  insert into public.deliveries (company_id, number, customer_id, warehouse_id, destination, price_type, vehicle_id, driver_id, assistant_id, status, request_id)
  values (c, app.next_no(c,'delivery','D'), (p->>'customer_id')::uuid, (p->>'warehouse_id')::uuid, p->>'destination',
    coalesce(p->>'price_type','wholesale'), (p->>'vehicle_id')::uuid, (p->>'driver_id')::uuid, (p->>'assistant_id')::uuid,
    case when p->>'vehicle_id' is not null and p->>'driver_id' is not null then 'assigned' else 'pending' end, p_request)
  returning id into v;
  insert into public.delivery_items (company_id, delivery_id, product_id, bags)
  select c, v, (x->>'product_id')::uuid, sum((x->>'bags')::int) from jsonb_array_elements(p_items) x group by 3;
  return v;
end $$;

create function public.assign_delivery(p_delivery uuid, p_vehicle uuid, p_driver uuid, p_assistant uuid default null)
returns void language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('delivery.manage');
begin
  if p_vehicle is null or p_driver is null then raise exception 'Vehicle and driver are required'; end if;
  update public.deliveries set vehicle_id = p_vehicle, driver_id = p_driver, assistant_id = p_assistant, status = 'assigned'
    where id = p_delivery and company_id = c and status in ('pending','assigned');
  if not found then raise exception 'Delivery cannot be reassigned'; end if;
end $$;

create function public.set_delivery_status(p_delivery uuid, p_status text)
returns void language plpgsql security definer set search_path = '' as $$
declare c uuid := app.company_id(); d public.deliveries; i record; cap int; t uuid;
begin
  select * into d from public.deliveries where id = p_delivery and company_id = c for update;
  if d.id is null then raise exception 'Delivery not found'; end if;
  -- the assigned driver may only start the trip
  if not (app.can('delivery.manage') or (p_status = 'in_transit' and d.driver_id = app.employee_id())) then
    raise exception 'Permission denied: delivery.manage' using errcode = '42501'; end if;
  if p_status = 'loaded' and d.status = 'assigned' then
    select capacity_bags into cap from public.vehicles where id = d.vehicle_id and status = 'available' for update;
    if cap is null then raise exception 'Vehicle is not available'; end if;
    if (select sum(bags) from public.delivery_items where delivery_id = d.id) > cap then raise exception 'Load exceeds vehicle capacity'; end if;
    perform set_config('app.delivery','on',true);
    t := app.transit(c);
    for i in select * from public.delivery_items where delivery_id = d.id order by product_id loop
      perform app.move_stock(c, d.warehouse_id, i.product_id, -i.bags, 'dispatch', d.id);
      perform app.move_stock(c, t, i.product_id, i.bags, 'dispatch', d.id);
    end loop;
    perform set_config('app.delivery','off',true);
    update public.vehicles set status = 'in_use' where id = d.vehicle_id;
  elsif not ((p_status = 'in_transit' and d.status = 'loaded') or (p_status = 'cancelled' and d.status in ('pending','assigned'))) then
    raise exception 'Cannot change a % delivery to %', d.status, p_status;
  end if;
  update public.deliveries set status = p_status where id = d.id;
end $$;

-- p_items: [{"product_id":..,"bags": delivered}]. This is the moment the sale is recognised.
create function public.complete_delivery(p_request uuid, p_delivery uuid, p_items jsonb, p_paid numeric default 0, p_method text default 'cash')
returns void language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('delivery.manage'); d public.deliveries; i record; s uuid; sold jsonb; total int; got int := 0;
begin
  perform app.lock_request(c, p_request);
  select * into d from public.deliveries where id = p_delivery and company_id = c for update;
  if d.id is null then raise exception 'Delivery not found'; end if;
  if d.status in ('delivered','partially_delivered','returned') then return; end if;
  if d.status not in ('loaded','in_transit') then raise exception 'Delivery is not on the road'; end if;
  for i in select (x->>'product_id')::uuid p, sum((x->>'bags')::int)::int n from jsonb_array_elements(coalesce(p_items,'[]')) x group by 1 loop
    update public.delivery_items set delivered = i.n where delivery_id = d.id and product_id = i.p and i.n between 0 and bags;
    if not found then raise exception 'Delivered quantity is invalid for a product'; end if;
    got := got + i.n;
  end loop;
  select sum(bags) into total from public.delivery_items where delivery_id = d.id;
  if got > 0 then
    select jsonb_agg(jsonb_build_object('product_id', product_id, 'bags', delivered)) into sold
      from public.delivery_items where delivery_id = d.id and delivered > 0;
    perform set_config('app.delivery','on',true);
    s := public.create_sale(p_request, d.customer_id, app.transit(c), d.price_type, sold, 0, p_paid, p_method, d.number);
    perform set_config('app.delivery','off',true);
  elsif coalesce(p_paid,0) <> 0 then raise exception 'Nothing was delivered, so no payment can be taken';
  end if;
  update public.deliveries set sale_id = s, completed_at = now(), returns_inspected = (got = total),
    status = case when got = total then 'delivered' when got = 0 then 'returned' else 'partially_delivered' end where id = d.id;
  update public.vehicles set status = 'available' where id = d.vehicle_id;
end $$;

-- p_items: [{"product_id":..,"good": n,"damaged": n}] for everything that came back.
create function public.inspect_return(p_delivery uuid, p_items jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('inventory.adjust'); d public.deliveries; i record; t uuid; val numeric;
begin
  select * into d from public.deliveries where id = p_delivery and company_id = c for update;
  if d.id is null or d.status not in ('partially_delivered','returned') or d.returns_inspected then
    raise exception 'No returns waiting for inspection'; end if;
  perform set_config('app.delivery','on',true);
  t := app.transit(c);
  for i in select it.product_id, it.bags - it.delivered back,
             coalesce((x->>'good')::int,0) good, coalesce((x->>'damaged')::int,0) bad
           from public.delivery_items it
           left join jsonb_array_elements(p_items) x on (x->>'product_id')::uuid = it.product_id
           where it.delivery_id = d.id order by 1 loop
    if i.good < 0 or i.bad < 0 or i.good + i.bad <> i.back then raise exception 'Good plus damaged must equal the % bags returned', i.back; end if;
    update public.delivery_items set returned = i.good, damaged = i.bad where delivery_id = d.id and product_id = i.product_id;
    if i.good > 0 then
      perform app.move_stock(c, t, i.product_id, -i.good, 'return', d.id);
      perform app.move_stock(c, d.warehouse_id, i.product_id, i.good, 'return', d.id);
    end if;
    if i.bad > 0 then
      val := app.cost_out(c, i.product_id, i.bad);
      perform app.move_stock(c, t, i.product_id, -i.bad, 'damage', d.id);
      perform app.post(c, current_date, 'Damaged delivery return', 'return', d.id, jsonb_build_array(
        jsonb_build_object('account', app.account(c,'5100'), 'debit', val),
        jsonb_build_object('account', app.account(c,'1220'), 'credit', val)));
    end if;
  end loop;
  perform set_config('app.delivery','off',true);
  update public.deliveries set returns_inspected = true where id = d.id;
end $$;

create function public.reverse_payment(p_payment uuid, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('sales.void'); p public.payments; s public.sales;
begin
  if coalesce(trim(p_reason),'') = '' then raise exception 'A reason is required'; end if;
  select * into p from public.payments where id = p_payment and company_id = c;
  if p.id is null or p.at_sale then raise exception 'Only later payments can be reversed; void the sale instead'; end if;
  select * into s from public.sales where id = p.sale_id for update;
  insert into public.payment_reversals values (p.id, c, p_reason, auth.uid(), now());  -- unique: once only
  update public.sales set paid = paid - p.amount where id = s.id;
  perform app.reverse_source(c, p.id, p_reason);
end $$;

create or replace function public.void_sale(p_sale uuid, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('sales.void'); s public.sales; i record;
begin
  if coalesce(trim(p_reason),'') = '' then raise exception 'A reason is required'; end if;
  select * into s from public.sales where id = p_sale and company_id = c for update;
  if s.id is null or s.status <> 'completed' then raise exception 'Sale not found or already void'; end if;
  if exists (select 1 from public.payments p where p.sale_id = s.id and not p.at_sale
             and not exists (select 1 from public.payment_reversals r where r.payment_id = p.id)) then
    raise exception 'Reverse the later payments first';
  end if;
  if exists (select 1 from public.deliveries where sale_id = s.id) then
    raise exception 'This sale came from a delivery; correct it with the accountant'; end if;
  update public.sales set status = 'void', void_reason = p_reason where id = s.id;
  for i in select it.product_id, it.bags, sc.cost from public.sale_items it
             join public.sale_costs sc using (sale_id, product_id) where it.sale_id = s.id order by 1 loop
    update public.product_costs set stock_value = stock_value + i.cost where product_id = i.product_id;
    perform app.move_stock(c, s.warehouse_id, i.product_id, i.bags, 'sale_void', s.id, p_reason);
  end loop;
  perform app.reverse_source(c, s.id, p_reason);
end $$;

-- p_lines: [{"employee_id":..,"allowances":n,"deductions":n}] ; salary comes from the database
create function public.run_payroll(p_month date, p_lines jsonb, p_method text default 'bank')
returns void language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('payroll.manage'); m date := date_trunc('month', p_month)::date; i record; pid uuid; sal numeric;
begin
  if coalesce(jsonb_array_length(p_lines),0) = 0 then raise exception 'Add at least one employee'; end if;
  for i in select (x->>'employee_id')::uuid e, round(coalesce((x->>'allowances')::numeric,0),2) a,
                  round(coalesce((x->>'deductions')::numeric,0),2) d from jsonb_array_elements(p_lines) x loop
    select p.salary into sal from public.employee_pay p join public.employees e on e.id = p.employee_id
      where p.employee_id = i.e and p.company_id = c and e.status = 'active';
    if sal is null then raise exception 'Employee is not active or has no salary set'; end if;
    insert into public.payroll (company_id, employee_id, month, salary, allowances, deductions, net)
    values (c, i.e, m, sal, i.a, i.d, sal + i.a - i.d) returning id into pid;  -- unique per employee and month
    perform app.post(c, current_date, 'Payroll ' || to_char(m,'Mon YYYY'), 'payroll', pid, jsonb_build_array(
      jsonb_build_object('account', app.account(c,'6020'), 'debit', sal + i.a),
      jsonb_build_object('account', app.money_account(c,p_method), 'credit', sal + i.a - i.d),
      jsonb_build_object('account', app.account(c,'2200'), 'credit', i.d)));
  end loop;
end $$;

create function public.add_asset(p_request uuid, p_name text, p_date date, p_cost numeric, p_salvage numeric, p_life int, p_method text)
returns void language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('assets.manage'); v uuid;
begin
  perform app.lock_request(c, p_request);
  if exists (select 1 from public.fixed_assets where company_id = c and request_id = p_request) then return; end if;
  insert into public.fixed_assets (company_id, name, bought_on, cost, salvage, life_months, request_id)
  values (c, p_name, p_date, round(p_cost,2), round(coalesce(p_salvage,0),2), p_life, p_request) returning id into v;
  perform app.spend(c, p_date, 'Asset purchase: ' || p_name, '1500', round(p_cost,2), p_method, v);
end $$;

create function public.run_depreciation(p_month date)
returns int language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('assets.manage'); m date := date_trunc('month', p_month)::date; a public.fixed_assets; amt numeric; n int := 0;
begin
  if m > current_date then raise exception 'That month has not started'; end if;
  for a in select * from public.fixed_assets where company_id = c and date_trunc('month', bought_on) <= m
           and depreciated < cost - salvage order by id for update loop
    amt := least(round((a.cost - a.salvage) / a.life_months, 2), a.cost - a.salvage - a.depreciated);
    insert into public.depreciation_runs values (c, a.id, m, amt) on conflict do nothing;
    if found then
      update public.fixed_assets set depreciated = depreciated + amt where id = a.id;
      perform app.post(c, current_date, 'Depreciation ' || to_char(m,'Mon YYYY') || ': ' || a.name, 'depreciation', a.id, jsonb_build_array(
        jsonb_build_object('account', app.account(c,'6200'), 'debit', amt),
        jsonb_build_object('account', app.account(c,'1590'), 'credit', amt)));
      n := n + 1;
    end if;
  end loop;
  return n;
end $$;

create function public.reconcile(p_account uuid, p_date date, p_balance numeric, p_note text)
returns void language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('accounting.journal');
begin
  if not exists (select 1 from public.accounts where id = p_account and company_id = c and is_money) then
    raise exception 'Choose a cash, bank or Mobile Money account'; end if;
  insert into public.reconciliations (company_id, account_id, statement_date, statement_balance, book_balance, note, created_by)
  select c, p_account, p_date, p_balance, coalesce(sum(l.debit - l.credit),0), p_note, auth.uid()
  from public.journal_lines l join public.journal_entries e on e.id = l.entry_id
  where l.account_id = p_account and e.entry_date <= p_date;
end $$;

-- Keep at least the owner able to manage users.
create function app.protect_owner() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if old.permission = 'users.manage' and exists (select 1 from public.roles where id = old.role_id and name = 'Owner / Administrator') then
    raise exception 'The owner role must keep user management'; end if;
  return old;
end $$;
create trigger protect_owner before delete on public.role_permissions for each row execute function app.protect_owner();
create function app.protect_self() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if old.user_id = auth.uid() and (not new.active or new.role_id <> old.role_id) then
    raise exception 'You cannot deactivate yourself or change your own role'; end if;
  return new;
end $$;
create trigger protect_self before update on public.profiles for each row execute function app.protect_self();

-- Stock already on hand at go-live, valued at cost, against owner capital.
create function public.opening_stock(p_request uuid, p_warehouse uuid, p_product uuid, p_bags int, p_value numeric)
returns void language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('accounting.journal'); v numeric := round(p_value,2);
begin
  perform app.lock_request(c, p_request);
  if exists (select 1 from public.inventory_movements where company_id = c and source_id = p_request) then return; end if;
  if coalesce(p_bags,0) <= 0 or coalesce(v,0) <= 0 then raise exception 'Quantity and value must be positive'; end if;
  insert into public.product_costs values (c, p_product, v)
  on conflict (product_id) do update set stock_value = public.product_costs.stock_value + v;
  perform app.move_stock(c, p_warehouse, p_product, p_bags, 'opening', p_request);
  perform app.post(c, current_date, 'Opening stock', 'opening', p_request, jsonb_build_array(
    jsonb_build_object('account', app.account(c,'1220'), 'debit', v), jsonb_build_object('account', app.account(c,'3000'), 'credit', v)));
end $$;

create function public.opening_material(p_request uuid, p_material uuid, p_quantity numeric, p_value numeric)
returns void language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('accounting.journal'); v numeric := round(p_value,2);
begin
  perform app.lock_request(c, p_request);
  if exists (select 1 from public.journal_entries where company_id = c and source_id = p_request) then return; end if;
  if coalesce(p_quantity,0) <= 0 or coalesce(v,0) <= 0 then raise exception 'Quantity and value must be positive'; end if;
  update public.raw_materials set quantity = quantity + p_quantity where id = p_material and company_id = c;
  if not found then raise exception 'Material not found'; end if;
  insert into public.material_costs values (c, p_material, round(v / p_quantity, 6), v)
  on conflict (material_id) do update set stock_value = public.material_costs.stock_value + v,
    avg_cost = round((public.material_costs.stock_value + v) / (select quantity from public.raw_materials where id = p_material), 6);
  perform app.post(c, current_date, 'Opening materials', 'opening', p_request, jsonb_build_array(
    jsonb_build_object('account', app.account(c,'1200'), 'debit', v), jsonb_build_object('account', app.account(c,'3000'), 'credit', v)));
end $$;

-- security
do $$ declare r record; t text; begin
  for r in select * from (values
    ('employees', $q$app.can('payroll.manage') or app.can('delivery.view') or id = app.employee_id()$q$),
    ('employee_pay', $q$app.can('payroll.manage')$q$), ('payroll', $q$app.can('payroll.manage')$q$),
    ('machines', $q$app.can('production.view') or app.can('maintenance.manage')$q$),
    ('machine_maintenance', $q$app.can('production.view') or app.can('maintenance.manage')$q$),
    ('quality_tests', $q$app.can('production.view')$q$),
    ('vehicles', $q$app.can('delivery.view') or app.can('fleet.manage')$q$),
    ('vehicle_logs', $q$app.can('fleet.manage') or app.can('finance.view')$q$),
    ('purchase_orders', $q$app.can('purchasing.view')$q$), ('purchase_order_items', $q$app.can('purchasing.view')$q$),
    ('deliveries', $q$app.can('delivery.view') or driver_id = app.employee_id()$q$),
    ('delivery_items', $q$exists (select 1 from public.deliveries d where d.id = delivery_id)$q$),
    ('fixed_assets', $q$app.can('assets.manage') or app.can('finance.view')$q$),
    ('depreciation_runs', $q$app.can('assets.manage') or app.can('finance.view')$q$),
    ('reconciliations', $q$app.can('finance.view')$q$), ('payment_reversals', $q$app.can('sales.view')$q$)) v(t,cond)
  loop
    execute format('alter table public.%I enable row level security', r.t);
    execute format('revoke all on public.%I from anon, authenticated', r.t);
    execute format('grant select on public.%I to authenticated', r.t);
    execute format('create policy read on public.%I for select to authenticated using (company_id = app.company_id() and (%s))', r.t, r.cond);
  end loop;
  for r in select * from (values ('employees','payroll.manage'),('employee_pay','payroll.manage'),('machines','maintenance.manage'),
    ('quality_tests','production.approve'),('vehicles','fleet.manage')) v(t,p)
  loop
    execute format('grant insert, update on public.%I to authenticated', r.t);
    execute format('create policy add on public.%I for insert to authenticated with check (company_id = app.company_id() and app.can(%L))', r.t, r.p);
    execute format('create policy change on public.%I for update to authenticated using (company_id = app.company_id() and app.can(%L)) with check (company_id = app.company_id() and app.can(%L))', r.t, r.p, r.p);
  end loop;
  foreach t in array array['employees','employee_pay','vehicles','vehicle_logs','deliveries','payroll','fixed_assets','reconciliations','purchase_orders','quality_tests','machine_maintenance','payment_reversals'] loop
    execute format('create trigger audit after insert or update or delete on public.%I for each row execute function app.audit()', t);
  end loop;
  foreach t in array array['vehicle_logs','machine_maintenance','quality_tests','payroll','depreciation_runs','reconciliations','payment_reversals'] loop
    execute format('create trigger no_change before update or delete on public.%I for each row execute function app.forbid()', t);
  end loop;
  foreach t in array array['deliveries','delivery_items','purchase_orders','fixed_assets'] loop
    execute format('create trigger no_delete before delete on public.%I for each row execute function app.forbid()', t);
  end loop;
end $$;
