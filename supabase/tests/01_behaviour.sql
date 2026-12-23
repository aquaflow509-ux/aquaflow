\set ON_ERROR_STOP 1
create schema t;
create function t.ok(cond boolean, label text) returns void language plpgsql as $$
begin if cond is not true then raise exception 'FAIL: %', label; end if; raise notice 'PASS: %', label; end $$;
create function t.fails(q text, expect text, label text) returns void language plpgsql as $$
begin
  begin execute q; exception when others then
    if sqlerrm ilike '%'||expect||'%' then raise notice 'PASS: %', label; return; end if;
    raise exception 'FAIL: % (wrong error: %)', label, sqlerrm;
  end;
  raise exception 'FAIL: % (was allowed)', label;
end $$;
create function t.bal(c text) returns numeric language sql as $$ select balance from public.trial_balance() where code = c $$;
grant usage on schema t to authenticated, anon; grant execute on all functions in schema t to authenticated, anon;

insert into auth.users select ('00000000-0000-0000-0000-00000000000'||n)::uuid from generate_series(1,4) n;
select app.create_company('Test Water A', '00000000-0000-0000-0000-000000000001', 'Owner A') as a \gset
select app.create_company('Test Water B', '00000000-0000-0000-0000-000000000002', 'Owner B') as b \gset
insert into profiles select '00000000-0000-0000-0000-000000000003', :'a', id, 'Seller', true from roles where company_id = :'a' and name = 'Sales Attendant';
insert into profiles select '00000000-0000-0000-0000-000000000004', :'a', id, 'Accountant', true from roles where company_id = :'a' and name = 'Accountant';
select id as wh from warehouses where company_id = :'a' \gset

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
insert into products (company_id, code, name, sachet_ml, sachets_per_bag, wholesale_price, retail_price) values (:'a','S500','Sachet 500ml',500,30,5.00,6.00) returning id as prod \gset
insert into suppliers (company_id, name) values (:'a','Film supplier') returning id as sup \gset
insert into raw_materials (company_id, code, name, unit) values (:'a','FILM','Film roll','kg') returning id as film \gset
insert into customers (company_id, name, category, credit_limit) values (:'a','Ama Stores','shop',100) returning id as cust \gset

select receive_goods(gen_random_uuid(), :'sup', 'INV-1', jsonb_build_array(jsonb_build_object('material_id', :'film', 'quantity', 100, 'amount', 2000))) as grn \gset
select record_batch('11111111-0000-0000-0000-000000000001', jsonb_build_object('product_id',:'prod','warehouse_id',:'wh','bags_produced',210,'bags_rejected',10),
  jsonb_build_array(jsonb_build_object('material_id',:'film','quantity',20)), 100) as batch \gset
select t.ok((select total_sachets from production_batches where id = :'batch') = 6300, 'sachet total calculated');
select t.ok(coalesce((select sum(bags) from inventory_balances),0) = 0, 'unapproved batch adds no stock');
select t.ok((select quantity from raw_materials where id = :'film') = 80, 'actual material consumption deducted');
select inspect_batch(:'batch', true, 'ok');
select t.ok((select bags from inventory_balances) = 200, 'approval adds good bags only');
select t.ok(t.bal('1220') = 500 and t.bal('1210') = 0, 'batch cost 400 material + 100 other moved to finished goods');
select t.fails(format('select inspect_batch(%L,true,%L)', :'batch', 'again'), 'already', 'batch cannot be approved twice');

-- cash sale, then retry of the same request
select create_sale('22222222-0000-0000-0000-000000000001', null, :'wh', 'retail', jsonb_build_array(jsonb_build_object('product_id',:'prod','bags',10)), 0, 60) as s1 \gset
select create_sale('22222222-0000-0000-0000-000000000001', null, :'wh', 'retail', jsonb_build_array(jsonb_build_object('product_id',:'prod','bags',10)), 0, 60) as s1b \gset
select t.ok(:'s1' = :'s1b' and (select count(*) from sales) = 1 and (select bags from inventory_balances) = 190, 'retry does not sell or deduct twice');
select t.ok(t.bal('4000') = -60 and t.bal('5000') = 25 and t.bal('1000') = -40, 'revenue, cost of sales and cash posted');
-- credit sale with part payment
select create_sale(gen_random_uuid(), :'cust', :'wh', 'wholesale', jsonb_build_array(jsonb_build_object('product_id',:'prod','bags',20)), 0, 30, 'momo') as s2 \gset
select t.ok(t.bal('1100') = 70, 'unpaid part goes to receivables');
select t.fails(format('select create_sale(gen_random_uuid(),%L,%L,%L,%L,0,0)', :'cust', :'wh', 'wholesale', '[{"product_id":"'||:'prod'||'","bags":7}]'), 'Credit limit', 'credit limit enforced');
select t.fails(format('select create_sale(gen_random_uuid(),null,%L,%L,%L,0,0)', :'wh', 'retail', '[{"product_id":"'||:'prod'||'","bags":1}]'), 'paid in full', 'walk-in cannot take credit');
select t.fails(format('select create_sale(gen_random_uuid(),null,%L,%L,%L,0,6000)', :'wh', 'retail', '[{"product_id":"'||:'prod'||'","bags":1000}]'), 'Insufficient stock', 'overselling blocked');
select receive_payment(gen_random_uuid(), :'s2', 70, 'cash');
select t.ok(t.bal('1100') = 0, 'later payment clears the invoice');
select t.fails(format('select receive_payment(gen_random_uuid(),%L,1,%L)', :'s2', 'cash'), 'exceeds', 'overpayment blocked');
select void_sale(:'s1', 'wrong entry');
select t.ok((select bags from inventory_balances) = 180 and t.bal('4000') = -100 and t.bal('5000') = 50, 'void restores stock and reverses entries');
select adjust_stock(gen_random_uuid(), :'wh', :'prod', -4, 'damage', 'burst bags');
select t.ok(t.bal('5100') = 10, 'damage written off at cost');
select pay_supplier(gen_random_uuid(), :'grn', 500, 'bank');
select t.ok(t.bal('2000') = -1500, 'supplier balance reduced');
select t.ok((select sum(debit) = sum(credit) from journal_lines), 'ledger balances');
select t.ok((select sum(balance) from trial_balance() where code = '1220') = (select sum(stock_value) from product_costs), 'finished goods ledger matches stock value');
select t.fails('update journal_lines set debit = 1', 'permission denied', 'ledger not editable by users');
select t.fails('update inventory_balances set bags = 999', 'permission denied', 'stock not editable directly');
select t.fails('delete from sales', 'permission denied', 'sales not deletable');
select t.fails('update raw_materials set quantity = 999', 'permission denied', 'material quantity not editable');
select t.fails('select app.move_stock(null,null,null,1,''sale'',null)', 'permission denied', 'internal helpers not callable');

-- sales attendant
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
select t.ok((select count(*) from journal_lines) = 0 and (select count(*) from product_costs) = 0 and (select count(*) from sale_costs) = 0, 'attendant cannot see costs or ledger');
select t.fails(format('select create_sale(gen_random_uuid(),null,%L,%L,%L,1,5)', :'wh', 'retail', '[{"product_id":"'||:'prod'||'","bags":1}]'), 'sales.discount', 'discount needs permission');
select t.fails(format('select void_sale(%L,%L)', :'s2', 'x'), 'sales.void', 'attendant cannot void');
select t.fails('select * from trial_balance()', 'finance.view', 'attendant cannot run financial reports');

-- expense approval
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000004';
select id as fuel from accounts where code = '6010' \gset
select submit_expense(gen_random_uuid(), 'Bulk diesel', :'fuel', 5000, current_date, 'bank') as ex \gset
select t.ok((select status from expenses where id = :'ex') = 'pending' and t.bal('6010') = 0, 'large expense waits for approval');
select t.fails(format('select decide_expense(%L,true)', :'ex'), 'your own', 'no self-approval');
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
select decide_expense(:'ex', true);
select t.ok(t.bal('6010') = 5000, 'approved expense posted');
select t.fails(format('select post_journal(gen_random_uuid(),current_date,%L,%L)', 'bad', (select jsonb_build_array(jsonb_build_object('account',id,'debit',5)) from accounts where code='1000')), 'balance', 'unbalanced journal rejected');
set constraints all immediate;
select close_period(current_date - 1);
select t.fails(format('select submit_expense(gen_random_uuid(),%L,%L,10,current_date - 5,%L)', 'late', :'fuel', 'cash'), 'closed', 'closed period rejects postings');

-- other company
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
select t.ok((select count(*) from sales) = 0 and (select count(*) from products) = 0 and (select count(*) from customers) = 0 and (select count(*) from audit_logs where company_id = :'a') = 0, 'company B sees nothing of company A');
select t.fails(format('select receive_payment(gen_random_uuid(),%L,1,%L)', :'s2', 'cash'), 'not found', 'company B cannot touch A''s invoice');
select t.fails(format('select create_sale(gen_random_uuid(),null,%L,%L,%L,0,6)', :'wh', 'retail', '[{"product_id":"'||:'prod'||'","bags":1}]'), 'not found', 'company B cannot sell A''s product');
set role anon;
set request.jwt.claim.sub = '';
select t.fails('select * from sales', 'permission denied', 'anonymous cannot read');
select t.fails('select close_period(current_date - 1)', 'permission denied', 'anonymous cannot call operations');
