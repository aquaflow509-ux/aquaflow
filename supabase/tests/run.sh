#!/usr/bin/env bash
# Runs the migrations and tests on a throwaway local database. Needs psql access to a PostgreSQL 15+ server.
set -euo pipefail
cd "$(dirname "$0")/.."
DB=aquaflow_test
dropdb --if-exists $DB; createdb $DB
P="psql -X -q -v ON_ERROR_STOP=1 -d $DB"
$P -f tests/00_local_shim.sql
for f in migrations/*.sql; do $P -f "$f"; done
$P -f tests/01_behaviour.sql 2>&1 >/dev/null | grep -E 'PASS|FAIL|ERROR' | sed 's/^.*NOTICE:  //'
$P -f tests/02_extended.sql 2>&1 >/dev/null | grep -E "PASS|FAIL|ERROR" | sed "s/^.*NOTICE:  //"
# concurrency: 8 cashiers race for stock that only covers 3 of them
SEL=$($P -tAc "select p.id||' '||b.warehouse_id||' '||b.bags from products p join inventory_balances b on b.product_id=p.id join warehouses w on w.id=b.warehouse_id and not w.is_transit limit 1")
read -r PROD WH BAGS <<<"$SEL"; N=$(((BAGS-1)/3))  # leave some stock: a stocktake gain needs an existing unit cost
sale() { $P -c "set request.jwt.claim.sub='00000000-0000-0000-0000-000000000001'; set role authenticated;
  select create_sale('$1',null,'$WH','retail','[{\"product_id\":\"$PROD\",\"bags\":$N}]',0,$((N*6)));" >/dev/null 2>&1 || true; }
for i in $(seq 1 8); do sale "$(cat /proc/sys/kernel/random/uuid)" & done; wait
$P -tAc "select case when bags = $BAGS - 3*$N and bags >= 0 then 'PASS' else 'FAIL' end || ': concurrent sales never oversell ('||bags||' bags left)' from inventory_balances b join warehouses w on w.id=b.warehouse_id and not w.is_transit"
BEFORE=$($P -tAc "select count(*) from sales")
$P -c "set request.jwt.claim.sub='00000000-0000-0000-0000-000000000001'; select public.adjust_stock(gen_random_uuid(),'$WH','$PROD',5,'stocktake','recount')" >/dev/null
N=1; ID=$(cat /proc/sys/kernel/random/uuid)
for i in $(seq 1 8); do sale "$ID" & done; wait
$P -tAc "select case when count(*) = $BEFORE + 1 then 'PASS' else 'FAIL' end || ': 8 simultaneous double-clicks make one sale' from sales"
$P -tAc "select case when (select sum(debit)=sum(credit) from journal_lines) and (select sum(stock_value) from product_costs) = (select sum(l.debit-l.credit) from journal_lines l join accounts a on a.id=l.account_id where a.code='1220') then 'PASS' else 'FAIL' end || ': books still balance and match stock'"
