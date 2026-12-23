-- AquaFlow 0004: the operations the app calls (supabase.rpc)

-- p_items: [{"material_id": uuid, "quantity": n, "amount": total_line_cost}]
create function public.receive_goods(p_request uuid, p_supplier uuid, p_invoice text, p_items jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('purchasing.receive'); v uuid; i record; t numeric := 0;
begin
  perform app.lock_request(c, p_request);
  select id into v from public.goods_receipts where company_id = c and request_id = p_request;
  if v is not null then return v; end if;
  select sum(round((x->>'amount')::numeric,2)) into t from jsonb_array_elements(p_items) x;
  if t is null then raise exception 'At least one item is required'; end if;
  insert into public.goods_receipts (company_id, number, supplier_id, supplier_invoice, total, request_id, created_by)
  values (c, app.next_no(c,'grn','GRN'), p_supplier, p_invoice, t, p_request, auth.uid()) returning id into v;
  for i in select (x->>'material_id')::uuid m, (x->>'quantity')::numeric q, round((x->>'amount')::numeric,2) a
           from jsonb_array_elements(p_items) x order by 1 loop
    insert into public.goods_receipt_items values (c, v, i.m, i.q, i.a);
    update public.raw_materials set quantity = quantity + i.q where id = i.m and company_id = c;
    insert into public.material_costs values (c, i.m, round(i.a / i.q, 6), i.a)
    on conflict (material_id) do update set stock_value = public.material_costs.stock_value + i.a,
      avg_cost = round((public.material_costs.stock_value + i.a)
                 / (select quantity from public.raw_materials where id = i.m), 6);
  end loop;
  perform app.post(c, current_date, 'Goods received', 'goods_receipt', v, jsonb_build_array(
    jsonb_build_object('account', app.account(c,'1200'), 'debit', t),
    jsonb_build_object('account', app.account(c,'2000'), 'credit', t)));
  return v;
end $$;

create function public.pay_supplier(p_request uuid, p_receipt uuid, p_amount numeric, p_method text)
returns void language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('finance.pay');
begin
  perform app.lock_request(c, p_request);
  if exists (select 1 from public.journal_entries where company_id = c and source_id = p_request) then return; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Amount must be positive'; end if;
  update public.goods_receipts set paid = paid + round(p_amount,2)
    where id = p_receipt and company_id = c and paid + round(p_amount,2) <= total;
  if not found then raise exception 'Payment exceeds the balance owed, or receipt not found'; end if;
  perform app.post(c, current_date, 'Supplier payment', 'supplier_payment', p_request, jsonb_build_array(
    jsonb_build_object('account', app.account(c,'2000'), 'debit', round(p_amount,2)),
    jsonb_build_object('account', app.money_account(c,p_method), 'credit', round(p_amount,2))));
end $$;

-- p: batch fields; p_materials: [{"material_id": uuid, "quantity": n}] actually consumed
create function public.record_batch(p_request uuid, p jsonb, p_materials jsonb, p_other_cost numeric default 0, p_method text default 'cash')
returns uuid language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('production.record'); v uuid; i record; per int; mc numeric := 0; val numeric;
        other numeric := round(coalesce(p_other_cost,0),2); q numeric; sv numeric;
begin
  perform app.lock_request(c, p_request);
  select id into v from public.production_batches where company_id = c and request_id = p_request;
  if v is not null then return v; end if;
  if other < 0 then raise exception 'Production expenses cannot be negative'; end if;
  select sachets_per_bag into per from public.products where id = (p->>'product_id')::uuid and company_id = c and active;
  if per is null then raise exception 'Product not found or inactive'; end if;
  insert into public.production_batches (company_id, batch_no, product_id, warehouse_id, production_date,
    bags_produced, bags_rejected, sachets_rejected, sachets_per_bag, started_at, ended_at, downtime_minutes,
    downtime_reason, machine, operator_name, supervisor_name, notes, request_id, created_by)
  values (c, app.next_no(c,'batch','B'), (p->>'product_id')::uuid, (p->>'warehouse_id')::uuid,
    coalesce((p->>'production_date')::date, current_date), (p->>'bags_produced')::int,
    coalesce((p->>'bags_rejected')::int,0), coalesce((p->>'sachets_rejected')::int,0), per,
    (p->>'started_at')::timestamptz, (p->>'ended_at')::timestamptz, coalesce((p->>'downtime_minutes')::int,0),
    p->>'downtime_reason', p->>'machine', p->>'operator_name', p->>'supervisor_name', p->>'notes',
    p_request, auth.uid()) returning id into v;
  for i in select (x->>'material_id')::uuid m, (x->>'quantity')::numeric n
           from jsonb_array_elements(p_materials) x order by 1 loop
    select quantity into q from public.raw_materials where id = i.m and company_id = c for update;
    if q is null or q < i.n then raise exception 'Insufficient raw material'; end if;
    select stock_value into sv from public.material_costs where material_id = i.m for update;
    val := case when q = i.n then coalesce(sv,0) else round(coalesce(sv,0) * i.n / q, 2) end;
    update public.raw_materials set quantity = quantity - i.n where id = i.m;
    update public.material_costs set stock_value = stock_value - val where material_id = i.m;
    insert into public.batch_materials values (c, v, i.m, i.n);
    mc := mc + val;
  end loop;
  insert into public.batch_costs values (c, v, mc, other);
  -- consumed materials and direct costs sit in work in progress until inspection
  perform app.post(c, current_date, 'Production input', 'batch', v, jsonb_build_array(
    jsonb_build_object('account', app.account(c,'1210'), 'debit', mc + other),
    jsonb_build_object('account', app.account(c,'1200'), 'credit', mc),
    jsonb_build_object('account', app.money_account(c,p_method), 'credit', other)));
  return v;
end $$;

create function public.inspect_batch(p_batch uuid, p_approve boolean, p_remarks text)
returns void language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('production.approve'); b public.production_batches; cost numeric; good int;
begin
  if p_approve is null then raise exception 'Approve or reject'; end if;
  select * into b from public.production_batches where id = p_batch and company_id = c for update;
  if b.id is null then raise exception 'Batch not found'; end if;
  if b.status <> 'pending' then raise exception 'Batch already %', b.status; end if;
  update public.production_batches set status = case when p_approve then 'approved' else 'rejected' end,
    inspected_by = auth.uid(), inspected_at = now(), inspection_remarks = p_remarks where id = b.id;
  select material_cost + other_cost into cost from public.batch_costs where batch_id = b.id;
  good := b.bags_produced - b.bags_rejected;
  if p_approve and good > 0 then
    insert into public.product_costs values (c, b.product_id, cost)
    on conflict (product_id) do update set stock_value = public.product_costs.stock_value + cost;
    perform app.move_stock(c, b.warehouse_id, b.product_id, good, 'production', b.id);
  end if;
  perform app.post(c, current_date, 'Inspection of ' || b.batch_no, 'batch', b.id, jsonb_build_array(
    jsonb_build_object('account', app.account(c, case when p_approve and good > 0 then '1220' else '5100' end), 'debit', cost),
    jsonb_build_object('account', app.account(c,'1210'), 'credit', cost)));
end $$;

-- p_items: [{"product_id": uuid, "bags": n}]. Prices come from the database, never from the browser.
-- Tax is added on top of listed prices at the company's configured rate.
create function public.create_sale(p_request uuid, p_customer uuid, p_warehouse uuid, p_price_type text,
  p_items jsonb, p_discount numeric default 0, p_paid numeric default 0, p_method text default 'cash', p_reference text default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('sales.create'); v uuid; i record; price numeric; sub numeric := 0; tx numeric; tot numeric;
        d numeric := round(coalesce(p_discount,0),2); paid numeric := round(coalesce(p_paid,0),2);
        cust public.customers; owed numeric; cost numeric; cogs numeric := 0;
begin
  perform app.lock_request(c, p_request);
  select id into v from public.sales where company_id = c and request_id = p_request;
  if v is not null then return v; end if;
  if d < 0 or paid < 0 then raise exception 'Amounts cannot be negative'; end if;
  if d > 0 and not app.can('sales.discount') then raise exception 'Permission denied: sales.discount' using errcode = '42501'; end if;
  if p_customer is not null then
    select * into cust from public.customers where id = p_customer and company_id = c for update;
    if cust.id is null or not cust.active then raise exception 'Customer not found or inactive'; end if;
  end if;
  if p_items is null or jsonb_array_length(p_items) = 0 then raise exception 'At least one item is required'; end if;
  v := gen_random_uuid();
  create temp table if not exists _cart (product_id uuid, bags int, price numeric) on commit drop;
  delete from pg_temp._cart where true;
  for i in select (x->>'product_id')::uuid p, sum((x->>'bags')::int)::int n, bool_or(coalesce((x->>'bags')::int,0) <= 0) bad
           from jsonb_array_elements(p_items) x group by 1 order by 1 loop
    if i.bad then raise exception 'Bags must be positive'; end if;
    select coalesce((select cp.price from public.customer_prices cp where cp.customer_id = p_customer and cp.product_id = pr.id),
                    case p_price_type when 'retail' then pr.retail_price else pr.wholesale_price end)
      into price from public.products pr where pr.id = i.p and pr.company_id = c and pr.active;
    if price is null then raise exception 'Product not found or inactive'; end if;
    insert into pg_temp._cart values (i.p, i.n, price);
    sub := sub + price * i.n;
  end loop;
  if d > sub then raise exception 'Discount exceeds subtotal'; end if;
  select round((sub - d) * tax_rate / 100, 2) into tx from public.companies where id = c;
  tot := sub - d + tx;
  if paid > tot then raise exception 'Payment exceeds the total; give change instead'; end if;
  if paid < tot then
    if p_customer is null then raise exception 'Walk-in sales must be paid in full'; end if;
    select coalesce(sum(total - public.sales.paid),0) into owed from public.sales
      where company_id = c and customer_id = p_customer and status = 'completed';
    if owed + tot - paid > cust.credit_limit then raise exception 'Credit limit exceeded'; end if;
  end if;
  insert into public.sales (id, company_id, receipt_no, customer_id, warehouse_id, price_type, subtotal, discount, tax, total, paid, request_id, created_by)
  values (v, c, app.next_no(c,'sale','R'), p_customer, p_warehouse, p_price_type, sub, d, tx, tot, paid, p_request, auth.uid());
  for i in select * from pg_temp._cart order by product_id loop
    insert into public.sale_items values (c, v, i.product_id, i.bags, i.price);
    cost := app.cost_out(c, i.product_id, i.bags);
    perform app.move_stock(c, p_warehouse, i.product_id, -i.bags, 'sale', v);
    insert into public.sale_costs values (c, v, i.product_id, cost);
    cogs := cogs + cost;
  end loop;
  if paid > 0 then
    insert into public.payments (company_id, sale_id, amount, method, reference, at_sale, request_id, created_by)
    values (c, v, paid, p_method, p_reference, true, p_request, auth.uid());
  end if;
  perform app.post(c, current_date, 'Sale', 'sale', v, jsonb_build_array(
    jsonb_build_object('account', case when paid > 0 then app.money_account(c,p_method) else app.account(c,'1000') end, 'debit', paid),
    jsonb_build_object('account', app.account(c,'1100'), 'debit', tot - paid),
    jsonb_build_object('account', app.account(c,'4000'), 'credit', sub - d),
    jsonb_build_object('account', app.account(c,'2100'), 'credit', tx),
    jsonb_build_object('account', app.account(c,'5000'), 'debit', cogs),
    jsonb_build_object('account', app.account(c,'1220'), 'credit', cogs)));
  return v;
end $$;

create function public.receive_payment(p_request uuid, p_sale uuid, p_amount numeric, p_method text, p_reference text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('sales.receive_payment'); a numeric := round(p_amount,2); pid uuid;
begin
  perform app.lock_request(c, p_request);
  if exists (select 1 from public.payments where company_id = c and request_id = p_request) then return; end if;
  if a is null or a <= 0 then raise exception 'Amount must be positive'; end if;
  update public.sales set paid = paid + a where id = p_sale and company_id = c and status = 'completed' and paid + a <= total;
  if not found then raise exception 'Payment exceeds the balance, or invoice not found'; end if;
  insert into public.payments (company_id, sale_id, amount, method, reference, request_id, created_by)
  values (c, p_sale, a, p_method, p_reference, p_request, auth.uid()) returning id into pid;
  perform app.post(c, current_date, 'Customer payment', 'payment', pid, jsonb_build_array(
    jsonb_build_object('account', app.money_account(c,p_method), 'debit', a),
    jsonb_build_object('account', app.account(c,'1100'), 'credit', a)));
end $$;

-- Sales are never deleted: voiding restores stock and posts reversing entries.
create function public.void_sale(p_sale uuid, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('sales.void'); s public.sales; i record;
begin
  if coalesce(trim(p_reason),'') = '' then raise exception 'A reason is required'; end if;
  select * into s from public.sales where id = p_sale and company_id = c for update;
  if s.id is null or s.status <> 'completed' then raise exception 'Sale not found or already void'; end if;
  if exists (select 1 from public.payments where sale_id = s.id and not at_sale) then
    raise exception 'This invoice has later payments; settle them with the accountant before voiding';
  end if;
  update public.sales set status = 'void', void_reason = p_reason where id = s.id;
  for i in select it.product_id, it.bags, sc.cost from public.sale_items it
             join public.sale_costs sc using (sale_id, product_id) where it.sale_id = s.id order by 1 loop
    update public.product_costs set stock_value = stock_value + i.cost where product_id = i.product_id;
    perform app.move_stock(c, s.warehouse_id, i.product_id, i.bags, 'sale_void', s.id, p_reason);
  end loop;
  perform app.reverse_source(c, s.id, p_reason);
end $$;

-- Damage (negative) or physical stocktake correction (either sign).
create function public.adjust_stock(p_request uuid, p_warehouse uuid, p_product uuid, p_bags int, p_reason text, p_note text)
returns void language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('inventory.adjust'); v numeric; q bigint;
begin
  perform app.lock_request(c, p_request);
  if exists (select 1 from public.inventory_movements where company_id = c and source_id = p_request) then return; end if;
  if p_reason not in ('damage','stocktake') or (p_reason = 'damage' and p_bags >= 0) or coalesce(p_bags,0) = 0 then
    raise exception 'Invalid adjustment';
  end if;
  if coalesce(trim(p_note),'') = '' then raise exception 'A note is required'; end if;
  if p_bags < 0 then
    v := app.cost_out(c, p_product, -p_bags);
  else
    select stock_value into v from public.product_costs where product_id = p_product and company_id = c for update;
    select sum(bags) into q from public.inventory_balances where product_id = p_product and company_id = c;
    if coalesce(q,0) = 0 then raise exception 'No unit cost available; record this through production'; end if;
    v := round(v * p_bags / q, 2);
    update public.product_costs set stock_value = stock_value + v where product_id = p_product;
  end if;
  perform app.move_stock(c, p_warehouse, p_product, p_bags, p_reason, p_request, p_note);
  perform app.post(c, current_date, 'Stock adjustment: ' || p_note, 'adjustment', p_request, jsonb_build_array(
    jsonb_build_object('account', app.account(c, case when p_bags < 0 then '5100' else '1220' end), 'debit', v),
    jsonb_build_object('account', app.account(c, case when p_bags < 0 then '1220' else '5100' end), 'credit', v)));
end $$;

create function app.post_expense(e public.expenses) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform app.post(e.company_id, e.expense_date, 'Expense: ' || e.title, 'expense', e.id, jsonb_build_array(
    jsonb_build_object('account', e.account_id, 'debit', e.amount),
    jsonb_build_object('account', app.money_account(e.company_id, e.method), 'credit', e.amount)));
end $$;

create function public.submit_expense(p_request uuid, p_title text, p_account uuid, p_amount numeric, p_date date,
  p_method text, p_recipient text default null, p_description text default null, p_receipt_path text default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('expenses.create'); e public.expenses; lim numeric;
begin
  perform app.lock_request(c, p_request);
  select * into e from public.expenses where company_id = c and request_id = p_request;
  if e.id is not null then return e.id; end if;
  if not exists (select 1 from public.accounts where id = p_account and company_id = c and type = 'expense') then
    raise exception 'Choose an expense category';
  end if;
  select expense_approval_threshold into lim from public.companies where id = c;
  insert into public.expenses (company_id, title, account_id, amount, expense_date, method, recipient, description, receipt_path, status, request_id, created_by)
  values (c, p_title, p_account, round(p_amount,2), p_date, p_method, p_recipient, p_description, p_receipt_path,
          case when round(p_amount,2) >= lim then 'pending' else 'posted' end, p_request, auth.uid()) returning * into e;
  if e.status = 'posted' then perform app.post_expense(e); end if;
  return e.id;
end $$;

create function public.decide_expense(p_expense uuid, p_approve boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('expenses.approve'); e public.expenses;
begin
  if p_approve is null then raise exception 'Approve or reject'; end if;
  select * into e from public.expenses where id = p_expense and company_id = c for update;
  if e.id is null or e.status <> 'pending' then raise exception 'No pending expense found'; end if;
  if e.created_by = auth.uid() then raise exception 'You cannot approve your own expense'; end if;
  update public.expenses set status = case when p_approve then 'posted' else 'rejected' end, approved_by = auth.uid()
    where id = e.id returning * into e;
  if p_approve then perform app.post_expense(e); end if;
end $$;

-- Manual journals: opening balances, capital, transfers, depreciation, corrections.
create function public.post_journal(p_request uuid, p_date date, p_memo text, p_lines jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('accounting.journal'); v uuid;
begin
  perform app.lock_request(c, p_request);
  select id into v from public.journal_entries where company_id = c and source_id = p_request;
  if v is not null then return v; end if;
  -- stock control accounts move only through stock operations, so ledger and stock stay in step
  if exists (select 1 from jsonb_array_elements(p_lines) l join public.accounts a on a.id = (l->>'account')::uuid
             where a.code in ('1100','1200','1210','1220','2000')) then
    raise exception 'Control accounts cannot be journalled manually';
  end if;
  return app.post(c, p_date, p_memo, 'manual', p_request, p_lines);
end $$;

create function public.close_period(p_through date)
returns void language plpgsql security definer set search_path = '' as $$
declare c uuid := app.require('accounting.close');
begin
  perform pg_advisory_xact_lock(hashtextextended('period' || c::text, 0));
  if p_through is null or p_through >= current_date then raise exception 'Only past dates can be closed'; end if;
  insert into public.period_closes values (c, p_through, auth.uid())
  on conflict (company_id) do update set closed_through = excluded.closed_through, closed_by = excluded.closed_by
  where excluded.closed_through > public.period_closes.closed_through;
  if not found then raise exception 'That period is already closed'; end if;
end $$;

-- Reports
create function public.trial_balance(p_from date default '-infinity', p_to date default 'infinity')
returns table (code text, name text, type text, debit numeric, credit numeric, balance numeric)
language sql stable security definer set search_path = '' as $$
  select a.code, a.name, a.type, coalesce(sum(l.debit),0), coalesce(sum(l.credit),0),
         coalesce(sum(l.debit - l.credit),0)
  from public.accounts a
  left join (public.journal_lines l join public.journal_entries e on e.id = l.entry_id and e.entry_date between p_from and p_to)
    on l.account_id = a.id
  where a.company_id = app.require('finance.view')
  group by a.id order by a.code $$;
