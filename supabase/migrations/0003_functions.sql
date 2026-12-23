-- AquaFlow 0003: internal helpers (schema app is NOT exposed through the API)
create function app.company_id() returns uuid language sql stable security definer set search_path = '' as
$$ select company_id from public.profiles where user_id = auth.uid() and active $$;

create function app.can(p text) returns boolean language sql stable security definer set search_path = '' as
$$ select exists (select 1 from public.profiles u join public.role_permissions r on r.role_id = u.role_id
                  where u.user_id = auth.uid() and u.active and r.permission = p) $$;

create function app.require(p text) returns uuid language plpgsql stable security definer set search_path = '' as $$
begin
  if not app.can(p) then raise exception 'Permission denied: %', p using errcode = '42501'; end if;
  return app.company_id();
end $$;

-- Serialises retries of one request so a double click or network retry cannot post twice.
create function app.lock_request(c uuid, r uuid) returns void language plpgsql set search_path = '' as $$
begin
  if r is null then raise exception 'request_id is required'; end if;
  perform pg_advisory_xact_lock(hashtextextended(c::text || r::text, 0));
end $$;

create function app.next_no(c uuid, k text, prefix text) returns text language sql security definer set search_path = '' as $$
  insert into public.document_counters values (c, k, 1)
  on conflict (company_id, kind) do update set value = public.document_counters.value + 1
  returning prefix || '-' || lpad(value::text, 6, '0') $$;

create function app.account(c uuid, p_code text) returns uuid language plpgsql stable security definer set search_path = '' as $$
declare a uuid;
begin
  select id into a from public.accounts where company_id = c and code = p_code;
  if a is null then raise exception 'Account % is not configured', p_code; end if;
  return a;
end $$;

create function app.money_account(c uuid, method text) returns uuid language plpgsql stable security definer set search_path = '' as $$
begin
  if method is null or method not in ('cash','momo','bank') then raise exception 'Invalid payment method'; end if;
  return app.account(c, case method when 'cash' then '1000' when 'momo' then '1010' else '1020' end);
end $$;

-- lines: [{"account": uuid, "debit": n} | {"account": uuid, "credit": n}]; zero lines are skipped.
create function app.post(c uuid, d date, p_memo text, stype text, sid uuid, lines jsonb, p_reverses uuid default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare e uuid;
begin
  -- shared lock: close_period takes the exclusive one, so nothing slips into a period being closed
  perform pg_advisory_xact_lock_shared(hashtextextended('period' || c::text, 0));
  if exists (select 1 from public.period_closes where company_id = c and d <= closed_through) then
    raise exception 'The accounting period for % is closed', d;
  end if;
  if not exists (select 1 from jsonb_array_elements(lines) l
                 where coalesce((l->>'debit')::numeric,0) + coalesce((l->>'credit')::numeric,0) > 0) then
    return null;
  end if;
  if (select sum(coalesce((l->>'debit')::numeric,0)) <> sum(coalesce((l->>'credit')::numeric,0))
      from jsonb_array_elements(lines) l) then
    raise exception 'Journal entry does not balance';
  end if;
  insert into public.journal_entries (company_id, entry_date, memo, source_type, source_id, reverses, created_by)
  values (c, d, p_memo, stype, sid, p_reverses, auth.uid()) returning id into e;
  insert into public.journal_lines (company_id, entry_id, account_id, debit, credit)
  select c, e, (l->>'account')::uuid, coalesce((l->>'debit')::numeric,0), coalesce((l->>'credit')::numeric,0)
  from jsonb_array_elements(lines) l
  where coalesce((l->>'debit')::numeric,0) + coalesce((l->>'credit')::numeric,0) > 0;
  return e;
end $$;

create function app.reverse_source(c uuid, sid uuid, reason text) returns void language plpgsql security definer set search_path = '' as $$
declare e record;
begin
  for e in select * from public.journal_entries j where j.company_id = c and j.source_id = sid and j.reverses is null
             and not exists (select 1 from public.journal_entries r where r.reverses = j.id)
  loop
    perform app.post(c, current_date, 'Reversal: ' || e.memo || ' (' || reason || ')', e.source_type, sid,
      (select jsonb_agg(jsonb_build_object('account', account_id, 'debit', credit, 'credit', debit))
       from public.journal_lines where entry_id = e.id), e.id);
  end loop;
end $$;

-- The only path that changes finished-goods stock.
create function app.move_stock(c uuid, w uuid, p uuid, n int, why text, sid uuid, p_note text default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if n = 0 then return; end if;
  insert into public.inventory_balances values (c, w, p, 0) on conflict (warehouse_id, product_id) do nothing;
  update public.inventory_balances set bags = bags + n
    where company_id = c and warehouse_id = w and product_id = p and bags + n >= 0;
  if not found then raise exception 'Insufficient stock'; end if;
  insert into public.inventory_movements (company_id, warehouse_id, product_id, bags, reason, source_id, note, created_by)
  values (c, w, p, n, why, sid, p_note, auth.uid());
end $$;

-- Weighted-average value of n bags about to leave stock. Locks the cost row.
create function app.cost_out(c uuid, p uuid, n int) returns numeric language plpgsql security definer set search_path = '' as $$
declare v numeric; q bigint; r numeric;
begin
  select stock_value into v from public.product_costs where company_id = c and product_id = p for update;
  select coalesce(sum(bags),0) into q from public.inventory_balances where company_id = c and product_id = p;
  if q < n then raise exception 'Insufficient stock'; end if;
  r := case when q = n then coalesce(v,0) else round(coalesce(v,0) * n / q, 2) end;
  update public.product_costs set stock_value = stock_value - r where product_id = p;
  return r;
end $$;
