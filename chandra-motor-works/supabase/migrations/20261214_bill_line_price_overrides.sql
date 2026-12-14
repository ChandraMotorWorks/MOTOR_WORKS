-- Allows permission-checked, transaction-only selling-price overrides on individual sale lines.
-- Existing tables, UUID relationships, stock calculations, tax calculations and sale-line snapshots are preserved.
-- Apply once to an existing Supabase project after the 20261213 migration.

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


-- Function signature is unchanged; retain the established authenticated grant.
revoke all on function public.complete_sale(uuid,uuid,jsonb,jsonb,numeric,uuid) from public;
grant execute on function public.complete_sale(uuid,uuid,jsonb,jsonb,numeric,uuid) to authenticated;
