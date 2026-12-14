-- Chandra Motor Works: incremental cashbook, audit hardening and role defaults.
-- Safe to apply to the existing project after supabase/setup.sql. No existing
-- operational tables or business records are dropped or renamed.

begin;

-- Worker cashbook is an append-only ledger. Daily opening/closing balances are
-- derived from the ledger, so yesterday's closing automatically carries forward.
create table if not exists public.worker_cashbook_entries (
  id uuid primary key default gen_random_uuid(),
  worker_id uuid not null references auth.users(id),
  direction text not null check (direction in ('credit','debit')),
  amount numeric(12,2) not null check (amount > 0 and amount <= 100000000),
  description text not null check (length(btrim(description)) between 2 and 240),
  business_date date not null default ((now() at time zone 'Asia/Kolkata')::date),
  entry_kind text not null default 'transaction' check (entry_kind in ('transaction','correction','opening')),
  correction_of uuid references public.worker_cashbook_entries(id),
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  check ((entry_kind = 'correction' and correction_of is not null) or
         (entry_kind <> 'correction' and correction_of is null))
);

create index if not exists worker_cashbook_worker_date_idx
  on public.worker_cashbook_entries(worker_id, business_date desc, created_at desc);
create index if not exists worker_cashbook_date_idx
  on public.worker_cashbook_entries(business_date desc);
create index if not exists worker_cashbook_correction_idx
  on public.worker_cashbook_entries(correction_of) where correction_of is not null;

alter table public.worker_cashbook_entries enable row level security;
drop policy if exists cashbook_read_own_or_owner on public.worker_cashbook_entries;
create policy cashbook_read_own_or_owner
  on public.worker_cashbook_entries for select to authenticated
  using (worker_id = auth.uid() or public.has_permission('team.manage'));

-- No direct INSERT/UPDATE/DELETE grants or policies are provided. All writes use
-- the functions below, which derive worker identity from auth.uid().
revoke all on public.worker_cashbook_entries from anon, authenticated;
grant select on public.worker_cashbook_entries to authenticated;

create or replace function public.record_cashbook_entry(
  p_direction text,
  p_amount numeric,
  p_description text
) returns uuid
language plpgsql security definer set search_path=public as $$
declare v_id uuid;
begin
  if auth.uid() is null or not public.is_shop_member() then
    raise exception 'An active shop account is required';
  end if;
  if p_direction is null or p_direction not in ('credit','debit') then
    raise exception 'Choose Credit or Debit';
  end if;
  if p_amount is null or p_amount <= 0 or p_amount > 50000000 or p_amount <> round(p_amount,2) then
    raise exception 'Enter a valid amount with up to two decimal places';
  end if;
  if length(btrim(coalesce(p_description,''))) not between 2 and 240 then
    raise exception 'Enter a short description (2–240 characters)';
  end if;

  insert into public.worker_cashbook_entries(worker_id,direction,amount,description,business_date,created_by)
  values(auth.uid(),p_direction,p_amount,btrim(p_description),(now() at time zone 'Asia/Kolkata')::date,auth.uid())
  returning id into v_id;

  insert into public.audit_events(actor_id,action,entity_type,entity_id,after_data)
  values(auth.uid(),'cashbook_'||p_direction,'worker_cashbook_entry',v_id,
    jsonb_build_object('worker_id',auth.uid(),'direction',p_direction,'amount',p_amount,
      'description',btrim(p_description)));
  return v_id;
end;
$$;

create or replace function public.correct_cashbook_entry(
  p_original_entry_id uuid,
  p_direction text,
  p_amount numeric,
  p_description text
) returns uuid
language plpgsql security definer set search_path=public as $$
declare
  v_original public.worker_cashbook_entries%rowtype;
  v_id uuid;
  v_current_net numeric(12,2);
  v_target_net numeric(12,2);
  v_delta numeric(12,2);
  v_adjustment_direction text;
begin
  if not public.has_permission('team.manage') then
    raise exception 'Only the owner can correct worker cashbook entries';
  end if;
  if p_direction is null or p_direction not in ('credit','debit') then raise exception 'Choose Credit or Debit'; end if;
  if p_amount is null or p_amount <= 0 or p_amount > 50000000 or p_amount <> round(p_amount,2) then raise exception 'Enter a valid amount with up to two decimal places'; end if;
  if length(btrim(coalesce(p_description,''))) not between 2 and 240 then
    raise exception 'Enter a correction reason (2–240 characters)';
  end if;

  -- Lock the original so two concurrent corrections cannot calculate from the
  -- same stale ledger total. Corrections are signed deltas linked to the original.
  select * into v_original from public.worker_cashbook_entries where id=p_original_entry_id for update;
  if not found or v_original.entry_kind='correction' then
    raise exception 'Choose an original cashbook transaction to correct';
  end if;

  select coalesce(sum(case when direction='credit' then amount else -amount end),0)::numeric(12,2)
    into v_current_net
  from public.worker_cashbook_entries
  where id=p_original_entry_id or correction_of=p_original_entry_id;

  v_target_net := round(case when p_direction='credit' then p_amount else -p_amount end,2);
  v_delta := round(v_target_net-v_current_net,2);
  if v_delta=0 then raise exception 'The original transaction already has this corrected value'; end if;
  v_adjustment_direction := case when v_delta>0 then 'credit' else 'debit' end;

  insert into public.worker_cashbook_entries(worker_id,direction,amount,description,business_date,
    entry_kind,correction_of,created_by)
  values(v_original.worker_id,v_adjustment_direction,abs(v_delta),btrim(p_description),
    (now() at time zone 'Asia/Kolkata')::date,'correction',p_original_entry_id,auth.uid())
  returning id into v_id;

  insert into public.audit_events(actor_id,action,entity_type,entity_id,before_data,after_data)
  values(auth.uid(),'cashbook_correction','worker_cashbook_entry',v_id,
    jsonb_build_object('original_entry_id',p_original_entry_id,'worker_id',v_original.worker_id,
      'original_direction',v_original.direction,'original_amount',v_original.amount,
      'previous_effective_amount',v_current_net),
    jsonb_build_object('corrected_direction',p_direction,'corrected_amount',round(p_amount,2),
      'adjustment_direction',v_adjustment_direction,'adjustment_amount',abs(v_delta),
      'description',btrim(p_description)));
  return v_id;
end;
$$;

-- Return each day in the selected period, including quiet days. Opening balance
-- is the ledger net before the period; closing is opening plus running daily net.
create or replace function public.get_worker_cashbook_summary(
  p_worker_id uuid default null,
  p_from date default ((now() at time zone 'Asia/Kolkata')::date),
  p_to date default ((now() at time zone 'Asia/Kolkata')::date)
) returns table(
  worker_id uuid, worker_name text, business_date date,
  opening_balance numeric, credits numeric, debits numeric, closing_balance numeric
)
language plpgsql stable security definer set search_path=public as $$
declare v_owner boolean;
begin
  if auth.uid() is null or not public.is_shop_member() then raise exception 'Active shop membership required'; end if;
  v_owner := public.has_permission('team.manage');
  if not v_owner then
    if p_worker_id is not null and p_worker_id <> auth.uid() then
      raise exception 'You can only view your own cashbook';
    end if;
    p_worker_id := auth.uid();
  end if;
  if p_from is null or p_to is null or p_from > p_to or (p_to-p_from) > 366 then
    raise exception 'Choose a valid date range of up to 367 days';
  end if;

  return query
  with selected_workers as (
    select m.user_id, coalesce(nullif(p.display_name,''),'Shop worker') as display_name
    from public.shop_memberships m
    left join public.profiles p on p.id=m.user_id
    where (p_worker_id is null or m.user_id=p_worker_id)
  ), day_list as (
    select sw.user_id, sw.display_name, g.day::date as day
    from selected_workers sw
    cross join generate_series(p_from::timestamp,p_to::timestamp,interval '1 day') g(day)
  ), daily as (
    select e.worker_id,e.business_date,
      coalesce(sum(e.amount) filter (where e.direction='credit'),0)::numeric as credits,
      coalesce(sum(e.amount) filter (where e.direction='debit'),0)::numeric as debits
    from public.worker_cashbook_entries e
    join selected_workers sw on sw.user_id=e.worker_id
    where e.business_date between p_from and p_to
    group by e.worker_id,e.business_date
  ), opening as (
    select sw.user_id,
      coalesce(sum(case when e.direction='credit' then e.amount else -e.amount end),0)::numeric as balance
    from selected_workers sw
    left join public.worker_cashbook_entries e
      on e.worker_id=sw.user_id and e.business_date<p_from
    group by sw.user_id
  ), calculated as (
    select d.user_id,d.display_name,d.day,
      coalesce(o.balance,0)::numeric as opening_balance,
      coalesce(a.credits,0)::numeric as credits,
      coalesce(a.debits,0)::numeric as debits
    from day_list d
    left join daily a on a.worker_id=d.user_id and a.business_date=d.day
    left join opening o on o.user_id=d.user_id
  )
  select c.user_id,c.display_name,c.day,
    (c.opening_balance + coalesce(sum(c.credits-c.debits) over
      (partition by c.user_id order by c.day rows between unbounded preceding and 1 preceding),0))::numeric,
    c.credits,c.debits,
    (c.opening_balance + sum(c.credits-c.debits) over
      (partition by c.user_id order by c.day rows between unbounded preceding and current row))::numeric
  from calculated c
  order by c.display_name,c.day;
end;
$$;

-- Owner-controlled permission editor for the existing role model. The owner role
-- remains fully privileged; team/settings administration cannot be delegated.
create or replace function public.set_role_permissions(
  p_role_name text,
  p_permission_codes text[]
) returns void
language plpgsql security definer set search_path=public as $$
declare v_role_id uuid; v_previous_codes text[];
begin
  if not public.has_permission('team.manage') then raise exception 'Only the owner can manage role permissions'; end if;
  if p_role_name not in ('manager','worker') then raise exception 'Only Manager and Worker permissions can be edited'; end if;
  if coalesce(array_length(p_permission_codes,1),0) > 100 then raise exception 'Too many permissions'; end if;
  if coalesce(p_permission_codes,'{}'::text[]) && array['team.manage','settings.write']::text[] then
    raise exception 'User administration and shop settings remain owner-only';
  end if;
  if exists(select 1 from unnest(coalesce(p_permission_codes,'{}'::text[])) as x(code)
    where not exists(select 1 from public.permissions p where p.code=x.code)) then
    raise exception 'Unknown permission code';
  end if;
  select id into v_role_id from public.roles where name=p_role_name for update;
  if v_role_id is null then raise exception 'Role not found'; end if;
  select coalesce(array_agg(p.code order by p.code),'{}'::text[]) into v_previous_codes
    from public.role_permissions rp join public.permissions p on p.id=rp.permission_id
    where rp.role_id=v_role_id;
  delete from public.role_permissions where role_id=v_role_id;
  insert into public.role_permissions(role_id,permission_id)
  select v_role_id,p.id from public.permissions p
  where p.code=any(coalesce(p_permission_codes,'{}'::text[]));
  insert into public.audit_events(actor_id,action,entity_type,entity_id,before_data,after_data)
  values(auth.uid(),'update_role_permissions','role',v_role_id,
    jsonb_build_object('role',p_role_name,'permissions',v_previous_codes),
    jsonb_build_object('role',p_role_name,'permissions',coalesce(p_permission_codes,'{}'::text[])));
end;
$$;

-- Audit is owner-only, independently of the reports permission.
drop policy if exists audit_read on public.audit_events;
create policy audit_read on public.audit_events for select to authenticated
  using (public.has_permission('team.manage'));
revoke insert, update, delete on public.audit_events from anon, authenticated;

-- Tighten price access by default. The owner can explicitly re-enable price.write
-- for a non-owner role via set_role_permissions when business policy permits.
delete from public.role_permissions rp
using public.roles r, public.permissions p
where rp.role_id=r.id and rp.permission_id=p.id
  and r.name in ('manager','worker') and p.code in ('price.write','team.manage','settings.write');

-- Workers can be granted day-to-day operations by default. Sensitive price,
-- user/role administration and shop-wide settings remain excluded.
insert into public.role_permissions(role_id,permission_id)
select r.id,p.id
from public.roles r join public.permissions p on p.code in
  ('catalog.write','stock.adjust','stock.transfer','purchases.write','purchases.receive')
where r.name='worker'
on conflict do nothing;

-- Automatically audit stock ledger movements that are not already logged as
-- stock adjustments, product photo changes, transfer creation, membership state
-- changes and shop configuration changes. Existing RPC audit records remain.
create or replace function public.capture_business_audit()
returns trigger
language plpgsql security definer set search_path=public as $$
declare v_row jsonb; v_before jsonb; v_id uuid; v_action text; v_entity text;
begin
  if tg_op='DELETE' then v_row:=to_jsonb(old); else v_row:=to_jsonb(new); end if;
  if tg_op in ('UPDATE','DELETE') then v_before:=to_jsonb(old); end if;
  v_id:=nullif(v_row->>'id','')::uuid;
  v_entity:=tg_table_name;
  v_action:=lower(tg_op);

  if tg_table_name='stock_movements' then
    if tg_op='DELETE' or coalesce(v_row->>'movement_type','')='adjustment' then
      if tg_op='DELETE' then return old; else return new; end if;
    end if;
    v_action:='stock_'||coalesce(v_row->>'movement_type','movement');
    v_entity:='stock_movement';
  elsif tg_table_name='stock_transfers' then
    if tg_op<>'INSERT' then return new; end if;
    v_action:='create_transfer'; v_entity:='stock_transfer';
  elsif tg_table_name='shop_memberships' then
    if tg_op<>'UPDATE' then return new; end if;
    v_id:=nullif(v_row->>'user_id','')::uuid;
    v_action:='membership_update'; v_entity:='shop_membership';
  elsif tg_table_name='application_settings' then
    v_id:=null; v_action:='setting_'||v_action; v_entity:='application_setting';
  elsif tg_table_name='product_images' then
    v_entity:='product_image'; v_action:='product_image_'||v_action;
  elsif tg_table_name='profiles' then
    v_entity:='profile'; v_action:='profile_'||v_action;
  elsif tg_table_name='product_tags' then
    v_entity:='product_tag'; v_action:='product_tag_'||v_action; v_id:=nullif(v_row->>'product_id','')::uuid;
  elsif tg_table_name='customer_tags' then
    v_entity:='customer_tag'; v_action:='customer_tag_'||v_action; v_id:=nullif(v_row->>'customer_id','')::uuid;
  elsif tg_table_name='sale_lines' then
    v_entity:='sale_line'; v_action:='sale_line_'||v_action;
  elsif tg_table_name='payments' then
    v_entity:='payment'; v_action:='payment_'||v_action;
  elsif tg_table_name='purchase_lines' then
    v_entity:='purchase_line'; v_action:='purchase_line_'||v_action;
  elsif tg_table_name='stock_transfer_lines' then
    v_entity:='stock_transfer_line'; v_action:='stock_transfer_line_'||v_action;
  elsif tg_table_name in ('products','product_variants','customers','customer_phones','stock_targets',
      'suppliers','categories','tags','tag_groups','locations') then
    v_entity:=tg_table_name;
    v_action:=tg_table_name||'_'||v_action;
  end if;

  insert into public.audit_events(actor_id,action,entity_type,entity_id,before_data,after_data)
  values(auth.uid(),v_action,v_entity,v_id,v_before,
    case when tg_op='DELETE' then null else v_row end);
  if tg_op='DELETE' then return old; else return new; end if;
end;
$$;

-- Trigger only tables/operations not already comprehensively represented by their RPC.
drop trigger if exists audit_stock_movements on public.stock_movements;
create trigger audit_stock_movements after insert on public.stock_movements
  for each row execute function public.capture_business_audit();
drop trigger if exists audit_product_images on public.product_images;
create trigger audit_product_images after insert or update or delete on public.product_images
  for each row execute function public.capture_business_audit();
drop trigger if exists audit_stock_transfers_create on public.stock_transfers;
create trigger audit_stock_transfers_create after insert on public.stock_transfers
  for each row execute function public.capture_business_audit();
drop trigger if exists audit_membership_update on public.shop_memberships;
create trigger audit_membership_update after update on public.shop_memberships
  for each row execute function public.capture_business_audit();
drop trigger if exists audit_application_settings on public.application_settings;
create trigger audit_application_settings after insert or update on public.application_settings
  for each row execute function public.capture_business_audit();
drop trigger if exists audit_products on public.products;
create trigger audit_products after insert or update on public.products
  for each row execute function public.capture_business_audit();
drop trigger if exists audit_product_variants on public.product_variants;
create trigger audit_product_variants after insert or update on public.product_variants
  for each row execute function public.capture_business_audit();
drop trigger if exists audit_customers on public.customers;
create trigger audit_customers after insert or update on public.customers
  for each row execute function public.capture_business_audit();
drop trigger if exists audit_customer_phones on public.customer_phones;
create trigger audit_customer_phones after insert or update or delete on public.customer_phones
  for each row execute function public.capture_business_audit();
drop trigger if exists audit_stock_targets on public.stock_targets;
create trigger audit_stock_targets after insert or update on public.stock_targets
  for each row execute function public.capture_business_audit();
drop trigger if exists audit_suppliers on public.suppliers;
create trigger audit_suppliers after insert or update on public.suppliers
  for each row execute function public.capture_business_audit();
drop trigger if exists audit_categories on public.categories;
create trigger audit_categories after insert or update on public.categories
  for each row execute function public.capture_business_audit();
drop trigger if exists audit_tags on public.tags;
create trigger audit_tags after insert or update on public.tags
  for each row execute function public.capture_business_audit();
drop trigger if exists audit_tag_groups on public.tag_groups;
create trigger audit_tag_groups after insert or update on public.tag_groups
  for each row execute function public.capture_business_audit();
drop trigger if exists audit_locations on public.locations;
create trigger audit_locations after insert or update on public.locations
  for each row execute function public.capture_business_audit();
drop trigger if exists audit_profiles_update on public.profiles;
create trigger audit_profiles_update after update on public.profiles
  for each row execute function public.capture_business_audit();
drop trigger if exists audit_product_tags on public.product_tags;
create trigger audit_product_tags after insert or delete on public.product_tags
  for each row execute function public.capture_business_audit();
drop trigger if exists audit_customer_tags on public.customer_tags;
create trigger audit_customer_tags after insert or delete on public.customer_tags
  for each row execute function public.capture_business_audit();
drop trigger if exists audit_sale_lines on public.sale_lines;
create trigger audit_sale_lines after insert on public.sale_lines
  for each row execute function public.capture_business_audit();
drop trigger if exists audit_payments on public.payments;
create trigger audit_payments after insert on public.payments
  for each row execute function public.capture_business_audit();
drop trigger if exists audit_purchase_lines on public.purchase_lines;
create trigger audit_purchase_lines after insert on public.purchase_lines
  for each row execute function public.capture_business_audit();
drop trigger if exists audit_stock_transfer_lines on public.stock_transfer_lines;
create trigger audit_stock_transfer_lines after insert on public.stock_transfer_lines
  for each row execute function public.capture_business_audit();

-- Realtime refresh notifications for new records.
do $$ declare t text; begin
  if exists(select 1 from pg_publication where pubname='supabase_realtime') then
    foreach t in array array['worker_cashbook_entries','audit_events'] loop
      if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime'
        and schemaname='public' and tablename=t) then
        execute format('alter publication supabase_realtime add table public.%I',t);
      end if;
    end loop;
  end if;
end $$;

revoke all on function public.record_cashbook_entry(text,numeric,text) from public;
revoke all on function public.correct_cashbook_entry(uuid,text,numeric,text) from public;
revoke all on function public.get_worker_cashbook_summary(uuid,date,date) from public;
revoke all on function public.set_role_permissions(text,text[]) from public;
grant execute on function public.record_cashbook_entry(text,numeric,text) to authenticated;
grant execute on function public.correct_cashbook_entry(uuid,text,numeric,text) to authenticated;
grant execute on function public.get_worker_cashbook_summary(uuid,date,date) to authenticated;
grant execute on function public.set_role_permissions(text,text[]) to authenticated;

commit;
