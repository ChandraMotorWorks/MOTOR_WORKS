-- Chandra Motor Works — complete initial database setup
-- Run once in a NEW Supabase project. Test in a separate project before real shop use.
create extension if not exists pgcrypto;

-- Identity and permission model
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '', phone text,
  created_at timestamptz not null default now()
);
create table if not exists public.roles (id uuid primary key default gen_random_uuid(), name text unique not null, description text);
create table if not exists public.permissions (id uuid primary key default gen_random_uuid(), code text unique not null, description text not null);
create table if not exists public.role_permissions (role_id uuid not null references public.roles(id) on delete cascade, permission_id uuid not null references public.permissions(id) on delete cascade, primary key(role_id,permission_id));
create table if not exists public.shop_memberships (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  role_id uuid not null references public.roles(id), is_active boolean not null default true,
  created_at timestamptz not null default now()
);

insert into public.roles(name,description) values
 ('owner','Full control of shop configuration, prices, stock and users'),
 ('manager','Operational management including prices, stock and reports'),
 ('worker','Sales, customer lookup and catalogue viewing')
on conflict(name) do nothing;
insert into public.permissions(code,description) values
 ('catalog.read','View catalogue'),('catalog.write','Create and edit products, categories and tags'),
 ('sales.collect','Record additional payments against outstanding bills'),('price.write','Change selling prices'),('stock.read','View stock'),('stock.adjust','Adjust stock and set targets'),
 ('stock.transfer','Create, dispatch and receive stock transfers'),('sales.create','Create bills and sales'),
 ('sales.read','View sales and bill history'),('customers.write','Create and edit customers'),
 ('purchases.write','Manage suppliers and purchase requests'),('purchases.receive','Receive purchase stock'),
 ('reports.read','View reports'),('team.manage','Manage workers and roles'),('settings.write','Change shop settings')
on conflict(code) do nothing;
insert into public.role_permissions(role_id,permission_id)
select r.id,p.id from public.roles r cross join public.permissions p where r.name='owner' on conflict do nothing;
insert into public.role_permissions(role_id,permission_id)
select r.id,p.id from public.roles r join public.permissions p on p.code in
 ('catalog.read','catalog.write','price.write','stock.read','stock.adjust','stock.transfer','sales.create','sales.read','sales.collect','customers.write','purchases.write','purchases.receive','reports.read')
where r.name='manager' on conflict do nothing;
insert into public.role_permissions(role_id,permission_id)
select r.id,p.id from public.roles r join public.permissions p on p.code in
 ('catalog.read','stock.read','sales.create','sales.read','sales.collect','customers.write')
where r.name='worker' on conflict do nothing;

-- Dynamic catalogue
create table if not exists public.categories (
 id uuid primary key default gen_random_uuid(), name text not null, parent_id uuid references public.categories(id),
 description text, is_active boolean not null default true, created_at timestamptz not null default now()
);
create unique index if not exists categories_parent_name_uq on public.categories(coalesce(parent_id,'00000000-0000-0000-0000-000000000000'::uuid),lower(name));
create table if not exists public.products (
 id uuid primary key default gen_random_uuid(), name text not null, sku text unique, description text,
 category_id uuid references public.categories(id), is_active boolean not null default true,
 created_by uuid references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create index if not exists products_name_search_idx on public.products using gin(to_tsvector('simple',coalesce(name,'') || ' ' || coalesce(sku,'')));
create table if not exists public.product_variants (
 id uuid primary key default gen_random_uuid(), product_id uuid not null references public.products(id),
 name text not null default 'Standard', sku text unique, unit text not null default 'piece', barcode text,
 specifications jsonb not null default '{}'::jsonb, is_active boolean not null default true,
 created_at timestamptz not null default now()
);
create index if not exists variants_product_idx on public.product_variants(product_id);
create table if not exists public.product_images (
 id uuid primary key default gen_random_uuid(), product_id uuid not null references public.products(id) on delete cascade,
 storage_path text not null, alt_text text, sort_order int not null default 0, created_at timestamptz not null default now(), unique(product_id,storage_path)
);

-- Reusable tags; phone numbers are deliberately not tags
create table if not exists public.tag_groups (id uuid primary key default gen_random_uuid(), name text not null unique, description text, is_active boolean not null default true);
create table if not exists public.tags (id uuid primary key default gen_random_uuid(), group_id uuid references public.tag_groups(id), name text not null, color text default '#64748b', is_active boolean not null default true, unique(group_id,name));
create table if not exists public.product_tags (product_id uuid references public.products(id) on delete cascade, tag_id uuid references public.tags(id), primary key(product_id,tag_id));

-- Customers and suppliers
create table if not exists public.customers (id uuid primary key default gen_random_uuid(), name text not null, notes text, is_active boolean not null default true, created_at timestamptz not null default now());
create table if not exists public.customer_phones (id uuid primary key default gen_random_uuid(), customer_id uuid not null references public.customers(id) on delete cascade, phone text not null unique, is_primary boolean not null default false, created_at timestamptz not null default now());
create index if not exists customer_phone_lookup_idx on public.customer_phones(phone);
create table if not exists public.customer_tags (customer_id uuid references public.customers(id) on delete cascade, tag_id uuid references public.tags(id), primary key(customer_id,tag_id));
create table if not exists public.suppliers (id uuid primary key default gen_random_uuid(), name text not null, phone text, notes text, is_active boolean not null default true, created_at timestamptz not null default now());

-- Price history and stock ledger
create table if not exists public.variant_prices (
 id uuid primary key default gen_random_uuid(), variant_id uuid not null references public.product_variants(id),
 price_type text not null default 'retail', selling_price numeric(12,2) not null check(selling_price>=0),
 effective_from timestamptz not null default now(), is_current boolean not null default true,
 created_by uuid references auth.users(id), created_at timestamptz not null default now()
);
create unique index if not exists one_current_variant_price on public.variant_prices(variant_id,price_type) where is_current;
create table if not exists public.price_history (
 id uuid primary key default gen_random_uuid(), variant_id uuid not null references public.product_variants(id),
 price_type text not null, old_price numeric(12,2), new_price numeric(12,2) not null,
 changed_by uuid references auth.users(id), changed_at timestamptz not null default now()
);
create table if not exists public.locations (id uuid primary key default gen_random_uuid(), name text unique not null, is_active boolean not null default true, created_at timestamptz not null default now());
insert into public.locations(name) values ('Main Shop'),('Godown') on conflict(name) do nothing;
create table if not exists public.stock_balances (
 id uuid primary key default gen_random_uuid(), variant_id uuid not null references public.product_variants(id),
 location_id uuid not null references public.locations(id), quantity numeric(14,3) not null default 0 check(quantity>=0),
 updated_at timestamptz not null default now(), unique(variant_id,location_id)
);
create table if not exists public.stock_movements (
 id uuid primary key default gen_random_uuid(), variant_id uuid not null references public.product_variants(id),
 location_id uuid not null references public.locations(id), movement_type text not null check(movement_type in ('opening','sale','purchase','adjustment','transfer_out','transfer_in','return')),
 quantity_delta numeric(14,3) not null, reference_type text, reference_id uuid, note text,
 actor_id uuid references auth.users(id), created_at timestamptz not null default now()
);
create index if not exists stock_movement_variant_time_idx on public.stock_movements(variant_id,created_at desc);
create table if not exists public.stock_targets (
 id uuid primary key default gen_random_uuid(), variant_id uuid not null references public.product_variants(id),
 location_id uuid not null references public.locations(id), target_quantity numeric(14,3) not null default 0 check(target_quantity>=0),
 unique(variant_id,location_id)
);

-- Transfers: quantities leave source at dispatch and enter destination at receipt.
create table if not exists public.stock_transfers (
 id uuid primary key default gen_random_uuid(), source_location_id uuid not null references public.locations(id),
 destination_location_id uuid not null references public.locations(id), status text not null default 'draft' check(status in ('draft','dispatched','received','cancelled')),
 note text, created_by uuid references auth.users(id), dispatched_at timestamptz, received_at timestamptz,
 created_at timestamptz not null default now(), check(source_location_id<>destination_location_id)
);
create table if not exists public.stock_transfer_lines (
 id uuid primary key default gen_random_uuid(), transfer_id uuid not null references public.stock_transfers(id) on delete cascade,
 variant_id uuid not null references public.product_variants(id), quantity numeric(14,3) not null check(quantity>0)
);

-- Purchase requests and supplier receipts
create table if not exists public.purchase_requests (
 id uuid primary key default gen_random_uuid(), supplier_id uuid references public.suppliers(id),
 destination_location_id uuid not null references public.locations(id), status text not null default 'ordered' check(status in ('draft','ordered','received','cancelled')),
 note text, created_by uuid references auth.users(id), created_at timestamptz not null default now(), received_at timestamptz
);
create table if not exists public.purchase_lines (
 id uuid primary key default gen_random_uuid(), purchase_request_id uuid not null references public.purchase_requests(id) on delete cascade,
 variant_id uuid not null references public.product_variants(id), quantity numeric(14,3) not null check(quantity>0), unit_cost numeric(12,2) check(unit_cost>=0)
);

-- Sales: immutable snapshots preserve what was sold, even if catalogue names/prices change later.
create table if not exists public.sales (
 id uuid primary key default gen_random_uuid(), bill_number text unique not null, customer_id uuid references public.customers(id),
 location_id uuid not null references public.locations(id), status text not null default 'completed' check(status in ('completed','voided','returned')),
 subtotal numeric(12,2) not null default 0, discount_total numeric(12,2) not null default 0,
 tax_rate numeric(5,2) not null default 0, tax_total numeric(12,2) not null default 0, grand_total numeric(12,2) not null default 0,
 paid_total numeric(12,2) not null default 0, payment_status text not null default 'unpaid' check(payment_status in ('paid','partial','unpaid')),
 idempotency_key uuid unique, created_by uuid references auth.users(id), created_at timestamptz not null default now()
);
create index if not exists sales_created_at_idx on public.sales(created_at desc);
create table if not exists public.sale_lines (
 id uuid primary key default gen_random_uuid(), sale_id uuid not null references public.sales(id), variant_id uuid references public.product_variants(id),
 product_name_snapshot text not null, variant_name_snapshot text not null, sku_snapshot text, unit_snapshot text,
 quantity numeric(14,3) not null check(quantity>0), unit_price numeric(12,2) not null check(unit_price>=0),
 discount numeric(12,2) not null default 0, tax_rate numeric(5,2) not null default 0, line_total numeric(12,2) not null
);
create table if not exists public.payments (
 id uuid primary key default gen_random_uuid(), sale_id uuid not null references public.sales(id),
 method text not null, amount numeric(12,2) not null check(amount>0), reference text,
 received_by uuid references auth.users(id), created_at timestamptz not null default now()
);

-- Configuration, numbering and audit
create table if not exists public.audit_events (
 id uuid primary key default gen_random_uuid(), actor_id uuid references auth.users(id), action text not null,
 entity_type text not null, entity_id uuid, before_data jsonb, after_data jsonb, created_at timestamptz not null default now()
);
create table if not exists public.application_settings (key text primary key, value jsonb not null default '{}'::jsonb, updated_by uuid references auth.users(id), updated_at timestamptz not null default now());
insert into public.application_settings(key,value) values
 ('shop_name','"Chandra Motor Works"'::jsonb),('shop_address','""'::jsonb),('shop_phone','""'::jsonb),
 ('gstin','""'::jsonb),('tax_rate_percent','0'::jsonb),('bill_prefix','"CMW"'::jsonb),('receipt_footer','"Thank you. Visit again."'::jsonb)
on conflict(key) do nothing;
create table if not exists public.document_sequences (document_type text not null, financial_year text not null, last_number bigint not null default 0, primary key(document_type,financial_year));

-- Permission helpers. SECURITY DEFINER avoids membership-policy recursion; search_path is fixed.
create or replace function public.is_shop_member() returns boolean
language sql stable security definer set search_path=public as $$
 select exists(select 1 from public.shop_memberships m where m.user_id=auth.uid() and m.is_active)
$$;
create or replace function public.has_permission(required_code text) returns boolean
language sql stable security definer set search_path=public as $$
 select exists(
  select 1 from public.shop_memberships m join public.role_permissions rp on rp.role_id=m.role_id
  join public.permissions p on p.id=rp.permission_id
  where m.user_id=auth.uid() and m.is_active and p.code=required_code
 )
$$;
create or replace function public.current_permissions() returns text[]
language sql stable security definer set search_path=public as $$
 select coalesce(array_agg(p.code order by p.code),'{}'::text[])
 from public.shop_memberships m join public.role_permissions rp on rp.role_id=m.role_id
 join public.permissions p on p.id=rp.permission_id where m.user_id=auth.uid() and m.is_active
$$;

-- Atomic product create/update. A new product and its variants are persisted together.
create or replace function public.save_product(p_product jsonb) returns uuid
language plpgsql security definer set search_path=public as $$
declare v_product_id uuid; v_var jsonb; v_variant_id uuid; v_stock jsonb; v_tag uuid; v_price numeric;
begin
 if not public.has_permission('catalog.write') then raise exception 'You do not have permission to edit products'; end if;
 if nullif(trim(p_product->>'name'),'') is null then raise exception 'Product name is required'; end if;
 if nullif(p_product->>'id','') is not null then
  v_product_id := (p_product->>'id')::uuid;
  update public.products set name=trim(p_product->>'name'), sku=nullif(trim(p_product->>'sku'),''), description=nullif(p_product->>'description',''),
   category_id=nullif(p_product->>'category_id','')::uuid, updated_at=now() where id=v_product_id;
  if not found then raise exception 'Product not found'; end if;
 else
  insert into public.products(name,sku,description,category_id,created_by)
  values(trim(p_product->>'name'),nullif(trim(p_product->>'sku'),''),nullif(p_product->>'description',''),nullif(p_product->>'category_id','')::uuid,auth.uid()) returning id into v_product_id;
 end if;
 if jsonb_typeof(p_product->'tags')='array' then
  delete from public.product_tags where product_id=v_product_id;
  for v_tag in select value::text::uuid from jsonb_array_elements_text(p_product->'tags') loop
   insert into public.product_tags(product_id,tag_id) values(v_product_id,v_tag) on conflict do nothing;
  end loop;
 end if;
 for v_var in select value from jsonb_array_elements(coalesce(p_product->'variants','[]'::jsonb)) loop
  if nullif(v_var->>'id','') is not null then
   v_variant_id := (v_var->>'id')::uuid;
   update public.product_variants set name=coalesce(nullif(v_var->>'name',''),'Standard'), sku=nullif(trim(v_var->>'sku'),''),
    unit=coalesce(nullif(v_var->>'unit',''),'piece'), barcode=nullif(v_var->>'barcode',''), specifications=coalesce(v_var->'specifications','{}'::jsonb)
    where id=v_variant_id and product_id=v_product_id;
   if not found then raise exception 'Variant does not belong to this product'; end if;
  else
   insert into public.product_variants(product_id,name,sku,unit,barcode,specifications)
   values(v_product_id,coalesce(nullif(v_var->>'name',''),'Standard'),nullif(trim(v_var->>'sku'),''),coalesce(nullif(v_var->>'unit',''),'piece'),nullif(v_var->>'barcode',''),coalesce(v_var->'specifications','{}'::jsonb)) returning id into v_variant_id;
   v_price := nullif(v_var->>'selling_price','')::numeric;
   if v_price is not null and not public.has_permission('price.write') then raise exception 'You do not have permission to set prices'; end if;
   if exists(select 1 from jsonb_array_elements(coalesce(v_var->'stocks','[]'::jsonb)) as st(value) where coalesce(nullif(st.value->>'quantity','')::numeric,0)<>0) and not public.has_permission('stock.adjust') then raise exception 'You do not have permission to set opening stock'; end if;
   if v_price is not null then
    insert into public.variant_prices(variant_id,price_type,selling_price,created_by) values(v_variant_id,'retail',v_price,auth.uid());
    insert into public.price_history(variant_id,price_type,old_price,new_price,changed_by) values(v_variant_id,'retail',null,v_price,auth.uid());
   end if;
   for v_stock in select value from jsonb_array_elements(coalesce(v_var->'stocks','[]'::jsonb)) loop
    if nullif(v_stock->>'quantity','') is not null and (v_stock->>'quantity')::numeric <> 0 then
     insert into public.stock_balances(variant_id,location_id,quantity) values(v_variant_id,(v_stock->>'location_id')::uuid,(v_stock->>'quantity')::numeric);
     insert into public.stock_movements(variant_id,location_id,movement_type,quantity_delta,note,actor_id)
     values(v_variant_id,(v_stock->>'location_id')::uuid,'opening',(v_stock->>'quantity')::numeric,'Opening stock during product setup',auth.uid());
    end if;
   end loop;
  end if;
 end loop;
 insert into public.audit_events(actor_id,action,entity_type,entity_id,after_data)
 values(auth.uid(),'save','product',v_product_id,jsonb_build_object('name',p_product->>'name'));
 return v_product_id;
end;$$;

-- Atomic customer save: customer, normalized phone and tags are committed together.
-- Archive a product without deleting historical sale snapshots or stock history.
create or replace function public.archive_product(p_product_id uuid) returns void
language plpgsql security definer set search_path=public as $$
begin
 if not public.has_permission('catalog.write') then raise exception 'You do not have permission to archive products'; end if;
 update public.products set is_active=false,updated_at=now() where id=p_product_id;
 if not found then raise exception 'Product not found'; end if;
 update public.product_variants set is_active=false where product_id=p_product_id;
 insert into public.audit_events(actor_id,action,entity_type,entity_id)
 values(auth.uid(),'archive','product',p_product_id);
end;$$;

create or replace function public.save_customer(p_customer jsonb) returns uuid
language plpgsql security definer set search_path=public as $$
declare v_customer_id uuid; v_phone text; v_tag uuid;
begin
 if not public.has_permission('customers.write') then raise exception 'You do not have permission to edit customers'; end if;
 if nullif(trim(p_customer->>'name'),'') is null then raise exception 'Customer name is required'; end if;
 v_phone:=regexp_replace(coalesce(p_customer->>'phone',''),'[^0-9]','','g');
 if v_phone<>'' and length(v_phone) not between 10 and 15 then raise exception 'Enter a valid mobile number'; end if;
 if nullif(p_customer->>'id','') is not null then
  v_customer_id:=(p_customer->>'id')::uuid;
  update public.customers set name=trim(p_customer->>'name'),notes=nullif(p_customer->>'notes','') where id=v_customer_id;
  if not found then raise exception 'Customer not found'; end if;
 else
  insert into public.customers(name,notes) values(trim(p_customer->>'name'),nullif(p_customer->>'notes','')) returning id into v_customer_id;
 end if;
 delete from public.customer_phones where customer_id=v_customer_id;
 if v_phone<>'' then
  insert into public.customer_phones(customer_id,phone,is_primary) values(v_customer_id,v_phone,true);
 end if;
 delete from public.customer_tags where customer_id=v_customer_id;
 if jsonb_typeof(p_customer->'tags')='array' then
  for v_tag in select value::text::uuid from jsonb_array_elements_text(p_customer->'tags') loop
   insert into public.customer_tags(customer_id,tag_id) values(v_customer_id,v_tag) on conflict do nothing;
  end loop;
 end if;
 insert into public.audit_events(actor_id,action,entity_type,entity_id,after_data)
 values(auth.uid(),'save','customer',v_customer_id,jsonb_build_object('name',p_customer->>'name'));
 return v_customer_id;
end;$$;

create or replace function public.set_variant_price(p_variant_id uuid,p_price_type text,p_selling_price numeric) returns void
language plpgsql security definer set search_path=public as $$
declare v_old numeric;
begin
 if not public.has_permission('price.write') then raise exception 'You do not have permission to change prices'; end if;
 if p_selling_price<0 or p_selling_price>5000000 then raise exception 'Price is outside the allowed range'; end if;
 select selling_price into v_old from public.variant_prices where variant_id=p_variant_id and price_type=p_price_type and is_current for update;
 update public.variant_prices set is_current=false where variant_id=p_variant_id and price_type=p_price_type and is_current;
 insert into public.variant_prices(variant_id,price_type,selling_price,created_by) values(p_variant_id,p_price_type,p_selling_price,auth.uid());
 insert into public.price_history(variant_id,price_type,old_price,new_price,changed_by) values(p_variant_id,p_price_type,v_old,p_selling_price,auth.uid());
 insert into public.audit_events(actor_id,action,entity_type,entity_id,before_data,after_data)
 values(auth.uid(),'price_change','variant',p_variant_id,jsonb_build_object('price',v_old),jsonb_build_object('price',p_selling_price,'type',p_price_type));
end;$$;

create or replace function public.record_stock_adjustment(p_variant_id uuid,p_location_id uuid,p_delta numeric,p_note text default null) returns numeric
language plpgsql security definer set search_path=public as $$
declare v_qty numeric;
begin
 if not public.has_permission('stock.adjust') then raise exception 'You do not have permission to adjust stock'; end if;
 if p_delta=0 then raise exception 'Enter a non-zero stock adjustment'; end if;
 insert into public.stock_balances(variant_id,location_id,quantity) values(p_variant_id,p_location_id,0) on conflict(variant_id,location_id) do nothing;
 select quantity into v_qty from public.stock_balances where variant_id=p_variant_id and location_id=p_location_id for update;
 if v_qty+p_delta<0 then raise exception 'Insufficient stock. Available: %',v_qty; end if;
 update public.stock_balances set quantity=v_qty+p_delta,updated_at=now() where variant_id=p_variant_id and location_id=p_location_id;
 insert into public.stock_movements(variant_id,location_id,movement_type,quantity_delta,note,actor_id)
 values(p_variant_id,p_location_id,'adjustment',p_delta,p_note,auth.uid());
 insert into public.audit_events(actor_id,action,entity_type,entity_id,after_data)
 values(auth.uid(),'stock_adjustment','variant',p_variant_id,jsonb_build_object('location_id',p_location_id,'delta',p_delta,'note',p_note));
 return v_qty+p_delta;
end;$$;

-- Atomic sale. Prices come from the current database price; stock and bill are committed together.
create or replace function public.complete_sale(
 p_location_id uuid,p_customer_id uuid,p_items jsonb,p_payments jsonb default '[]'::jsonb,
 p_bill_discount numeric default 0,p_idempotency_key uuid default gen_random_uuid()
) returns uuid language plpgsql security definer set search_path=public as $$
declare v_existing uuid; v_item jsonb; v_line jsonb; v_lines jsonb:='[]'::jsonb; v_variant record; v_qty numeric; v_price numeric; v_price_override numeric;
 v_line_discount numeric; v_line_base numeric; v_subtotal numeric:=0; v_line_discounts numeric:=0; v_bill_discount numeric;
 v_tax_rate numeric:=0; v_tax numeric:=0; v_grand numeric:=0; v_paid numeric:=0; v_total_discount numeric:=0;
 v_sale_id uuid; v_num bigint; v_fy text; v_prefix text; v_bill text; v_available numeric; v_net_line numeric; v_line_tax numeric;
begin
 if not public.has_permission('sales.create') then raise exception 'You do not have permission to create sales'; end if;
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'Add at least one item'; end if;
 perform pg_advisory_xact_lock(hashtext(coalesce(p_idempotency_key::text,'sale')));
 select id into v_existing from public.sales where idempotency_key=p_idempotency_key;
 if v_existing is not null then return v_existing; end if;
 if not exists(select 1 from public.locations where id=p_location_id and is_active) then raise exception 'Select a valid stock location'; end if;
 for v_item in select value from jsonb_array_elements(p_items) loop
  v_qty:=nullif(v_item->>'quantity','')::numeric;
  if v_qty is null or v_qty<=0 then raise exception 'Quantity must be greater than zero'; end if;
  select pv.id,pv.name as variant_name,pv.sku,pv.unit,p.name as product_name,pr.selling_price
  into v_variant from public.product_variants pv join public.products p on p.id=pv.product_id
  left join public.variant_prices pr on pr.variant_id=pv.id and pr.price_type='retail' and pr.is_current
  where pv.id=(v_item->>'variant_id')::uuid and pv.is_active and p.is_active;
  if not found then raise exception 'A selected product variant is inactive or missing'; end if;
  if v_variant.selling_price is null then raise exception 'No current retail price set for %',v_variant.product_name; end if;
  if nullif(v_item->>'expected_unit_price','') is not null and abs(v_variant.selling_price-(v_item->>'expected_unit_price')::numeric)>0.005 then raise exception 'Price for % has changed. Refresh this bill before completing it.',v_variant.product_name; end if;
  v_price_override:=nullif(v_item->>'unit_price_override','')::numeric;
  if v_price_override is not null then
   if not public.has_permission('price.write') then raise exception 'You do not have permission to override selling prices'; end if;
   if v_price_override<0 or v_price_override>5000000 then raise exception 'Adjusted price is outside the allowed range'; end if;
  end if;
  v_price:=coalesce(v_price_override,v_variant.selling_price);
  insert into public.stock_balances(variant_id,location_id,quantity) values(v_variant.id,p_location_id,0) on conflict(variant_id,location_id) do nothing;
  select quantity into v_available from public.stock_balances where variant_id=v_variant.id and location_id=p_location_id for update;
  if v_available<(select coalesce(sum((j.value->>'quantity')::numeric),0) from jsonb_array_elements(p_items) as j(value) where j.value->>'variant_id'=v_variant.id::text) then raise exception 'Insufficient stock for %. Available: %',v_variant.product_name,v_available; end if;
  v_line_discount:=coalesce(nullif(v_item->>'discount','')::numeric,0);
  v_line_base:=v_price*v_qty;
  if v_line_discount<0 or v_line_discount>v_line_base then raise exception 'Invalid line discount for %',v_variant.product_name; end if;
  v_subtotal:=v_subtotal+v_line_base; v_line_discounts:=v_line_discounts+v_line_discount;
  v_lines:=v_lines||jsonb_build_array(jsonb_build_object('variant_id',v_variant.id,'product_name',v_variant.product_name,'variant_name',v_variant.variant_name,'sku',v_variant.sku,'unit',v_variant.unit,'quantity',v_qty,'unit_price',v_price,'original_unit_price',v_variant.selling_price,'price_overridden',v_price_override is not null and abs(v_price_override-v_variant.selling_price)>0.005,'line_discount',v_line_discount,'line_base',v_line_base));
 end loop;
 v_bill_discount:=coalesce(p_bill_discount,0);
 if v_bill_discount<0 or v_bill_discount>(v_subtotal-v_line_discounts) then raise exception 'Invalid bill discount'; end if;
 v_total_discount:=v_line_discounts+v_bill_discount;
 select coalesce((value#>>'{}')::numeric,0) into v_tax_rate from public.application_settings where key='tax_rate_percent';
 v_tax_rate:=coalesce(v_tax_rate,0);
 if v_tax_rate<0 or v_tax_rate>100 then raise exception 'Invalid tax rate in settings'; end if;
 v_tax:=0;
 for v_line in select value from jsonb_array_elements(v_lines) loop
  v_net_line:=(v_line->>'line_base')::numeric-(v_line->>'line_discount')::numeric;
  if v_subtotal-v_line_discounts>0 then v_net_line:=v_net_line-(v_bill_discount*(v_net_line/(v_subtotal-v_line_discounts))); end if;
  v_tax:=v_tax+round(v_net_line*v_tax_rate/100,2);
 end loop;
 v_tax:=round(v_tax,2); v_grand:=v_subtotal-v_total_discount+v_tax;
 select coalesce((value#>>'{}'),'CMW') into v_prefix from public.application_settings where key='bill_prefix';
 v_fy:=case when extract(month from current_date)>=4 then to_char(current_date,'YYYY')||'-'||right((extract(year from current_date)::int+1)::text,2) else (extract(year from current_date)::int-1)::text||'-'||right(extract(year from current_date)::text,2) end;
 insert into public.document_sequences(document_type,financial_year,last_number) values('sale',v_fy,1)
 on conflict(document_type,financial_year) do update set last_number=public.document_sequences.last_number+1 returning last_number into v_num;
 v_bill:=coalesce(nullif(v_prefix,''),'CMW')||'/'||v_fy||'/'||lpad(v_num::text,5,'0');
 if jsonb_typeof(coalesce(p_payments,'[]'::jsonb))<>'array' then raise exception 'Payments must be an array'; end if;
 if exists(select 1 from jsonb_array_elements(coalesce(p_payments,'[]'::jsonb)) as pay(value) where coalesce(nullif(pay.value->>'amount','')::numeric,0)<=0) then raise exception 'Payment amounts must be greater than zero'; end if;
 select coalesce(sum((value->>'amount')::numeric),0) into v_paid from jsonb_array_elements(coalesce(p_payments,'[]'::jsonb));
 if v_paid>v_grand then raise exception 'Payment amount cannot exceed bill total'; end if;
 insert into public.sales(bill_number,customer_id,location_id,subtotal,discount_total,tax_rate,tax_total,grand_total,paid_total,payment_status,idempotency_key,created_by)
 values(v_bill,p_customer_id,p_location_id,v_subtotal,v_total_discount,v_tax_rate,v_tax,v_grand,v_paid,
  case when v_paid>=v_grand then 'paid' when v_paid>0 then 'partial' else 'unpaid' end,p_idempotency_key,auth.uid()) returning id into v_sale_id;
 for v_line in select value from jsonb_array_elements(v_lines) loop
  v_net_line:=(v_line->>'line_base')::numeric-(v_line->>'line_discount')::numeric;
  if v_subtotal-v_line_discounts>0 then v_net_line:=v_net_line-(v_bill_discount*(v_net_line/(v_subtotal-v_line_discounts))); end if;
  v_line_tax:=round(v_net_line*v_tax_rate/100,2);
  insert into public.sale_lines(sale_id,variant_id,product_name_snapshot,variant_name_snapshot,sku_snapshot,unit_snapshot,quantity,unit_price,discount,tax_rate,line_total)
  values(v_sale_id,(v_line->>'variant_id')::uuid,v_line->>'product_name',v_line->>'variant_name',v_line->>'sku',v_line->>'unit',
   (v_line->>'quantity')::numeric,(v_line->>'unit_price')::numeric,(v_line->>'line_discount')::numeric+case when v_subtotal-v_line_discounts>0 then v_bill_discount*((v_line->>'line_base')::numeric-(v_line->>'line_discount')::numeric)/(v_subtotal-v_line_discounts) else 0 end,
   v_tax_rate,v_net_line+v_line_tax);
  update public.stock_balances set quantity=quantity-(v_line->>'quantity')::numeric,updated_at=now()
   where variant_id=(v_line->>'variant_id')::uuid and location_id=p_location_id;
  insert into public.stock_movements(variant_id,location_id,movement_type,quantity_delta,reference_type,reference_id,note,actor_id)
  values((v_line->>'variant_id')::uuid,p_location_id,'sale',-((v_line->>'quantity')::numeric),'sale',v_sale_id,v_bill,auth.uid());
  if coalesce((v_line->>'price_overridden')::boolean,false) then
   insert into public.audit_events(actor_id,action,entity_type,entity_id,before_data,after_data)
   values(auth.uid(),'price_override','sale_price_override',v_sale_id,
    jsonb_build_object('variant_id',(v_line->>'variant_id')::uuid,'original_price',(v_line->>'original_unit_price')::numeric),
    jsonb_build_object('sale_id',v_sale_id,'bill_number',v_bill,'variant_id',(v_line->>'variant_id')::uuid,
     'original_price',(v_line->>'original_unit_price')::numeric,'adjusted_price',(v_line->>'unit_price')::numeric,
     'quantity',(v_line->>'quantity')::numeric));
  end if;
 end loop;
 for v_item in select value from jsonb_array_elements(coalesce(p_payments,'[]'::jsonb)) loop
  if (v_item->>'amount')::numeric>0 then
   insert into public.payments(sale_id,method,amount,reference,received_by)
   values(v_sale_id,coalesce(nullif(v_item->>'method',''),'Cash'),(v_item->>'amount')::numeric,nullif(v_item->>'reference',''),auth.uid());
  end if;
 end loop;
 insert into public.audit_events(actor_id,action,entity_type,entity_id,after_data)
 values(auth.uid(),'complete','sale',v_sale_id,jsonb_build_object('bill_number',v_bill,'grand_total',v_grand));
 return v_sale_id;
end;$$;

-- Collect a later payment against an outstanding completed bill.
create or replace function public.record_sale_payment(p_sale_id uuid,p_method text,p_amount numeric,p_reference text default null) returns void
language plpgsql security definer set search_path=public as $$
declare v_sale public.sales%rowtype;
begin
 if not public.has_permission('sales.collect') then raise exception 'You do not have permission to collect payments'; end if;
 if p_amount is null or p_amount<=0 then raise exception 'Payment amount must be greater than zero'; end if;
 select * into v_sale from public.sales where id=p_sale_id for update;
 if not found or v_sale.status<>'completed' then raise exception 'Completed bill not found'; end if;
 if v_sale.paid_total+p_amount>v_sale.grand_total then raise exception 'Payment exceeds the outstanding balance'; end if;
 insert into public.payments(sale_id,method,amount,reference,received_by)
 values(p_sale_id,coalesce(nullif(p_method,''),'Cash'),p_amount,nullif(p_reference,''),auth.uid());
 update public.sales set paid_total=paid_total+p_amount,
  payment_status=case when paid_total+p_amount>=grand_total then 'paid' else 'partial' end
  where id=p_sale_id;
 insert into public.audit_events(actor_id,action,entity_type,entity_id,after_data)
 values(auth.uid(),'collect_payment','sale',p_sale_id,jsonb_build_object('amount',p_amount,'method',p_method,'reference',p_reference));
end;$$;

create or replace function public.create_stock_transfer(p_source_location_id uuid,p_destination_location_id uuid,p_lines jsonb,p_note text default null) returns uuid
language plpgsql security definer set search_path=public as $$
declare v_id uuid; v_item jsonb;
begin
 if not public.has_permission('stock.transfer') then raise exception 'You do not have permission to create transfers'; end if;
 if p_source_location_id=p_destination_location_id then raise exception 'Source and destination must be different'; end if;
 if jsonb_typeof(p_lines)<>'array' or jsonb_array_length(p_lines)=0 then raise exception 'Add transfer items'; end if;
 insert into public.stock_transfers(source_location_id,destination_location_id,note,created_by) values(p_source_location_id,p_destination_location_id,p_note,auth.uid()) returning id into v_id;
 for v_item in select value from jsonb_array_elements(p_lines) loop
  insert into public.stock_transfer_lines(transfer_id,variant_id,quantity) values(v_id,(v_item->>'variant_id')::uuid,(v_item->>'quantity')::numeric);
 end loop;
 return v_id;
end;$$;
create or replace function public.dispatch_stock_transfer(p_transfer_id uuid) returns void
language plpgsql security definer set search_path=public as $$
declare v_t public.stock_transfers%rowtype; v_l record; v_qty numeric;
begin
 if not public.has_permission('stock.transfer') then raise exception 'You do not have permission to dispatch transfers'; end if;
 select * into v_t from public.stock_transfers where id=p_transfer_id for update;
 if not found or v_t.status<>'draft' then raise exception 'Only draft transfers can be dispatched'; end if;
 for v_l in select * from public.stock_transfer_lines where transfer_id=p_transfer_id order by variant_id loop
  insert into public.stock_balances(variant_id,location_id,quantity) values(v_l.variant_id,v_t.source_location_id,0) on conflict(variant_id,location_id) do nothing;
  select quantity into v_qty from public.stock_balances where variant_id=v_l.variant_id and location_id=v_t.source_location_id for update;
  if v_qty<v_l.quantity then raise exception 'Insufficient stock for one of the transfer items'; end if;
  update public.stock_balances set quantity=quantity-v_l.quantity,updated_at=now() where variant_id=v_l.variant_id and location_id=v_t.source_location_id;
  insert into public.stock_movements(variant_id,location_id,movement_type,quantity_delta,reference_type,reference_id,note,actor_id)
  values(v_l.variant_id,v_t.source_location_id,'transfer_out',-v_l.quantity,'transfer',p_transfer_id,v_t.note,auth.uid());
 end loop;
 update public.stock_transfers set status='dispatched',dispatched_at=now() where id=p_transfer_id;
 insert into public.audit_events(actor_id,action,entity_type,entity_id) values(auth.uid(),'dispatch','stock_transfer',p_transfer_id);
end;$$;
create or replace function public.receive_stock_transfer(p_transfer_id uuid) returns void
language plpgsql security definer set search_path=public as $$
declare v_t public.stock_transfers%rowtype; v_l record;
begin
 if not public.has_permission('stock.transfer') then raise exception 'You do not have permission to receive transfers'; end if;
 select * into v_t from public.stock_transfers where id=p_transfer_id for update;
 if not found or v_t.status<>'dispatched' then raise exception 'Only dispatched transfers can be received'; end if;
 for v_l in select * from public.stock_transfer_lines where transfer_id=p_transfer_id loop
  insert into public.stock_balances(variant_id,location_id,quantity) values(v_l.variant_id,v_t.destination_location_id,0)
   on conflict(variant_id,location_id) do update set quantity=public.stock_balances.quantity+excluded.quantity,updated_at=now();
  insert into public.stock_movements(variant_id,location_id,movement_type,quantity_delta,reference_type,reference_id,note,actor_id)
  values(v_l.variant_id,v_t.destination_location_id,'transfer_in',v_l.quantity,'transfer',p_transfer_id,v_t.note,auth.uid());
 end loop;
 update public.stock_transfers set status='received',received_at=now() where id=p_transfer_id;
 insert into public.audit_events(actor_id,action,entity_type,entity_id) values(auth.uid(),'receive','stock_transfer',p_transfer_id);
end;$$;

create or replace function public.create_purchase_request(p_supplier_id uuid,p_location_id uuid,p_lines jsonb,p_note text default null) returns uuid
language plpgsql security definer set search_path=public as $$
declare v_id uuid; v_item jsonb;
begin
 if not public.has_permission('purchases.write') then raise exception 'You do not have permission to create purchases'; end if;
 if jsonb_typeof(p_lines)<>'array' or jsonb_array_length(p_lines)=0 then raise exception 'Add at least one purchase item'; end if;
 if not exists(select 1 from public.locations where id=p_location_id and is_active) then raise exception 'Choose a valid destination location'; end if;
 insert into public.purchase_requests(supplier_id,destination_location_id,status,note,created_by)
 values(p_supplier_id,p_location_id,'ordered',p_note,auth.uid()) returning id into v_id;
 for v_item in select value from jsonb_array_elements(p_lines) loop
  if coalesce((v_item->>'quantity')::numeric,0)<=0 then raise exception 'Purchase quantities must be positive'; end if;
  insert into public.purchase_lines(purchase_request_id,variant_id,quantity,unit_cost)
  values(v_id,(v_item->>'variant_id')::uuid,(v_item->>'quantity')::numeric,nullif(v_item->>'unit_cost','')::numeric);
 end loop;
 insert into public.audit_events(actor_id,action,entity_type,entity_id,after_data)
 values(auth.uid(),'create','purchase',v_id,jsonb_build_object('lines',jsonb_array_length(p_lines)));
 return v_id;
end;$$;

create or replace function public.receive_purchase(p_purchase_id uuid) returns void
language plpgsql security definer set search_path=public as $$
declare v_p public.purchase_requests%rowtype; v_l record;
begin
 if not public.has_permission('purchases.receive') then raise exception 'You do not have permission to receive purchases'; end if;
 select * into v_p from public.purchase_requests where id=p_purchase_id for update;
 if not found or v_p.status<>'ordered' then raise exception 'Only ordered purchases can be received'; end if;
 for v_l in select * from public.purchase_lines where purchase_request_id=p_purchase_id loop
  insert into public.stock_balances(variant_id,location_id,quantity) values(v_l.variant_id,v_p.destination_location_id,0)
   on conflict(variant_id,location_id) do update set quantity=public.stock_balances.quantity+excluded.quantity,updated_at=now();
  insert into public.stock_movements(variant_id,location_id,movement_type,quantity_delta,reference_type,reference_id,note,actor_id)
  values(v_l.variant_id,v_p.destination_location_id,'purchase',v_l.quantity,'purchase',p_purchase_id,v_p.note,auth.uid());
 end loop;
 update public.purchase_requests set status='received',received_at=now() where id=p_purchase_id;
 insert into public.audit_events(actor_id,action,entity_type,entity_id) values(auth.uid(),'receive','purchase',p_purchase_id);
end;$$;

create or replace function public.add_shop_member(p_user_id uuid,p_display_name text,p_role_name text) returns void
language plpgsql security definer set search_path=public as $$
declare v_role uuid;
begin
 if not public.has_permission('team.manage') then raise exception 'Only an owner can manage workers'; end if;
 select id into v_role from public.roles where name=p_role_name;
 if v_role is null or p_role_name='owner' then raise exception 'Choose a valid non-owner role'; end if;
 if not exists(select 1 from auth.users where id=p_user_id) then raise exception 'Create/invite this user in Supabase Authentication first'; end if;
 insert into public.profiles(id,display_name) values(p_user_id,coalesce(p_display_name,'')) on conflict(id) do update set display_name=excluded.display_name;
 insert into public.shop_memberships(user_id,role_id,is_active) values(p_user_id,v_role,true)
 on conflict(user_id) do update set role_id=excluded.role_id,is_active=true;
 insert into public.audit_events(actor_id,action,entity_type,entity_id,after_data) values(auth.uid(),'add_member','shop_membership',p_user_id,jsonb_build_object('role',p_role_name));
end;$$;
create or replace function public.set_member_active(p_user_id uuid,p_active boolean) returns void
language plpgsql security definer set search_path=public as $$
begin
 if not public.has_permission('team.manage') then raise exception 'Only an owner can manage workers'; end if;
 if p_user_id=auth.uid() then raise exception 'You cannot deactivate your own account'; end if;
 update public.shop_memberships set is_active=p_active where user_id=p_user_id;
 if not found then raise exception 'Worker not found'; end if;
end;$$;

-- Basic profile row creation for newly registered Auth users.
create or replace function public.handle_new_auth_user() returns trigger language plpgsql security definer set search_path=public as $$
begin
 insert into public.profiles(id,display_name) values(new.id,coalesce(new.raw_user_meta_data->>'display_name','')) on conflict(id) do nothing;
 return new;
end;$$;
drop trigger if exists on_auth_user_created_profile on auth.users;
create trigger on_auth_user_created_profile after insert on auth.users for each row execute function public.handle_new_auth_user();

-- RLS: all operational data is private to active shop members. Writes are permission-gated.
do $$ declare t text; begin
 foreach t in array array['profiles','audit_events','roles','permissions','role_permissions','shop_memberships','categories','products','product_variants','product_images','tag_groups','tags','product_tags','customers','customer_phones','customer_tags','suppliers','variant_prices','price_history','locations','stock_balances','stock_movements','stock_targets','stock_transfers','stock_transfer_lines','purchase_requests','purchase_lines','sales','sale_lines','payments','application_settings','document_sequences'] loop
  execute format('alter table public.%I enable row level security',t);
 end loop;
end $$;
-- Read policies are safe because the helper is SECURITY DEFINER.
do $$ declare t text; begin
 foreach t in array array['roles','permissions','role_permissions','shop_memberships','categories','products','product_variants','product_images','tag_groups','tags','product_tags','customers','customer_phones','customer_tags','suppliers','variant_prices','price_history','locations','stock_balances','stock_movements','stock_targets','stock_transfers','stock_transfer_lines','purchase_requests','purchase_lines','sales','sale_lines','payments','application_settings','document_sequences'] loop
  execute format('drop policy if exists member_read on public.%I',t);
  execute format('create policy member_read on public.%I for select to authenticated using (public.is_shop_member())',t);
 end loop;
end $$;
drop policy if exists member_read on public.audit_events;
drop policy if exists audit_read on public.audit_events;
create policy audit_read on public.audit_events for select to authenticated using (public.has_permission('reports.read') or public.has_permission('team.manage'));
drop policy if exists profile_read on public.profiles;
create policy profile_read on public.profiles for select to authenticated using (public.is_shop_member());
drop policy if exists profile_update_self on public.profiles;
create policy profile_update_self on public.profiles for update to authenticated using(id=auth.uid()) with check(id=auth.uid());

-- Direct-write permissions. Stock, sales, price changes and transfer state only change via RPCs.
do $$ declare t text; begin
 foreach t in array array['categories','products','product_variants','product_images','tag_groups','tags','product_tags'] loop
  execute format('drop policy if exists catalog_manage on public.%I',t);
  execute format('create policy catalog_manage on public.%I for all to authenticated using(public.has_permission(''catalog.write'')) with check(public.has_permission(''catalog.write''))',t);
 end loop;
 foreach t in array array['customers','customer_phones','customer_tags'] loop
  execute format('drop policy if exists customers_manage on public.%I',t);
  execute format('create policy customers_manage on public.%I for all to authenticated using(public.has_permission(''customers.write'')) with check(public.has_permission(''customers.write''))',t);
 end loop;
 foreach t in array array['suppliers','purchase_requests','purchase_lines'] loop
  execute format('drop policy if exists purchases_manage on public.%I',t);
  execute format('create policy purchases_manage on public.%I for all to authenticated using(public.has_permission(''purchases.write'')) with check(public.has_permission(''purchases.write''))',t);
 end loop;
end $$;
drop policy if exists stock_targets_manage on public.stock_targets;
create policy stock_targets_manage on public.stock_targets for all to authenticated using(public.has_permission('stock.adjust')) with check(public.has_permission('stock.adjust'));
drop policy if exists settings_manage on public.application_settings;
create policy settings_manage on public.application_settings for all to authenticated using(public.has_permission('settings.write')) with check(public.has_permission('settings.write'));
drop policy if exists locations_manage on public.locations;
create policy locations_manage on public.locations for all to authenticated using(public.has_permission('settings.write')) with check(public.has_permission('settings.write'));

-- Enable Supabase Realtime for the shop tables when the default publication exists.
-- Updates are still protected by the table RLS policies above.
do $$ declare t text; begin
 if exists(select 1 from pg_publication where pubname='supabase_realtime') then
  foreach t in array array['categories','products','product_variants','product_images','product_tags','tag_groups','tags','variant_prices','customers','customer_phones','customer_tags','locations','stock_balances','stock_movements','stock_targets','stock_transfers','stock_transfer_lines','purchase_requests','purchase_lines','sales','sale_lines','payments','shop_memberships','application_settings'] loop
   if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename=t) then
    execute format('alter publication supabase_realtime add table public.%I',t);
   end if;
  end loop;
 end if;
end $$;

-- Storage: product photographs are public-read; only catalog editors can upload/manage.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('product-images','product-images',true,5242880,array['image/jpeg','image/png','image/webp'])
on conflict(id) do update set public=true,file_size_limit=5242880,allowed_mime_types=array['image/jpeg','image/png','image/webp'];
drop policy if exists product_images_public_read on storage.objects;
create policy product_images_public_read on storage.objects for select using(bucket_id='product-images');
drop policy if exists product_images_editor_insert on storage.objects;
create policy product_images_editor_insert on storage.objects for insert to authenticated with check(bucket_id='product-images' and public.has_permission('catalog.write'));
drop policy if exists product_images_editor_update on storage.objects;
create policy product_images_editor_update on storage.objects for update to authenticated using(bucket_id='product-images' and public.has_permission('catalog.write')) with check(bucket_id='product-images' and public.has_permission('catalog.write'));
drop policy if exists product_images_editor_delete on storage.objects;
create policy product_images_editor_delete on storage.objects for delete to authenticated using(bucket_id='product-images' and public.has_permission('catalog.write'));

-- Remove PostgreSQL's default PUBLIC function execution grants; re-grant only intended Authenticated calls below.
revoke all on function public.is_shop_member() from public;
revoke all on function public.has_permission(text) from public;
revoke all on function public.current_permissions() from public;
revoke all on function public.save_product(jsonb) from public;
revoke all on function public.archive_product(uuid) from public;
revoke all on function public.set_variant_price(uuid,text,numeric) from public;
revoke all on function public.save_customer(jsonb) from public;
revoke all on function public.record_stock_adjustment(uuid,uuid,numeric,text) from public;
revoke all on function public.complete_sale(uuid,uuid,jsonb,jsonb,numeric,uuid) from public;
revoke all on function public.record_sale_payment(uuid,text,numeric,text) from public;
revoke all on function public.create_stock_transfer(uuid,uuid,jsonb,text) from public;
revoke all on function public.dispatch_stock_transfer(uuid) from public;
revoke all on function public.receive_stock_transfer(uuid) from public;
revoke all on function public.receive_purchase(uuid) from public;
revoke all on function public.create_purchase_request(uuid,uuid,jsonb,text) from public;
revoke all on function public.add_shop_member(uuid,text,text) from public;
revoke all on function public.set_member_active(uuid,boolean) from public;
revoke all on function public.handle_new_auth_user() from public;

-- Least-privilege table access. RLS policies then decide which records are visible/writable.
grant usage on schema public to authenticated;
grant select on all tables in schema public to authenticated;
grant insert,update,delete on public.categories,public.product_images,public.tag_groups,public.tags to authenticated;
grant insert,update,delete on public.suppliers to authenticated;
grant insert,update,delete on public.stock_targets,public.application_settings,public.locations to authenticated;
grant execute on function public.is_shop_member() to authenticated;
grant execute on function public.has_permission(text) to authenticated;
grant execute on function public.current_permissions() to authenticated;
grant execute on function public.save_product(jsonb) to authenticated;
grant execute on function public.archive_product(uuid) to authenticated;
grant execute on function public.set_variant_price(uuid,text,numeric) to authenticated;
grant execute on function public.save_customer(jsonb) to authenticated;
grant execute on function public.record_stock_adjustment(uuid,uuid,numeric,text) to authenticated;
grant execute on function public.complete_sale(uuid,uuid,jsonb,jsonb,numeric,uuid) to authenticated;
grant execute on function public.record_sale_payment(uuid,text,numeric,text) to authenticated;
grant execute on function public.create_stock_transfer(uuid,uuid,jsonb,text) to authenticated;
grant execute on function public.dispatch_stock_transfer(uuid) to authenticated;
grant execute on function public.receive_stock_transfer(uuid) to authenticated;
grant execute on function public.receive_purchase(uuid) to authenticated;
grant execute on function public.create_purchase_request(uuid,uuid,jsonb,text) to authenticated;
grant execute on function public.add_shop_member(uuid,text,text) to authenticated;
grant execute on function public.set_member_active(uuid,boolean) to authenticated;

-- Bootstrap the first owner after creating their Auth user. Replace the UUID and run separately:
-- insert into public.profiles(id,display_name) values('AUTH-USER-UUID','Shop Owner') on conflict(id) do nothing;
-- insert into public.shop_memberships(user_id,role_id,is_active) select 'AUTH-USER-UUID',id,true from public.roles where name='owner' on conflict(user_id) do update set role_id=excluded.role_id,is_active=true;
