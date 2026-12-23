\set ON_ERROR_STOP 1
select id as a from companies where name='Test Water A' \gset
select id as wh from warehouses where company_id=:'a' and not is_transit limit 1 \gset
select id as prod from products where company_id=:'a' limit 1 \gset
select id as cust from customers where company_id=:'a' limit 1 \gset
select id as film from raw_materials where company_id=:'a' limit 1 \gset
select id as sup from suppliers where company_id=:'a' limit 1 \gset
delete from period_closes;
grant usage on schema t to authenticated; grant execute on all functions in schema t to authenticated;
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
update customers set credit_limit = 100000 where id=:'cust';
insert into employees (company_id, full_name, department) values (:'a','Kofi Driver','Distribution') returning id as emp \gset
insert into employee_pay values (:'a', :'emp', 1500);
insert into vehicles (company_id, registration, capacity_bags, driver_id) values (:'a','GR-1-26',100,:'emp') returning id as veh \gset
insert into machines (company_id,name) values (:'a','Sealer 1') returning id as mach \gset

select create_purchase_order(gen_random_uuid(), :'sup', format('[{"material_id":"%s","quantity":5,"amount":100}]', :'film')::jsonb) as po \gset
select receive_purchase_order(gen_random_uuid(), :'po', 'X');
select t.ok((select status from purchase_orders where id=:'po')='received', 'purchase order received');

select record_batch(gen_random_uuid(), jsonb_build_object('product_id',:'prod','warehouse_id',:'wh','bags_produced',50), format('[{"material_id":"%s","quantity":1}]',:'film')::jsonb) as b \gset
insert into quality_tests (company_id,batch_id,inspector,ph,result) values (:'a',:'b','QA',7.1,'pass');
select inspect_batch(:'b', true, 'ok');
select sum(bags) as before from inventory_balances b join warehouses w on w.id=b.warehouse_id where not is_transit \gset

select create_delivery(gen_random_uuid(), jsonb_build_object('customer_id',:'cust','warehouse_id',:'wh','destination','Madina','vehicle_id',:'veh','driver_id',:'emp'),
  format('[{"product_id":"%s","bags":40}]',:'prod')::jsonb) as dl \gset
select set_delivery_status(:'dl','loaded');
select t.ok((select sum(bags) from inventory_balances b join warehouses w on w.id=b.warehouse_id where is_transit)=40 and (select count(*) from sales where created_at > now()-interval '1 second' and receipt_no is null)=0, 'loading moves stock to transit, no sale yet');
select t.fails(format('select create_sale(gen_random_uuid(),null,(select id from warehouses where is_transit limit 1),%L,%L,0,6)','retail',format('[{"product_id":"%s","bags":1}]',:'prod')), 'through deliveries', 'transit stock cannot be sold at the till');
select set_delivery_status(:'dl','in_transit');
select complete_delivery(gen_random_uuid(), :'dl', format('[{"product_id":"%s","bags":30}]',:'prod')::jsonb, 20);
select t.ok((select status from deliveries where id=:'dl')='partially_delivered' and (select total from sales s join deliveries d on d.sale_id=s.id where d.id=:'dl')=150, 'only delivered bags are sold');
select t.fails(format('select inspect_return(%L,%L)', :'dl', format('[{"product_id":"%s","good":5,"damaged":0}]',:'prod')), 'must equal', 'returns must be fully accounted for');
select inspect_return(:'dl', format('[{"product_id":"%s","good":8,"damaged":2}]',:'prod')::jsonb);
select t.ok((select sum(bags) from inventory_balances b join warehouses w on w.id=b.warehouse_id where not is_transit) = :before - 32 and (select sum(bags) from inventory_balances b join warehouses w on w.id=b.warehouse_id where is_transit)=0, 'good returns restocked, damaged written off');

select sale_id as dsale from deliveries where id=:'dl' \gset
select receive_payment(gen_random_uuid(), :'dsale', 10, 'cash');
select id as pay from payments where sale_id=:'dsale' and not at_sale \gset
select reverse_payment(:'pay','bounced');
select t.ok((select paid from sales where id=:'dsale')=20, 'payment reversal restores the debt');
select t.fails(format('select reverse_payment(%L,%L)', :'pay','again'), 'duplicate', 'a payment is reversed only once');

select record_vehicle_cost(gen_random_uuid(), jsonb_build_object('vehicle_id',:'veh','delivery_id',:'dl','kind','fuel','done_on',current_date,'litres',20,'amount',300));
select record_maintenance(gen_random_uuid(), jsonb_build_object('machine_id',:'mach','done_on',current_date,'kind','service','cost',50,'next_due',current_date+7));
select run_payroll(current_date, format('[{"employee_id":"%s","allowances":100,"deductions":50}]',:'emp')::jsonb);
select t.ok((select net from payroll)=1550, 'payroll net pay');
select t.fails(format('select run_payroll(current_date,%L)', format('[{"employee_id":"%s"}]',:'emp')), 'duplicate', 'no double salary in a month');
select add_asset(gen_random_uuid(),'Sachet machine',current_date,12000,0,60,'bank');
select t.ok(run_depreciation(current_date)=1 and run_depreciation(current_date)=0, 'depreciation runs once per month');
select id as cash from accounts where company_id=:'a' and code='1000' \gset
select reconcile(:'cash', current_date, 0, 'test');

select opening_stock(gen_random_uuid(), :'wh', :'prod', 10, 30);
select opening_material(gen_random_uuid(), :'film', 2, 40);
select t.ok((select sum(balance) from trial_balance() where code='1200')=(select sum(stock_value) from material_costs), 'opening balances; raw material ledger matches stock value');
select t.ok((select sum(debit)=sum(credit) from journal_lines) and (select sum(stock_value) from product_costs)=(select sum(balance) from trial_balance() where code='1220'), 'books balance and match stock after all operations');
select count(report(n, date '2000-01-01', current_date)::text) as ran from unnest(array['daily_production','monthly_production','production_efficiency','material_consumption','inventory_valuation','stock_movements','daily_sales','customer_debts','customer_purchases','distributor_performance','deliveries','driver_performance','vehicle_expenses','payroll','expenses','profit_and_loss','balance_sheet','cash_flow','growth','production_vs_sales','delivery_cost_vs_revenue']) n \gset
select t.ok((select (x->>'amount')::numeric from json_array_elements(report('balance_sheet',date '2000-01-01',current_date)) x where x->>'line'='Total assets') = (select (x->>'amount')::numeric from json_array_elements(report('balance_sheet',date '2000-01-01',current_date)) x where x->>'line'='Total liabilities and equity'), 'all 21 reports run; balance sheet balances');
select t.ok(dashboard()->'Financial (all time)'->>'Net profit' is not null, 'owner dashboard');
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
select t.ok(dashboard()->>'Financial (all time)' is null and (select count(*) from employee_pay)=0 and (select count(*) from payroll)=0, 'attendant sees no finances or salaries');
select t.fails($$select report('profit_and_loss',current_date,current_date)$$, 'finance.view', 'attendant cannot run P&L');
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
select t.ok((select count(*) from deliveries)=0 and (select count(*) from vehicles)=0 and report('daily_sales',date '2000-01-01',current_date)::text='[]', 'company B isolated from new data');
