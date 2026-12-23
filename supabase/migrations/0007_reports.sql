-- AquaFlow 0007: reports, dashboard, file storage, final grants
create function public.report(p_name text, p_from date, p_to date) returns json
language plpgsql stable security definer set search_path = '' as $$
declare c uuid; q text; perm text; r json;
begin
  select v.perm, v.q into perm, q from (values
  ('daily_production','production.view', $q$select b.production_date as date, p.name as product, count(*) as batches, sum(bags_produced) as bags, sum(bags_rejected) as rejected_bags, sum(total_sachets) as sachets
     from public.production_batches b join public.products p on p.id=b.product_id where b.company_id=$1 and b.production_date between $2 and $3 group by 1,2 order by 1 desc,2$q$),
  ('monthly_production','production.view', $q$select to_char(production_date,'YYYY-MM') as month, sum(bags_produced) as bags, sum(bags_rejected) as rejected_bags, sum(total_sachets) as sachets
     from public.production_batches where company_id=$1 and production_date between $2 and $3 group by 1 order by 1$q$),
  ('production_efficiency','production.view', $q$select batch_no, production_date as date, machine, operator_name as operator, bags_produced as bags, bags_rejected as rejected,
     round(100.0*(bags_produced-bags_rejected)/bags_produced,1) as yield_percent, downtime_minutes, downtime_reason, status
     from public.production_batches where company_id=$1 and production_date between $2 and $3 order by production_date desc$q$),
  ('material_consumption','production.view', $q$select m.name as material, m.unit, sum(u.quantity) as used, count(distinct b.id) as batches
     from public.batch_materials u join public.production_batches b on b.id=u.batch_id join public.raw_materials m on m.id=u.material_id
     where u.company_id=$1 and b.production_date between $2 and $3 group by 1,2 order by 1$q$),
  ('inventory_valuation','finance.view', $q$select p.code, p.name as product, coalesce(sum(i.bags),0) as bags, coalesce(max(k.stock_value),0) as value,
     round(max(k.stock_value)/nullif(sum(i.bags),0),2) as cost_per_bag, p.wholesale_price, p.retail_price
     from public.products p left join public.inventory_balances i on i.product_id=p.id left join public.product_costs k on k.product_id=p.id
     where p.company_id=$1 and $2 <= $3 group by p.id order by p.name$q$),
  ('stock_movements','inventory.view', $q$select m.created_at::date as date, p.name as product, w.name as location, m.reason, m.bags, m.note
     from public.inventory_movements m join public.products p on p.id=m.product_id join public.warehouses w on w.id=m.warehouse_id
     where m.company_id=$1 and m.created_at::date between $2 and $3 order by m.id desc$q$),
  ('daily_sales','sales.view', $q$select created_at::date as date, count(*) as sales, sum(subtotal-discount) as revenue, sum(tax) as tax, sum(total) as total, sum(paid) as paid_to_date, sum(total-paid) as still_owed
     from public.sales where company_id=$1 and status='completed' and created_at::date between $2 and $3 group by 1 order by 1 desc$q$),
  ('customer_debts','sales.view', $q$select u.name as customer, u.phone, u.credit_limit, sum(s.total-s.paid) as owed, min(s.created_at)::date as oldest_unpaid
     from public.sales s join public.customers u on u.id=s.customer_id where s.company_id=$1 and s.status='completed' and s.total>s.paid and s.created_at::date <= $3 and $2 <= $3
     group by u.id order by owed desc$q$),
  ('customer_purchases','sales.view', $q$select u.name as customer, u.category, count(*) as sales, sum(s.total) as total, sum(s.total-s.paid) as owed
     from public.sales s join public.customers u on u.id=s.customer_id where s.company_id=$1 and s.status='completed' and s.created_at::date between $2 and $3 group by u.id order by total desc$q$),
  ('distributor_performance','sales.view', $q$select u.name as distributor, count(distinct s.id) as sales, sum(i.bags) as bags, sum(i.bags*i.unit_price) as gross_value
     from public.sales s join public.customers u on u.id=s.customer_id and u.category='distributor' join public.sale_items i on i.sale_id=s.id
     where s.company_id=$1 and s.status='completed' and s.created_at::date between $2 and $3 group by u.id order by bags desc$q$),
  ('deliveries','delivery.view', $q$select d.number, d.created_at::date as date, u.name as customer, d.destination, d.status, sum(i.bags) as ordered, sum(i.delivered) as delivered, sum(i.returned) as returned, sum(i.damaged) as damaged
     from public.deliveries d join public.customers u on u.id=d.customer_id join public.delivery_items i on i.delivery_id=d.id
     where d.company_id=$1 and d.created_at::date between $2 and $3 group by d.id,u.name order by d.created_at desc$q$),
  ('driver_performance','delivery.view', $q$select e.full_name as driver, count(distinct d.id) as trips, sum(i.bags) as loaded, sum(i.delivered) as delivered, round(100.0*sum(i.delivered)/nullif(sum(i.bags),0),1) as delivered_percent
     from public.deliveries d join public.employees e on e.id=d.driver_id join public.delivery_items i on i.delivery_id=d.id
     where d.company_id=$1 and d.status in ('delivered','partially_delivered','returned') and d.completed_at::date between $2 and $3 group by e.id order by delivered desc$q$),
  ('vehicle_expenses','fleet.manage', $q$select v.registration, sum(l.amount) filter (where l.kind='fuel') as fuel, sum(l.litres) as litres, sum(l.amount) filter (where l.kind in ('maintenance','repair')) as upkeep,
     sum(l.amount) as total, max(l.odometer_km) - min(l.odometer_km) as km from public.vehicle_logs l join public.vehicles v on v.id=l.vehicle_id
     where l.company_id=$1 and l.done_on between $2 and $3 group by v.id order by total desc$q$),
  ('payroll','payroll.manage', $q$select to_char(p.month,'YYYY-MM') as month, e.full_name as employee, e.department, p.salary, p.allowances, p.deductions, p.net
     from public.payroll p join public.employees e on e.id=p.employee_id where p.company_id=$1 and p.month between date_trunc('month',$2::timestamp)::date and $3 order by 1 desc,2$q$),
  ('expenses','finance.view', $q$select x.expense_date as date, x.title, a.name as category, x.amount, x.method, x.recipient, x.status
     from public.expenses x join public.accounts a on a.id=x.account_id where x.company_id=$1 and x.expense_date between $2 and $3 order by 1 desc$q$),
  ('profit_and_loss','finance.view', $q$with t as (select a.code,a.name,a.type, sum(case when a.type='income' then l.credit-l.debit else l.debit-l.credit end) as v
       from public.journal_lines l join public.journal_entries e on e.id=l.entry_id join public.accounts a on a.id=l.account_id
       where l.company_id=$1 and e.entry_date between $2 and $3 and a.type in ('income','expense') group by a.id)
     select line, amount from (
       select 1 o, code, name as line, v as amount from t where type='income'
       union all select 2,'','Total revenue', coalesce(sum(v),0) from t where type='income'
       union all select 3,code,name,v from t where code='5000'
       union all select 4,'','Gross profit', coalesce(sum(case when type='income' then v when code='5000' then -v else 0 end),0) from t
       union all select 5,code,name,v from t where type='expense' and code<>'5000'
       union all select 6,'','Net profit', coalesce(sum(case when type='income' then v else -v end),0) from t) z order by o, code$q$),
  ('balance_sheet','finance.view', $q$with t as (select a.code,a.name,a.type, coalesce(sum(l.debit-l.credit) filter (where e.entry_date <= $3),0) as d
       from public.accounts a left join public.journal_lines l on l.account_id=a.id left join public.journal_entries e on e.id=l.entry_id
       where a.company_id=$1 and $2 <= $3 group by a.id)
     select section, line, amount from (
       select 1 o, code, 'Assets' as section, name as line, d as amount from t where type='asset' and d<>0
       union all select 2,'','Assets','Total assets', coalesce(sum(d),0) from t where type='asset'
       union all select 3,code,'Liabilities',name,-d from t where type='liability' and d<>0
       union all select 4,code,'Equity',name,-d from t where type='equity' and d<>0
       union all select 5,'','Equity','Profit to date', coalesce(-sum(d),0) from t where type in ('income','expense')
       union all select 6,'','','Total liabilities and equity', coalesce(-sum(d),0) from t where type<>'asset') z order by o, code$q$),
  ('cash_flow','finance.view', $q$with m as (select e.entry_date, e.source_type, l.debit-l.credit as v from public.journal_lines l
       join public.journal_entries e on e.id=l.entry_id join public.accounts a on a.id=l.account_id where l.company_id=$1 and a.is_money)
     select line, amount from (
       select 1 o, 'Opening balance' as line, coalesce(sum(v),0) as amount from m where entry_date < $2
       union all select 2, initcap(replace(source_type,'_',' ')), sum(v) from m where entry_date between $2 and $3 group by source_type
       union all select 3, 'Closing balance', coalesce(sum(v),0) from m where entry_date <= $3) z order by o, line$q$),
  ('growth','finance.view', $q$select to_char(e.entry_date,'YYYY-MM') as month,
       coalesce(sum(l.credit-l.debit) filter (where a.type='income'),0) as revenue,
       coalesce(sum(l.debit-l.credit) filter (where a.type='expense'),0) as expenses,
       coalesce(sum(l.credit-l.debit) filter (where a.type in ('income','expense')),0) as profit
     from public.journal_lines l join public.journal_entries e on e.id=l.entry_id join public.accounts a on a.id=l.account_id
     where l.company_id=$1 and e.entry_date between $2 and $3 group by 1 order by 1$q$),
  ('production_vs_sales','inventory.view', $q$select to_char(created_at,'YYYY-MM') as month, coalesce(sum(bags) filter (where reason='production'),0) as produced,
     coalesce(-sum(bags) filter (where reason in ('sale','sale_void')),0) as sold from public.inventory_movements
     where company_id=$1 and created_at::date between $2 and $3 group by 1 order by 1$q$),
  ('delivery_cost_vs_revenue','finance.view', $q$select month, sum(revenue) as revenue, sum(cost) as cost from (
       select to_char(s.created_at,'YYYY-MM') as month, s.total - s.tax as revenue, 0::numeric as cost from public.deliveries d join public.sales s on s.id=d.sale_id and s.status='completed' where d.company_id=$1 and s.created_at::date between $2 and $3
       union all select to_char(done_on,'YYYY-MM'), 0, amount from public.vehicle_logs where company_id=$1 and done_on between $2 and $3) z group by 1 order by 1$q$)
  ) v(name, perm, q) where v.name = p_name;
  if q is null then raise exception 'Unknown report'; end if;
  c := app.require(perm);
  execute format('select coalesce(json_agg(t), ''[]''::json) from (%s) t', q) into r using c, p_from, p_to;
  return r;
end $$;

-- Each section is present only if the caller may see it.
create function public.dashboard() returns json language plpgsql stable security definer set search_path = '' as $$
declare c uuid := app.company_id(); v_f json; v_p json; v_i json; v_d json; v_a json; v_n json; m date := date_trunc('month', current_date);
begin
  if c is null then raise exception 'No company access' using errcode = '42501'; end if;
  if app.can('finance.view') then
    with t as (select a.code, a.type, a.is_money, coalesce(sum(l.debit-l.credit),0) as d from public.accounts a
               left join public.journal_lines l on l.account_id = a.id where a.company_id = c group by a.id)
    select json_build_object(
      'Sales revenue', coalesce(-sum(d) filter (where code='4000'),0),
      'Money collected', (select coalesce(sum(p.amount),0) from public.payments p where p.company_id=c and not exists (select 1 from public.payment_reversals r where r.payment_id=p.id)
                          and exists (select 1 from public.sales s where s.id=p.sale_id and s.status='completed')),
      'Customer debts', coalesce(sum(d) filter (where code='1100'),0),
      'Owed to suppliers', coalesce(-sum(d) filter (where code='2000'),0),
      'Total expenses', coalesce(sum(d) filter (where type='expense' and code<>'5000'),0),
      'Production costs', (select coalesce(sum(material_cost+other_cost),0) from public.batch_costs where company_id=c),
      'Gross profit', coalesce(-sum(d) filter (where type='income' or code='5000'),0),
      'Net profit', coalesce(-sum(d) filter (where type in ('income','expense')),0),
      'Cash and bank', coalesce(sum(d) filter (where is_money),0)) into v_f from t;
  end if;
  if app.can('production.view') then
    select json_build_object(
      'Bags today', coalesce(sum(bags_produced) filter (where production_date=current_date),0),
      'Bags this month', coalesce(sum(bags_produced),0), 'Sachets this month', coalesce(sum(total_sachets),0),
      'Rejected bags', coalesce(sum(bags_rejected),0),
      'Efficiency %', round(100.0*sum(bags_produced-bags_rejected)/nullif(sum(bags_produced),0),1),
      'Downtime (min)', coalesce(sum(downtime_minutes),0)) into v_p
    from public.production_batches where company_id=c and production_date >= m;
  end if;
  if app.can('inventory.view') then
    select json_build_object(
      'Bags available', coalesce((select sum(b.bags) from public.inventory_balances b join public.warehouses w on w.id=b.warehouse_id and not w.is_transit where b.company_id=c),0),
      'Bags in transit', coalesce((select sum(b.bags) from public.inventory_balances b join public.warehouses w on w.id=b.warehouse_id and w.is_transit where b.company_id=c),0),
      'Damaged this month', coalesce(-sum(bags) filter (where reason='damage'),0),
      'Dispatched this month', coalesce(sum(bags) filter (where reason='dispatch' and bags>0),0),
      'Returned this month', coalesce(sum(bags) filter (where reason='return' and bags>0),0)) into v_i
    from public.inventory_movements where company_id=c and created_at >= m;
  end if;
  if app.can('delivery.view') then
    select json_build_object(
      'Deliveries today', count(*) filter (where created_at::date=current_date),
      'Pending', count(*) filter (where status in ('pending','assigned','loaded','in_transit')),
      'Completed this month', count(*) filter (where status in ('delivered','partially_delivered') and completed_at >= m),
      'Bags delivered this month', coalesce((select sum(i.delivered) from public.delivery_items i join public.deliveries x on x.id=i.delivery_id where i.company_id=c and x.completed_at>=m),0),
      'Delivery expenses this month', coalesce((select sum(amount) from public.vehicle_logs where company_id=c and done_on>=m),0)) into v_d
    from public.deliveries where company_id=c;
  end if;
  select json_agg(z.msg) into v_n from (
    select 'Low stock: ' || p.name as msg from public.products p where p.company_id=c and p.active and app.can('inventory.view')
      and coalesce((select sum(b.bags) from public.inventory_balances b join public.warehouses w on w.id=b.warehouse_id and not w.is_transit where b.product_id=p.id),0) < p.min_stock
    union all select 'Reorder material: ' || name from public.raw_materials where company_id=c and quantity <= reorder_level and app.can('production.view')
    union all select registration || ': insurance expires ' || insurance_expiry from public.vehicles where company_id=c and insurance_expiry <= current_date+30 and status<>'retired' and app.can('fleet.manage')
    union all select registration || ': roadworthy expires ' || roadworthy_expiry from public.vehicles where company_id=c and roadworthy_expiry <= current_date+30 and status<>'retired' and app.can('fleet.manage')
    union all select 'Service due: ' || x.name || ' on ' || mm.next_due from (select distinct on (machine_id) * from public.machine_maintenance where company_id=c order by machine_id, done_on desc) mm
      join public.machines x on x.id=mm.machine_id where mm.next_due <= current_date+14 and app.can('maintenance.manage')
    union all select count(*) || ' expense(s) awaiting approval' from public.expenses where company_id=c and status='pending' and app.can('expenses.approve') having count(*)>0
    union all select count(*) || ' batch(es) awaiting inspection' from public.production_batches where company_id=c and status='pending' and app.can('production.approve') having count(*)>0
    union all select count(*) || ' delivery return(s) awaiting inspection' from public.deliveries where company_id=c and status in ('partially_delivered','returned') and not returns_inspected and app.can('inventory.adjust') having count(*)>0
  ) z;
  if app.can('audit.view') then
    select json_agg(z) into v_a from (select created_at, action, table_name from public.audit_logs where company_id=c order by id desc limit 10) z;
  end if;
  return json_build_object('Financial (all time)', v_f, 'Production (this month)', v_p, 'Inventory', v_i, 'Distribution', v_d, 'alerts', v_n, 'activity', v_a);
end $$;

-- Logo (public bucket) and expense receipts (private), one folder per company.
do $$ begin
  if to_regclass('storage.buckets') is null then return; end if;
  insert into storage.buckets (id, name, public) values ('logos','logos',true), ('receipts','receipts',false) on conflict do nothing;
  execute $p$create policy logo_add on storage.objects for insert to authenticated with check (bucket_id='logos' and (storage.foldername(name))[1] = app.company_id()::text and app.can('settings.manage'))$p$;
  execute $p$create policy receipt_add on storage.objects for insert to authenticated with check (bucket_id='receipts' and (storage.foldername(name))[1] = app.company_id()::text and app.can('expenses.create'))$p$;
  execute $p$create policy receipt_read on storage.objects for select to authenticated using (bucket_id='receipts' and (storage.foldername(name))[1] = app.company_id()::text and (app.can('finance.view') or app.can('expenses.approve') or owner = auth.uid()))$p$;
end $$;

-- Final grants: nothing is callable unless listed here.
revoke execute on all functions in schema public from public, anon, authenticated;
revoke execute on all functions in schema app from public, anon, authenticated;
grant execute on function app.company_id(), app.can(text), app.employee_id() to authenticated;
do $$ declare f record; begin
  for f in select oid::regprocedure s from pg_proc where pronamespace = 'public'::regnamespace and prosecdef loop
    execute format('grant execute on function %s to authenticated', f.s);
  end loop;
end $$;
