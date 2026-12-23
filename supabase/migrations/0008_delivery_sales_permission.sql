-- AquaFlow 0008: allow delivery managers to complete and collect delivered sales

insert into public.role_permissions (company_id, role_id, permission)
select r.company_id, r.id, 'sales.create'
from public.roles r
where r.name = 'Delivery Manager'
on conflict (role_id, permission) do nothing;

insert into public.role_permissions (company_id, role_id, permission)
select r.company_id, r.id, 'sales.receive_payment'
from public.roles r
where r.name = 'Delivery Manager'
on conflict (role_id, permission) do nothing;
