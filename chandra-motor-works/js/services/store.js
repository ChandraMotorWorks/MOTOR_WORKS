import { getSupabase, isDemoMode } from '../supabase-client.js';

const KEY='cmw-demo-data-v3';
const uid=()=>crypto.randomUUID();
const today=()=>new Date().toISOString();
const num=v=>Number(v||0);
const cleanPhone=v=>String(v||'').replace(/\D/g,'').slice(-15);
const defaultState=()=>{
 const locations=[{id:'loc-main',name:'Main Shop',is_active:true},{id:'loc-godown',name:'Godown',is_active:true}];
 const category=[{id:'cat-mech',name:'Mechanical Parts',parent_id:null,is_active:true},{id:'cat-elec',name:'Electrical',parent_id:null,is_active:true},{id:'cat-agri',name:'Agricultural Equipment',parent_id:null,is_active:true}];
 const tags=[{id:'tag-fast',name:'Fast Moving',group_id:'tg-movement',group_name:'Movement',color:'#0f766e',is_active:true},{id:'tag-agri',name:'Agriculture',group_id:'tg-use',group_name:'Application',color:'#b45309',is_active:true},{id:'tag-priority',name:'Keep in Stock',group_id:'tg-priority',group_name:'Priority',color:'#475569',is_active:true}];
 const tag_groups=[{id:'tg-movement',name:'Movement',is_active:true},{id:'tg-use',name:'Application',is_active:true},{id:'tg-priority',name:'Priority',is_active:true}];
 const products=[
  {id:'prd-demo-1',name:'Demo Bearing',sku:'DEMO-BRG',description:'Sample catalogue item — replace with your real shop items.',category_id:'cat-mech',category_name:'Mechanical Parts',is_active:true,tags:['tag-fast'],image_url:'',created_at:today(),variants:[{id:'var-demo-1',name:'Standard',sku:'DEMO-BRG-01',unit:'piece',barcode:'',specifications:{Size:'Demo'},price:120,stocks:[{location_id:'loc-main',quantity:12},{location_id:'loc-godown',quantity:20}]}]},
  {id:'prd-demo-2',name:'Demo PVC Elbow',sku:'DEMO-PVC',description:'Sample only.',category_id:'cat-mech',category_name:'Mechanical Parts',is_active:true,tags:['tag-agri'],image_url:'',created_at:today(),variants:[{id:'var-demo-2',name:'1 inch',sku:'DEMO-PVC-1',unit:'piece',specifications:{Size:'1 inch'},price:18,stocks:[{location_id:'loc-main',quantity:40},{location_id:'loc-godown',quantity:100}]},{id:'var-demo-3',name:'2 inch',sku:'DEMO-PVC-2',unit:'piece',specifications:{Size:'2 inch'},price:30,stocks:[{location_id:'loc-main',quantity:8},{location_id:'loc-godown',quantity:40}]}]},
  {id:'prd-demo-3',name:'Demo Cable',sku:'DEMO-CBL',description:'Sample only.',category_id:'cat-elec',category_name:'Electrical',is_active:true,tags:['tag-fast'],image_url:'',created_at:today(),variants:[{id:'var-demo-4',name:'Per metre',sku:'DEMO-CBL-M',unit:'metre',specifications:{Length:'By metre'},price:55,stocks:[{location_id:'loc-main',quantity:75},{location_id:'loc-godown',quantity:100}]}]}
 ];
 return {locations,categories:category,tags,tag_groups,products,movements:[],customers:[{id:'cus-demo-1',name:'Walk-in Regular',notes:'Demo customer',phones:['9876543210'],tags:[],is_active:true,created_at:today()}],sales:[],transfers:[],purchases:[],suppliers:[],targets:[],workers:[{user_id:'demo-owner',display_name:'Demo Owner',role:'owner',is_active:true}],settings:{shop_name:'Chandra Motor Works',shop_address:'',shop_phone:'',gstin:'',tax_rate_percent:0,bill_prefix:'CMW',receipt_footer:'Thank you. Visit again.'},audit:[]};
};
function read(){try{const raw=localStorage.getItem(KEY);return raw?JSON.parse(raw):null}catch{return null}}
function state(){let s=read();if(!s){s=defaultState();write(s)}return s}
function write(s){localStorage.setItem(KEY,JSON.stringify(s));window.dispatchEvent(new CustomEvent('cmw-data-change'))}
function movement(s,variant_id,location_id,movement_type,quantity_delta,note='',reference_type=null,reference_id=null){s.movements=s.movements||[];s.movements.unshift({id:uid(),variant_id,location_id,movement_type,quantity_delta:Number(quantity_delta),note,reference_type,reference_id,created_at:today()});}
function audit(s,action,entity,id,detail={}){s.audit.unshift({id:uid(),action,entity,entity_id:id,detail,created_at:today(),actor_id:'demo-owner',actor:'Demo Owner'});s.audit=s.audit.slice(0,300)}
function requireDemo(){if(!isDemoMode())throw new Error('This action is only available in Demo Mode.')}
async function client(){const c=await getSupabase();if(!c)throw new Error('Supabase is not configured.');return c}
function priceOf(v){return num(v.price ?? v.variant_prices?.find?.(p=>p.is_current)?.selling_price)}
function normalizeProduct(p){const cat=p.categories?.name||p.category_name||'';return {...p,category_name:cat,image_url:p.image_url||'',tags:(p.product_tags||[]).map(t=>t.tags?.id||t.tag_id).filter(Boolean),variants:(p.product_variants||p.variants||[]).filter(v=>v.is_active!==false).map(v=>({...v,price:priceOf(v),stocks:(v.stock_balances||v.stocks||[]).map(x=>({location_id:x.location_id,quantity:num(x.quantity)}))}))}}

export async function getSession(){if(isDemoMode())return {user:{id:'demo-owner',email:'owner@demo.local',user_metadata:{display_name:'Demo Owner'}}};const c=await client();const {data,error}=await c.auth.getSession();if(error)throw error;return data.session}
export async function signIn(email,password){if(isDemoMode()){if(!email||!password)throw new Error('Enter any email and password to enter demo mode.');return getSession()}const c=await client();const {data,error}=await c.auth.signInWithPassword({email,password});if(error)throw error;return data.session}
export async function signOut(){if(isDemoMode())return;const c=await client();const {error}=await c.auth.signOut();if(error)throw error}
export async function getPermissions(){if(isDemoMode())return ['catalog.read','catalog.write','price.write','stock.read','stock.adjust','stock.transfer','sales.create','sales.read','sales.collect','customers.write','purchases.write','purchases.receive','reports.read','team.manage','settings.write'];const c=await client();const {data,error}=await c.rpc('current_permissions');if(error)throw error;return data||[]}

export async function listLocations(){if(isDemoMode())return state().locations.filter(x=>x.is_active);const c=await client();const {data,error}=await c.from('locations').select('*').eq('is_active',true).order('name');if(error)throw error;return data||[]}
export async function listCategories(){if(isDemoMode())return state().categories.filter(x=>x.is_active).sort((a,b)=>a.name.localeCompare(b.name));const c=await client();const {data,error}=await c.from('categories').select('*').eq('is_active',true).order('name');if(error)throw error;return data||[]}
export async function saveCategory(v){if(isDemoMode()){const s=state();const row={id:v.id||uid(),name:v.name.trim(),parent_id:v.parent_id||null,is_active:true};const i=s.categories.findIndex(x=>x.id===row.id);if(i>=0)s.categories[i]=row;else s.categories.push(row);audit(s,'save','category',row.id,row);write(s);return row}const c=await client();const payload={name:v.name.trim(),parent_id:v.parent_id||null};const q=v.id?c.from('categories').update(payload).eq('id',v.id):c.from('categories').insert(payload);const {data,error}=await q.select().single();if(error)throw error;return data}
export async function listTags(){if(isDemoMode())return state().tags.filter(x=>x.is_active).map(t=>({...t,group_name:state().tag_groups.find(g=>g.id===t.group_id)?.name||''}));const c=await client();const {data,error}=await c.from('tags').select('id,name,group_id,color,is_active,tag_groups(name)').eq('is_active',true).order('name');if(error)throw error;return (data||[]).map(t=>({...t,group_name:t.tag_groups?.name||''}))}
export async function listTagGroups(){if(isDemoMode())return state().tag_groups;const c=await client();const {data,error}=await c.from('tag_groups').select('*').eq('is_active',true).order('name');if(error)throw error;return data||[]}
export async function saveTagGroup(v){if(isDemoMode()){const s=state();const r={id:v.id||uid(),name:v.name.trim(),description:v.description||'',is_active:true};s.tag_groups.push(r);audit(s,'create','tag_group',r.id,r);write(s);return r}const c=await client();const {data,error}=await c.from('tag_groups').insert({name:v.name.trim(),description:v.description||null}).select().single();if(error)throw error;return data}
export async function saveTag(v){if(isDemoMode()){const s=state();const r={id:v.id||uid(),name:v.name.trim(),group_id:v.group_id||null,color:v.color||'#64748b',is_active:true};s.tags.push(r);audit(s,'create','tag',r.id,r);write(s);return r}const c=await client();const {data,error}=await c.from('tags').insert({name:v.name.trim(),group_id:v.group_id||null,color:v.color||'#64748b'}).select().single();if(error)throw error;return data}
export async function listProducts({includeArchived=false}={}){if(isDemoMode())return state().products.filter(p=>includeArchived||p.is_active).map(p=>normalizeProduct(p)).sort((a,b)=>a.name.localeCompare(b.name));const c=await client();let q=c.from('products').select('id,name,sku,description,category_id,is_active,created_at,categories(name),product_images(storage_path,sort_order,created_at),product_tags(tag_id),product_variants(id,name,sku,unit,barcode,specifications,is_active,variant_prices(selling_price,price_type,is_current),stock_balances(quantity,location_id))').order('name');if(!includeArchived)q=q.eq('is_active',true);const {data,error}=await q;if(error)throw error;const rows=data||[];return rows.map(p=>{const primaryImage=[...(p.product_images||[])].sort((a,b)=>Number(a.sort_order||0)-Number(b.sort_order||0)||String(a.created_at||'').localeCompare(String(b.created_at||'')))[0];return {...normalizeProduct(p),image_url:primaryImage?.storage_path?c.storage.from('product-images').getPublicUrl(primaryImage.storage_path).data.publicUrl:'',tags:(p.product_tags||[]).map(pt=>pt.tag_id)}})}
export async function saveProduct(v){if(isDemoMode()){const s=state();let p=s.products.find(x=>x.id===v.id);const id=v.id||uid();const variants=(v.variants||[]).map((x,idx)=>{const old=p?.variants?.find(z=>z.id===x.id);const variant={id:x.id||uid(),name:x.name||'Standard',sku:x.sku||'',unit:x.unit||'piece',barcode:x.barcode||'',specifications:x.specifications||{},price:x.selling_price!==''&&x.selling_price!=null?num(x.selling_price):num(old?.price),stocks:old?.stocks||[]};if(!old){for(const st of (x.stocks||[])){const qty=num(st.quantity);if(qty){variant.stocks.push({location_id:st.location_id,quantity:qty});movement(s,variant.id,st.location_id,'opening',qty,'Opening stock during product setup')}}}return variant});const row={...(p||{}),id,name:v.name.trim(),sku:v.sku||'',description:v.description||'',category_id:v.category_id||null,category_name:s.categories.find(x=>x.id===v.category_id)?.name||'',is_active:true,tags:v.tags||[],image_url:v.image_url||p?.image_url||'',variants,created_at:p?.created_at||today()};if(p){s.products=s.products.map(x=>x.id===id?row:x)}else s.products.push(row);audit(s,p?'update':'create','product',id,{name:row.name});write(s);return row}const c=await client();const {data,error}=await c.rpc('save_product',{p_product:{id:v.id||null,name:v.name.trim(),sku:v.sku||null,description:v.description||null,category_id:v.category_id||null,tags:v.tags||[],variants:(v.variants||[]).map(x=>({id:x.id||null,name:x.name||'Standard',sku:x.sku||null,unit:x.unit||'piece',barcode:x.barcode||null,specifications:x.specifications||{},selling_price:x.selling_price===''||x.selling_price==null?null:num(x.selling_price),stocks:x.stocks||[]}))}});if(error)throw error;if(v.image_file){const {data:existingImages,error:imagesError}=await c.from('product_images').select('id,storage_path').eq('product_id',data).order('sort_order',{ascending:true}).order('created_at',{ascending:true});if(imagesError)throw imagesError;const path=await uploadImage(v.image_file,data);const primary=existingImages?.[0];if(primary){const {error:replaceError}=await c.from('product_images').update({storage_path:path,alt_text:v.name}).eq('id',primary.id);if(replaceError){await c.storage.from('product-images').remove([path]);throw replaceError}if(primary.storage_path&&primary.storage_path!==path)await c.storage.from('product-images').remove([primary.storage_path])}else{const {error:insertError}=await c.from('product_images').insert({product_id:data,storage_path:path,alt_text:v.name,sort_order:0});if(insertError){await c.storage.from('product-images').remove([path]);throw insertError}}}return data}
export async function archiveProduct(id){if(isDemoMode()){const s=state();const p=s.products.find(x=>x.id===id);if(p)p.is_active=false;audit(s,'archive','product',id);write(s);return}const c=await client();const {error}=await c.rpc('archive_product',{p_product_id:id});if(error)throw error}
export async function uploadImage(file,productId){if(!file)return null;if(isDemoMode()){if(file.size>1200000)throw new Error('Demo mode image limit is 1.2 MB. Use Supabase mode for full-size images.');return await new Promise((resolve,reject)=>{const r=new FileReader();r.onload=()=>resolve(r.result);r.onerror=reject;r.readAsDataURL(file)})}const c=await client();const ext=(file.name.split('.').pop()||'jpg').toLowerCase().replace(/[^a-z0-9]/g,'');const path=`${productId||'new'}/${uid()}.${ext}`;const {error}=await c.storage.from('product-images').upload(path,file,{upsert:false,contentType:file.type||'image/jpeg'});if(error)throw error;return path}
export async function setPrice(variantId,price,priceType='retail'){if(isDemoMode()){const s=state();for(const p of s.products){const v=p.variants.find(x=>x.id===variantId);if(v){const old=v.price;v.price=num(price);audit(s,'price_change','variant',variantId,{old,new:v.price});write(s);return}}throw new Error('Variant not found')}const c=await client();const {error}=await c.rpc('set_variant_price',{p_variant_id:variantId,p_price_type:priceType,p_selling_price:num(price)});if(error)throw error}
export async function getPriceHistory(variantId){if(isDemoMode())return state().audit.filter(x=>x.entity_id===variantId&&x.action==='price_change');const c=await client();const {data,error}=await c.from('price_history').select('*').eq('variant_id',variantId).order('changed_at',{ascending:false}).limit(50);if(error)throw error;return data||[]}

export async function listCustomers(){if(isDemoMode())return state().customers.filter(x=>x.is_active);const c=await client();const {data,error}=await c.from('customers').select('id,name,notes,is_active,created_at,customer_phones(phone,is_primary),customer_tags(tag_id)').eq('is_active',true).order('name');if(error)throw error;return (data||[]).map(x=>({...x,phones:(x.customer_phones||[]).map(p=>p.phone),tags:(x.customer_tags||[]).map(t=>t.tag_id)}))}
export async function saveCustomer(v){const phone=cleanPhone(v.phone);if(isDemoMode()){const s=state();if(phone&&s.customers.some(x=>x.id!==v.id&&(x.phones||[]).includes(phone)))throw new Error('This mobile number already belongs to another customer');let r=s.customers.find(x=>x.id===v.id);r={...(r||{}),id:v.id||uid(),name:v.name.trim(),notes:v.notes||'',phones:phone?[phone]:(r?.phones||[]),tags:v.tags||[],is_active:true,created_at:r?.created_at||today()};s.customers=s.customers.filter(x=>x.id!==r.id);s.customers.push(r);audit(s,'save','customer',r.id,{name:r.name});write(s);return r}const c=await client();const {data,error}=await c.rpc('save_customer',{p_customer:{id:v.id||null,name:v.name.trim(),notes:v.notes||null,phone,tags:v.tags||[]}});if(error)throw error;return data}

export async function listStock(){const [products,locations]=await Promise.all([listProducts(),listLocations()]);return products.flatMap(p=>p.variants.map(v=>({product_id:p.id,product_name:p.name,category_name:p.category_name,product_sku:p.sku,variant_id:v.id,variant_name:v.name,sku:v.sku,unit:v.unit,price:v.price,stocks:locations.map(l=>({location_id:l.id,location_name:l.name,quantity:num(v.stocks.find(s=>s.location_id===l.id)?.quantity)}))}))).sort((a,b)=>a.product_name.localeCompare(b.product_name))}
export async function adjustStock(v){if(isDemoMode()){const s=state();const p=s.products.flatMap(x=>x.variants.map(y=>({p:x,v:y}))).find(x=>x.v.id===v.variant_id);if(!p)throw new Error('Variant not found');const r=p.v.stocks.find(x=>x.location_id===v.location_id)||{location_id:v.location_id,quantity:0};if(r.quantity+num(v.delta)<0)throw new Error('Stock cannot go below zero');r.quantity+=num(v.delta);if(!p.v.stocks.includes(r))p.v.stocks.push(r);movement(s,v.variant_id,v.location_id,'adjustment',v.delta,v.note||'Stock adjustment');audit(s,'stock_adjustment','variant',v.variant_id,v);write(s);return r.quantity}const c=await client();const {data,error}=await c.rpc('record_stock_adjustment',{p_variant_id:v.variant_id,p_location_id:v.location_id,p_delta:num(v.delta),p_note:v.note||null});if(error)throw error;return data}
export async function saveTarget(v){if(isDemoMode()){const s=state();let x=s.targets.find(t=>t.variant_id===v.variant_id&&t.location_id===v.location_id);if(x)x.target_quantity=num(v.target_quantity);else s.targets.push({...v,id:uid(),target_quantity:num(v.target_quantity)});write(s);return}const c=await client();const {error}=await c.from('stock_targets').upsert({variant_id:v.variant_id,location_id:v.location_id,target_quantity:num(v.target_quantity)},{onConflict:'variant_id,location_id'});if(error)throw error}
export async function getReplenishment(){const [stock,locations]=await Promise.all([listStock(),listLocations()]);let targets;if(isDemoMode())targets=state().targets;else{const c=await client();const {data,error}=await c.from('stock_targets').select('*');if(error)throw error;targets=data||[]}const main=locations.find(x=>/main/i.test(x.name))||locations[0];const godown=locations.find(x=>/godown|shutter/i.test(x.name))||locations[1];return stock.map(x=>{const qty=x.stocks.find(s=>s.location_id===main?.id)?.quantity||0;const godownQty=x.stocks.find(s=>s.location_id===godown?.id)?.quantity||0;const target=num(targets.find(t=>t.variant_id===x.variant_id&&t.location_id===main?.id)?.target_quantity);const shortage=Math.max(0,target-qty);return {...x,main_location:main,godown_location:godown,main_qty:qty,godown_qty:godownQty,target,shortage,transfer_suggestion:Math.min(shortage,godownQty),purchase_requirement:Math.max(0,shortage-godownQty)}})}

export async function createSale(v){
 if(isDemoMode()){
  const s=state();
  if(v.idempotency_key){const existing=s.sales.find(x=>x.idempotency_key===v.idempotency_key);if(existing)return existing}
  const lines=[];let subtotal=0,lineDiscount=0;const requested=new Map();
  for(const it of v.items)requested.set(it.variant_id,(requested.get(it.variant_id)||0)+num(it.quantity));
  const permissions=await getPermissions();
  for(const it of v.items){
   const p=s.products.find(p=>p.variants.some(x=>x.id===it.variant_id));const variant=p?.variants.find(x=>x.id===it.variant_id);
   if(!variant)throw new Error('Product no longer exists');
   const originalPrice=num(variant.price);
   if(it.expected_unit_price!=null&&Math.abs(num(it.expected_unit_price)-originalPrice)>0.005)throw new Error(`Price for ${p.name} has changed. Refresh this bill before completing it.`);
   const override=it.unit_price_override==null?null:Number(it.unit_price_override);
   if(override!==null){if(!permissions.includes('price.write'))throw new Error('You do not have permission to override selling prices');if(!Number.isFinite(override)||override<0||override>5000000)throw new Error('Adjusted price is outside the allowed range')}
   const unitPrice=override===null?originalPrice:override;
   const stock=variant.stocks.find(x=>x.location_id===v.location_id)||{quantity:0};const qty=num(it.quantity);
   if(qty<=0)throw new Error('Quantity must be greater than zero');
   if(stock.quantity<(requested.get(variant.id)||qty))throw new Error(`Not enough stock for ${p.name}. Available: ${stock.quantity}`);
   const base=unitPrice*qty,discount=num(it.discount);
   if(discount<0||discount>base)throw new Error('Invalid item discount');
   subtotal+=base;lineDiscount+=discount;
   lines.push({variant_id:variant.id,product_name_snapshot:p.name,variant_name_snapshot:variant.name,sku_snapshot:variant.sku,unit_snapshot:variant.unit,quantity:qty,unit_price:unitPrice,original_unit_price:originalPrice,price_overridden:override!==null&&Math.abs(override-originalPrice)>.005,discount,line_base:base});
  }
  const billDiscount=num(v.bill_discount);if(billDiscount<0||billDiscount>subtotal-lineDiscount)throw new Error('Invalid bill discount');
  const totalDiscount=lineDiscount+billDiscount,taxRate=num(s.settings.tax_rate_percent),taxable=subtotal-totalDiscount;let tax=0;
  const paid=(v.payments||[]).reduce((a,x)=>a+num(x.amount),0);
  if((v.payments||[]).some(x=>!Number.isFinite(num(x.amount))||num(x.amount)<=0))throw new Error('Payment amounts must be greater than zero');
  if(v.customer_id&&!s.customers.some(c=>c.id===v.customer_id))throw new Error('Customer not found');
  const id=uid();
  for(const line of lines){
   const variant=s.products.flatMap(p=>p.variants).find(x=>x.id===line.variant_id);const stock=variant.stocks.find(x=>x.location_id===v.location_id);
   stock.quantity-=line.quantity;movement(s,line.variant_id,v.location_id,'sale',-line.quantity,'Sale completed','sale',id);
   const allocatedBill=billDiscount*(line.line_base-line.discount)/Math.max(.0001,subtotal-lineDiscount),net=line.line_base-line.discount-allocatedBill;
   line.discount+=allocatedBill;line.tax_rate=taxRate;const lineTax=Math.round(net*taxRate)/100;tax+=lineTax;line.line_total=net+lineTax;
  }
  tax=Math.round(tax*100)/100;const grand=Math.round((taxable+tax)*100)/100;if(paid>grand)throw new Error('Payment exceeds bill total');
  const sale={id,customer:s.customers.find(x=>x.id===v.customer_id)||null,location:s.locations.find(x=>x.id===v.location_id)||null,bill_number:`${s.settings.bill_prefix||'CMW'}/${new Date().getFullYear()}/${String(s.sales.length+1).padStart(5,'0')}`,customer_id:v.customer_id||null,location_id:v.location_id,subtotal,discount_total:totalDiscount,tax_rate:taxRate,tax_total:tax,grand_total:grand,paid_total:paid,payment_status:paid>=grand?'paid':paid>0?'partial':'unpaid',status:'completed',created_at:today(),idempotency_key:v.idempotency_key||null,lines,payments:v.payments||[]};
  s.sales.unshift(sale);audit(s,'complete','sale',id,{bill_number:sale.bill_number,grand_total:grand});
  for(const line of lines)if(line.price_overridden)audit(s,'price_override','sale_price_override',id,{sale_id:id,bill_number:sale.bill_number,variant_id:line.variant_id,original_price:line.original_unit_price,adjusted_price:line.unit_price,quantity:line.quantity});
  write(s);return sale;
 }
 const c=await client();const key=v.idempotency_key||uid();
 const {data,error}=await c.rpc('complete_sale',{p_location_id:v.location_id,p_customer_id:v.customer_id||null,p_items:v.items.map(x=>({variant_id:x.variant_id,quantity:num(x.quantity),discount:num(x.discount),expected_unit_price:x.expected_unit_price==null?null:num(x.expected_unit_price),unit_price_override:x.unit_price_override==null?null:num(x.unit_price_override)})),p_payments:v.payments||[],p_bill_discount:num(v.bill_discount),p_idempotency_key:key});
 if(error)throw error;return getSale(data);
}
export async function listSales(limit=100){if(isDemoMode())return state().sales.slice(0,limit);const c=await client();const {data,error}=await c.from('sales').select('*,customers(name),locations(name),sale_lines(*)').order('created_at',{ascending:false}).limit(limit);if(error)throw error;return (data||[]).map(x=>({...x,lines:x.sale_lines||[]}))}
export async function getSale(id){if(isDemoMode()){const x=state().sales.find(s=>s.id===id);if(!x)throw new Error('Bill not found');return {...x,customer:state().customers.find(c=>c.id===x.customer_id)||null,location:state().locations.find(l=>l.id===x.location_id)||null}}

 const c=await client();const {data,error}=await c.from('sales').select('*,customers(name,customer_phones(phone)),locations(name),sale_lines(*),payments(*)').eq('id',id).single();if(error)throw error;return {...data,customer:data.customers,location:data.locations,lines:data.sale_lines}}
export async function recordPayment(saleId,payment){if(isDemoMode()){const s=state();const sale=s.sales.find(x=>x.id===saleId);if(!sale||sale.status!=='completed')throw new Error('Completed bill not found');const amount=num(payment.amount);if(amount<=0)throw new Error('Payment amount must be greater than zero');const outstanding=Math.max(0,num(sale.grand_total)-num(sale.paid_total));if(amount>outstanding)throw new Error('Payment exceeds the outstanding balance');sale.payments=sale.payments||[];sale.payments.push({method:payment.method||'Cash',amount,reference:payment.reference||'',created_at:today()});sale.paid_total=num(sale.paid_total)+amount;sale.payment_status=sale.paid_total>=sale.grand_total?'paid':'partial';audit(s,'collect_payment','sale',saleId,{amount,method:payment.method});write(s);return sale}const c=await client();const {error}=await c.rpc('record_sale_payment',{p_sale_id:saleId,p_method:payment.method||'Cash',p_amount:num(payment.amount),p_reference:payment.reference||null});if(error)throw error}

export async function listTransfers(){if(isDemoMode())return state().transfers;const c=await client();const {data,error}=await c.from('stock_transfers').select('*,source:locations!stock_transfers_source_location_id_fkey(name),destination:locations!stock_transfers_destination_location_id_fkey(name),stock_transfer_lines(*,product_variants(name,sku,products(name)))').order('created_at',{ascending:false});if(error)throw error;return data||[]}
export async function createTransfer(v){if(isDemoMode()){const s=state();const row={id:uid(),source_location_id:v.source_location_id,destination_location_id:v.destination_location_id,status:'draft',note:v.note||'',created_at:today(),lines:v.lines.map(x=>({...x}))};if(!row.lines.length)throw new Error('Add at least one transfer item');s.transfers.unshift(row);audit(s,'create','transfer',row.id);write(s);return row}const c=await client();const {data,error}=await c.rpc('create_stock_transfer',{p_source_location_id:v.source_location_id,p_destination_location_id:v.destination_location_id,p_lines:v.lines,p_note:v.note||null});if(error)throw error;return data}
export async function dispatchTransfer(id){if(isDemoMode()){const s=state();const t=s.transfers.find(x=>x.id===id);if(!t||t.status!=='draft')throw new Error('Only draft transfers can be dispatched');const required=new Map();for(const line of t.lines)required.set(line.variant_id,(required.get(line.variant_id)||0)+num(line.quantity));for(const [variantId,qty] of required){const v=s.products.flatMap(p=>p.variants).find(x=>x.id===variantId);const b=v?.stocks.find(x=>x.location_id===t.source_location_id);if(!b||b.quantity<qty)throw new Error('Insufficient source stock');}for(const line of t.lines){const v=s.products.flatMap(p=>p.variants).find(x=>x.id===line.variant_id);v.stocks.find(x=>x.location_id===t.source_location_id).quantity-=num(line.quantity);movement(s,line.variant_id,t.source_location_id,'transfer_out',-num(line.quantity),t.note||'Transfer dispatched','transfer',id)}t.status='dispatched';t.dispatched_at=today();audit(s,'dispatch','transfer',id);write(s);return}const c=await client();const {error}=await c.rpc('dispatch_stock_transfer',{p_transfer_id:id});if(error)throw error}
export async function receiveTransfer(id){if(isDemoMode()){const s=state();const t=s.transfers.find(x=>x.id===id);if(!t||t.status!=='dispatched')throw new Error('Only dispatched transfers can be received');for(const line of t.lines){const v=s.products.flatMap(p=>p.variants).find(x=>x.id===line.variant_id);let b=v.stocks.find(x=>x.location_id===t.destination_location_id);if(!b){b={location_id:t.destination_location_id,quantity:0};v.stocks.push(b)}b.quantity+=num(line.quantity);movement(s,line.variant_id,t.destination_location_id,'transfer_in',num(line.quantity),t.note||'Transfer received','transfer',id)}t.status='received';t.received_at=today();audit(s,'receive','transfer',id);write(s);return}const c=await client();const {error}=await c.rpc('receive_stock_transfer',{p_transfer_id:id});if(error)throw error}

export async function listSuppliers(){if(isDemoMode())return state().suppliers.filter(x=>x.is_active);const c=await client();const {data,error}=await c.from('suppliers').select('*').eq('is_active',true).order('name');if(error)throw error;return data||[]}
export async function saveSupplier(v){if(isDemoMode()){const s=state();const r={id:v.id||uid(),name:v.name.trim(),phone:v.phone||'',notes:v.notes||'',is_active:true};s.suppliers.push(r);write(s);return r}const c=await client();const {data,error}=await c.from('suppliers').insert({name:v.name.trim(),phone:v.phone||null,notes:v.notes||null}).select().single();if(error)throw error;return data}
export async function listPurchases(){if(isDemoMode())return state().purchases;const c=await client();const {data,error}=await c.from('purchase_requests').select('*,suppliers(name),locations:locations!purchase_requests_destination_location_id_fkey(name),purchase_lines(*,product_variants(name,products(name)))').order('created_at',{ascending:false});if(error)throw error;return data||[]}
export async function createPurchase(v){if(isDemoMode()){const s=state();if(!v.lines.length)throw new Error('Add purchase items');const r={id:uid(),supplier_id:v.supplier_id||null,destination_location_id:v.destination_location_id,status:'ordered',note:v.note||'',created_at:today(),lines:v.lines};s.purchases.unshift(r);audit(s,'create','purchase',r.id);write(s);return r}const c=await client();const {data,error}=await c.rpc('create_purchase_request',{p_supplier_id:v.supplier_id||null,p_location_id:v.destination_location_id,p_lines:v.lines.map(x=>({variant_id:x.variant_id,quantity:num(x.quantity),unit_cost:num(x.unit_cost)})),p_note:v.note||null});if(error)throw error;return data}
export async function receivePurchase(id){if(isDemoMode()){const s=state();const p=s.purchases.find(x=>x.id===id);if(!p||p.status!=='ordered')throw new Error('Purchase is not awaiting receipt');for(const line of p.lines){const v=s.products.flatMap(p=>p.variants).find(x=>x.id===line.variant_id);let b=v.stocks.find(x=>x.location_id===p.destination_location_id);if(!b){b={location_id:p.destination_location_id,quantity:0};v.stocks.push(b)}b.quantity+=num(line.quantity);movement(s,line.variant_id,p.destination_location_id,'purchase',num(line.quantity),p.note||'Purchase received','purchase',id)}p.status='received';p.received_at=today();audit(s,'receive','purchase',id);write(s);return}const c=await client();const {error}=await c.rpc('receive_purchase',{p_purchase_id:id});if(error)throw error}

export async function listWorkers(){if(isDemoMode())return state().workers;const c=await client();const {data,error}=await c.from('shop_memberships').select('user_id,is_active,profiles(display_name,phone),roles(name)').order('created_at');if(error)throw error;return (data||[]).map(x=>({user_id:x.user_id,is_active:x.is_active,display_name:x.profiles?.display_name||'',phone:x.profiles?.phone||'',role:x.roles?.name||'worker'}))}
export async function addWorker(v){if(isDemoMode()){const s=state();s.workers.push({user_id:v.user_id||uid(),display_name:v.display_name,role:v.role,is_active:true});write(s);return}const c=await client();const {error}=await c.rpc('add_shop_member',{p_user_id:v.user_id,p_display_name:v.display_name,p_role_name:v.role});if(error)throw error}
export async function setWorkerActive(id,active){if(isDemoMode()){const s=state();const w=s.workers.find(x=>x.user_id===id);if(w)w.is_active=active;write(s);return}const c=await client();const {error}=await c.rpc('set_member_active',{p_user_id:id,p_active:active});if(error)throw error}
export async function getSettings(){if(isDemoMode())return state().settings;const c=await client();const {data,error}=await c.from('application_settings').select('key,value');if(error)throw error;return Object.fromEntries((data||[]).map(x=>[x.key,typeof x.value==='string'?x.value:x.value]))}
export async function saveSettings(v){if(isDemoMode()){const s=state();s.settings={...s.settings,...v};audit(s,'update','settings',null,v);write(s);return}const c=await client();const rows=Object.entries(v).map(([key,value])=>({key,value,updated_at:today()}));const {error}=await c.from('application_settings').upsert(rows,{onConflict:'key'});if(error)throw error}
export async function addLocation(name){if(isDemoMode()){const s=state();if(s.locations.some(x=>x.name.toLowerCase()===name.toLowerCase()))throw new Error('Location already exists');const x={id:uid(),name,is_active:true};s.locations.push(x);write(s);return x}const c=await client();const {data,error}=await c.from('locations').insert({name}).select().single();if(error)throw error;return data}
export async function listAudit(filters={}){
 if(isDemoMode()){
  let rows=[...state().audit];
  if(filters.from)rows=rows.filter(x=>localDateFrom(new Date(x.created_at))>=filters.from);
  if(filters.to)rows=rows.filter(x=>localDateFrom(new Date(x.created_at))<=filters.to);
  if(filters.actor)rows=rows.filter(x=>(x.actor_id||x.actor||'')===filters.actor);
  if(filters.action)rows=rows.filter(x=>(x.action||'')===filters.action);
  return rows;
 }
 const c=await client();let q=c.from('audit_events').select('id,actor_id,action,entity_type,entity_id,before_data,after_data,created_at').order('created_at',{ascending:false}).limit(1000);
 if(filters.from)q=q.gte('created_at',new Date(filters.from+'T00:00:00+05:30').toISOString());
 if(filters.to)q=q.lt('created_at',new Date(new Date(filters.to+'T00:00:00+05:30').getTime()+86400000).toISOString());
 if(filters.actor)q=q.eq('actor_id',filters.actor);
 if(filters.action)q=q.eq('action',filters.action);
 const {data,error}=await q;if(error)throw error;return data||[];
}
export async function getStockMovements(variantId,locationId){if(isDemoMode())return (state().movements||[]).filter(x=>x.variant_id===variantId&&x.location_id===locationId).slice(0,100);const c=await client();const {data,error}=await c.from('stock_movements').select('id,movement_type,quantity_delta,note,reference_type,reference_id,created_at').eq('variant_id',variantId).eq('location_id',locationId).order('created_at',{ascending:false}).limit(100);if(error)throw error;return data||[]}
export async function getReports(from,to){const [sales,stock]=await Promise.all([listSales(1000),listStock()]);const start=new Date(from+'T00:00:00');const end=new Date(to+'T23:59:59');const filtered=sales.filter(s=>{const d=new Date(s.created_at);return d>=start&&d<=end&&s.status==='completed'});const revenue=filtered.reduce((a,s)=>a+num(s.grand_total),0);const bills=filtered.length;const units=filtered.reduce((a,s)=>a+(s.lines||[]).reduce((x,l)=>x+num(l.quantity),0),0);const map=new Map();for(const s of filtered){for(const l of s.lines||[]){const k=l.product_name_snapshot||l.product_name||'Product';const r=map.get(k)||{name:k,qty:0,revenue:0};r.qty+=num(l.quantity);r.revenue+=num(l.line_total);map.set(k,r)}}return {revenue,bills,units,average:bills?revenue/bills:0,topProducts:[...map.values()].sort((a,b)=>b.qty-a.qty).slice(0,10),stockValue:stock.reduce((a,p)=>a+p.stocks.reduce((x,s)=>x+s.quantity*p.price,0),0),sales:filtered}}
export async function getDashboard({includeStock=true,includeSales=true}={}){
 const [products,sales,stock,replenishment]=await Promise.all([listProducts(),includeSales?listSales(500):Promise.resolve([]),includeStock?listStock():Promise.resolve([]),includeStock?getReplenishment():Promise.resolve([])]);
 const totalsByVariant=new Map();
 for(const row of stock){totalsByVariant.set(row.variant_id,(totalsByVariant.get(row.variant_id)||0)+row.stocks.reduce((sum,location)=>sum+num(location.quantity),0))}
 const quantities=[...totalsByVariant.values()];
 const today=new Date();const dayKey=`${today.getFullYear()}-${String(today.getMonth()+1).padStart(2,'0')}-${String(today.getDate()).padStart(2,'0')}`;
 return {products:products.length,variants:products.reduce((total,product)=>total+product.variants.length,0),salesToday:sales.filter(s=>{const d=new Date(s.created_at);return !Number.isNaN(d.getTime())&&`${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,'0')}-${String(d.getDate()).padStart(2,'0')}`===dayKey}),inStockVariants:quantities.filter(quantity=>quantity>0).length,outOfStockVariants:quantities.filter(quantity=>quantity<=0).length,lowStock:replenishment.filter(row=>row.shortage>0).length,recentSales:sales.slice(0,6)}
}


// Worker cashbook: append-only credits/debits. Corrections add a linked ledger entry;
// the original transaction is never silently edited or removed.
const localDate=()=>{const d=new Date();return `${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,'0')}-${String(d.getDate()).padStart(2,'0')}`};
export async function getCashbookData({workerId=null,from=localDate(),to=localDate()}={}){
 if(isDemoMode()){
  const s=state();s.cashbook=s.cashbook||[];
  const workers=s.workers||[{user_id:'demo-owner',display_name:'Demo Owner',role:'owner',is_active:true}];
  const selected=workerId?[workerId]:workers.map(w=>w.user_id);
  const entries=s.cashbook.filter(x=>selected.includes(x.worker_id)&&x.business_date>=from&&x.business_date<=to)
    .sort((a,b)=>b.business_date.localeCompare(a.business_date)||b.created_at.localeCompare(a.created_at));
  const summary=[];
  for(const who of selected){
   const worker=workers.find(w=>w.user_id===who)||{display_name:'Shop worker'};
   const opening=s.cashbook.filter(x=>x.worker_id===who&&x.business_date<from).reduce((a,x)=>a+(x.direction==='credit'?num(x.amount):-num(x.amount)),0);
   let balance=opening;const day=new Date(from+'T12:00:00');const end=new Date(to+'T12:00:00');
   while(day<=end){const date=localDateFrom(day);const dayRows=s.cashbook.filter(x=>x.worker_id===who&&x.business_date===date);const credits=dayRows.filter(x=>x.direction==='credit').reduce((a,x)=>a+num(x.amount),0);const debits=dayRows.filter(x=>x.direction==='debit').reduce((a,x)=>a+num(x.amount),0);const start=balance;balance+=credits-debits;summary.push({worker_id:who,worker_name:worker.display_name||'Shop worker',business_date:date,opening_balance:start,credits,debits,closing_balance:balance});day.setDate(day.getDate()+1)}
  }
  return {entries,summary};
 }
 const c=await client();
 const [entryResult,summaryResult]=await Promise.all([
  (async()=>{let q=c.from('worker_cashbook_entries').select('*').gte('business_date',from).lte('business_date',to).order('business_date',{ascending:false}).order('created_at',{ascending:false});if(workerId)q=q.eq('worker_id',workerId);return q})(),
  c.rpc('get_worker_cashbook_summary',{p_worker_id:workerId||null,p_from:from,p_to:to})
 ]);
 if(entryResult.error)throw entryResult.error;if(summaryResult.error)throw summaryResult.error;
 return {entries:entryResult.data||[],summary:summaryResult.data||[]};
}
function localDateFrom(d){return `${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,'0')}-${String(d.getDate()).padStart(2,'0')}`}
export async function getCashbookEffectiveValue(originalEntryId){
 if(isDemoMode()){
  const rows=(state().cashbook||[]).filter(x=>x.id===originalEntryId||x.correction_of===originalEntryId);
  const original=rows.find(x=>x.id===originalEntryId);
  if(!original||original.entry_kind==='correction')throw new Error('Original cashbook transaction not found');
  const net=rows.reduce((a,x)=>a+(x.direction==='credit'?num(x.amount):-num(x.amount)),0);
  return {direction:net>=0?'credit':'debit',amount:Math.abs(Math.round(net*100)/100)};
 }
 const c=await client();
 const [originalResult,correctionResult]=await Promise.all([
  c.from('worker_cashbook_entries').select('id,entry_kind,direction,amount').eq('id',originalEntryId).single(),
  c.from('worker_cashbook_entries').select('direction,amount').eq('correction_of',originalEntryId)
 ]);
 if(originalResult.error)throw originalResult.error;if(correctionResult.error)throw correctionResult.error;
 if(!originalResult.data||originalResult.data.entry_kind==='correction')throw new Error('Choose an original cashbook transaction to correct');
 const net=Number(correctionResult.data.reduce((a,x)=>a+(x.direction==='credit'?num(x.amount):-num(x.amount)),0));
 const originalNet=originalResult.data.direction==='credit'?num(originalResult.data.amount):-num(originalResult.data.amount);
 const currentNet=originalNet+net;
 return {direction:currentNet>=0?'credit':'debit',amount:Math.abs(Math.round(currentNet*100)/100)};
 }
export async function recordCashbookEntry(direction,amount,description){
 const value=Math.round(num(amount)*100)/100;if(!['credit','debit'].includes(direction))throw new Error('Choose Credit or Debit');if(value<=0||value>50000000)throw new Error('Enter a valid amount');if(String(description||'').trim().length<2)throw new Error('Add a short description');
 if(isDemoMode()){const s=state();s.cashbook=s.cashbook||[];const row={id:uid(),worker_id:'demo-owner',direction,amount:value,description:String(description).trim(),business_date:localDate(),entry_kind:'transaction',correction_of:null,created_by:'demo-owner',created_at:today()};s.cashbook.unshift(row);audit(s,'cashbook_'+direction,'worker_cashbook_entry',row.id,{worker_id:row.worker_id,direction,amount:value,description:row.description});write(s);return row}
 const c=await client();const {data,error}=await c.rpc('record_cashbook_entry',{p_direction:direction,p_amount:value,p_description:String(description).trim()});if(error)throw error;return data;
}
export async function correctCashbookEntry(originalEntryId,direction,amount,description){
 const value=Math.round(num(amount)*100)/100;if(!['credit','debit'].includes(direction)||value<=0||value>50000000)throw new Error('Enter a valid correction');if(String(description||'').trim().length<2)throw new Error('Enter the correction reason');
 if(isDemoMode()){
  const s=state();s.cashbook=s.cashbook||[];const original=s.cashbook.find(x=>x.id===originalEntryId);
  if(!original||original.entry_kind==='correction')throw new Error('Choose an original cashbook transaction to correct');
  const linked=s.cashbook.filter(x=>x.id===originalEntryId||x.correction_of===originalEntryId);
  const currentNet=linked.reduce((a,x)=>a+(x.direction==='credit'?num(x.amount):-num(x.amount)),0);
  const targetNet=direction==='credit'?value:-value;const delta=Math.round((targetNet-currentNet)*100)/100;
  if(!delta)throw new Error('The original transaction already has this corrected value');
  const adjustmentDirection=delta>0?'credit':'debit';
  const row={id:uid(),worker_id:original.worker_id,direction:adjustmentDirection,amount:Math.abs(delta),description:String(description).trim(),business_date:localDate(),entry_kind:'correction',correction_of:originalEntryId,created_by:'demo-owner',created_at:today()};
  s.cashbook.unshift(row);audit(s,'cashbook_correction','worker_cashbook_entry',row.id,{original_entry_id:originalEntryId,previous_effective_amount:currentNet,corrected_direction:direction,corrected_amount:value,adjustment_direction:adjustmentDirection,adjustment_amount:Math.abs(delta)});write(s);return row;
 }
 const c=await client();const {data,error}=await c.rpc('correct_cashbook_entry',{p_original_entry_id:originalEntryId,p_direction:direction,p_amount:value,p_description:String(description).trim()});if(error)throw error;return data;
}
export async function listRolePermissions(){
 if(isDemoMode()){const s=state();return s.rolePermissions||{manager:['catalog.read','catalog.write','stock.read','stock.adjust','stock.transfer','sales.create','sales.read','sales.collect','customers.write','purchases.write','purchases.receive','reports.read'],worker:['catalog.read','catalog.write','stock.read','stock.adjust','stock.transfer','sales.create','sales.read','sales.collect','customers.write','purchases.write','purchases.receive']};}
 const c=await client();const {data,error}=await c.from('roles').select('name,role_permissions(permissions(code))').in('name',['manager','worker']);if(error)throw error;return Object.fromEntries((data||[]).map(r=>[r.name,(r.role_permissions||[]).map(x=>x.permissions?.code).filter(Boolean)]));
}
export async function setRolePermissions(role,codes){
 if(!['manager','worker'].includes(role))throw new Error('Only Manager and Worker roles can be changed');
 if(isDemoMode()){const s=state();s.rolePermissions=s.rolePermissions||{manager:[],worker:[]};s.rolePermissions[role]=[...codes];audit(s,'update_role_permissions','role',role,{permissions:codes});write(s);return}
 const c=await client();const {error}=await c.rpc('set_role_permissions',{p_role_name:role,p_permission_codes:codes});if(error)throw error;
}

export function resetDemoData(){requireDemo();localStorage.removeItem(KEY);state();window.location.reload()}


// Live updates are best-effort UI refresh signals; every write is still validated by PostgreSQL.
export async function subscribeToChanges(onChange){
 if(isDemoMode())return ()=>{};
 const c=await client();
 const tables=['categories','products','product_variants','product_images','product_tags','tag_groups','tags','variant_prices','customers','customer_phones','customer_tags','locations','stock_balances','stock_movements','stock_targets','stock_transfers','stock_transfer_lines','purchase_requests','purchase_lines','sales','sale_lines','payments','shop_memberships','application_settings','worker_cashbook_entries','audit_events'];
 let channel=c.channel('cmw-live-sync');
 for(const table of tables){channel=channel.on('postgres_changes',{event:'*',schema:'public',table},payload=>onChange?.({table,payload}));}
 channel.subscribe();
 return async()=>{await c.removeChannel(channel)};
}
