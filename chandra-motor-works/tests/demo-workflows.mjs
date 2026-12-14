import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

// Source-level UX regression checks complement the data-adapter workflow tests.
const appSource = await readFile(new URL('../js/app.js', import.meta.url), 'utf8');
const cssSource = await readFile(new URL('../css/styles.css', import.meta.url), 'utf8');

const functionSource = (name, nextName) => {
  const start = appSource.indexOf(`async function ${name}`);
  const end = appSource.indexOf(`async function ${nextName}`, start + 1);
  assert.ok(start >= 0 && end > start, `source section ${name} is available`);
  return appSource.slice(start, end);
};
assert.match(appSource, /details class=\"optional-fields product-optional\"/, 'product tags and notes stay in a collapsed optional section');
assert.match(appSource, /details class=\"optional-fields variant-optional\"/, 'variant specifications and barcode are collapsed by default');
assert.match(appSource, /data-stock-adjust=\"\$\{x\.variant_id\}\|\$\{s\.location_id\}\"/, 'stock rows expose direct adjustment actions');
assert.match(appSource, /stockAdjustment\(stock,locs,products,categories,el,\{variantId,locationId\}\)/, 'stock row actions preselect variant and location');
assert.match(appSource, /initial\.variantId\?products\.find\(p=>p\.variants\.some\(v=>v\.id===initial\.variantId\)\)/, 'variant-based shortcuts resolve the owning product before opening the adjustment stage');
assert.match(appSource, /stock-mobile-card/, 'stock list has a mobile card layout');
assert.match(appSource, /data-product-adjust-stock/, 'product cards offer in-context stock adjustment');
assert.match(appSource, /data-replenish-adjust/, 'replenishment actions can adjust the matching location directly');
assert.match(appSource, /<div class=\"mobile-card-list\">/, 'mobile-first list cards are available for operational records');
for (const [name, next] of [
  ['renderBills(el)', 'customerForm'],
  ['renderCustomers(el)', 'renderTransfers'],
  ['renderTransfers(el)', 'transferForm'],
  ['renderReplenishment(el)', 'renderPurchases'],
  ['renderPurchases(el)', 'supplierForm']
]) {
  assert.match(functionSource(name, next), /mobile-card-list/, `${name} has an action-first mobile layout`);
}
const productFormSource = functionSource('productForm(product=null)', 'renderInventory');
assert.ok(productFormSource.indexOf('id="variant-list"') < productFormSource.indexOf('product-optional'), 'product notes and tags appear after the variant list');
assert.match(appSource, /data-receive-purchase/, 'purchase receiving action is present on mobile cards as well as desktop rows');
assert.match(appSource, /data-collect-payment/, 'bill-history collection action is present on mobile cards as well as desktop rows');
assert.match(cssSource, /\.list-desktop\{display:none\}/, 'wide data tables are replaced by mobile action cards at phone breakpoints');
assert.match(appSource, /if\(found\)addButton\.click\(\)/, 'billing variant selection opens price confirmation directly');
assert.match(cssSource, /\.stock-mobile-list\{display:block\}/, 'mobile stock card layout is enabled at phone breakpoints');

// Minimal browser globals for exercising the same data adapter used by the app.
if (!globalThis.crypto) {
  const { webcrypto } = await import('node:crypto');
  Object.defineProperty(globalThis, 'crypto', { value: webcrypto });
}
if (!globalThis.CustomEvent) {
  globalThis.CustomEvent = class CustomEvent {
    constructor(type, options = {}) { this.type = type; this.detail = options.detail; }
  };
}
globalThis.localStorage = {
  data: new Map(),
  getItem(key) { return this.data.has(key) ? this.data.get(key) : null; },
  setItem(key, value) { this.data.set(key, String(value)); },
  removeItem(key) { this.data.delete(key); }
};
globalThis.window = { dispatchEvent() {}, location: { reload() {} } };

const DB = await import('../js/services/store.js');
const productsBefore = await DB.listProducts();
assert.equal(productsBefore.length, 3, 'demo sample catalogue loads');

const locations = await DB.listLocations();
const categories = await DB.listCategories();
const tags = await DB.listTags();
const product = await DB.saveProduct({
  name: 'Test Agricultural Pump',
  sku: 'TEST-PUMP-01',
  category_id: categories[0].id,
  tags: [tags[0].id],
  variants: [{
    name: '2 HP', sku: 'TEST-PUMP-2HP', unit: 'piece', selling_price: 550,
    specifications: { Power: '2 HP' },
    stocks: locations.map((location, index) => ({ location_id: location.id, quantity: index ? 10 : 5 }))
  }]
});
assert.ok((await DB.listProducts()).some(row => row.id === product.id), 'product and variant saved');
assert.equal((await DB.listStock()).find(row => row.product_id === product.id).stocks[0].quantity, 5, 'opening stock created');

await DB.setPrice(product.variants[0].id, 600);
assert.equal((await DB.listProducts()).find(row => row.id === product.id).variants[0].price, 600, 'price changes');
assert.equal((await DB.getPriceHistory(product.variants[0].id)).length, 1, 'price history recorded');

await DB.adjustStock({ variant_id: product.variants[0].id, location_id: locations[0].id, delta: 2, note: 'Test adjustment' });
await assert.rejects(
  DB.adjustStock({ variant_id: product.variants[0].id, location_id: locations[0].id, delta: -100, note: 'Must fail' }),
  /below zero/
);
await DB.saveTarget({ variant_id: product.variants[0].id, location_id: locations[0].id, target_quantity: 20 });
const replenishment = await DB.getReplenishment();
const suggested = replenishment.find(row => row.variant_id === product.variants[0].id);
assert.equal(suggested.shortage, 13, 'replenishment shortage calculated');
assert.equal(suggested.transfer_suggestion, 10, 'Godown transfer suggestion capped by availability');
assert.equal(suggested.purchase_requirement, 3, 'purchase requirement calculated');

await DB.saveSettings({ tax_rate_percent: '18' });
const saleInput = {
  idempotency_key: 'workflow-test-idempotency-key',
  location_id: locations[0].id,
  customer_id: null,
  items: [{ variant_id: product.variants[0].id, quantity: 2, discount: 0, expected_unit_price: 600 }],
  bill_discount: 0,
  payments: [{ method: 'Cash', amount: 1000 }]
};
const sale = await DB.createSale(saleInput);
assert.equal(sale.subtotal, 1200, 'bill subtotal correct');
assert.equal(sale.tax_total, 216, 'bill tax correct');
assert.equal(sale.grand_total, 1416, 'bill total correct');
assert.equal(sale.payment_status, 'partial', 'part payment leaves a balance due');
assert.equal(sale.lines.reduce((total, line) => total + line.line_total, 0), sale.grand_total, 'line totals reconcile to bill total');
const overrideSale = await DB.createSale({
  idempotency_key: 'workflow-test-price-override',
  location_id: locations[0].id,
  customer_id: null,
  items: [{ variant_id: product.variants[0].id, quantity: 1, discount: 0, expected_unit_price: 600, unit_price_override: 575 }],
  bill_discount: 0,
  payments: []
});
assert.equal(overrideSale.lines[0].unit_price, 575, 'bill line stores the confirmed one-time selling price');
assert.equal(overrideSale.lines[0].original_unit_price, 600, 'bill line retains the original catalogue price');
assert.equal(overrideSale.subtotal, 575, 'bill subtotal uses the adjusted selling price');
assert.equal((await DB.listProducts()).find(row => row.id === product.id).variants[0].price, 600, 'one-time price adjustment does not change catalogue price');
const overrideAudit = (await DB.listAudit()).find(row => row.action === 'price_override' && row.entity_id === overrideSale.id);
assert.ok(overrideAudit, 'price override creates an audit record tied to the sale');
assert.equal(overrideAudit.detail.original_price, 600, 'price override audit stores original price');
assert.equal(overrideAudit.detail.adjusted_price, 575, 'price override audit stores adjusted price');
const auditNow = new Date();
const auditDay = `${auditNow.getFullYear()}-${String(auditNow.getMonth()+1).padStart(2,'0')}-${String(auditNow.getDate()).padStart(2,'0')}`;
assert.ok((await DB.listAudit({ from: auditDay, to: auditDay })).some(row => row.entity_id === overrideSale.id), 'date-filtered audit query returns the sale override event');
await DB.recordPayment(sale.id, { method: 'UPI', amount: 416, reference: 'test-reference' });
const settledSale = await DB.getSale(sale.id);
assert.equal(settledSale.paid_total, 1416, 'later payment settles the outstanding balance');
assert.equal(settledSale.payment_status, 'paid', 'bill status changes to paid after collection');
await assert.rejects(DB.recordPayment(sale.id, { method: 'Cash', amount: 1 }), /exceeds the outstanding balance/);
const repeatedSale = await DB.createSale(saleInput);
assert.equal(repeatedSale.id, sale.id, 'retry with same idempotency key does not create a second sale');
await assert.rejects(DB.createSale({ ...saleInput, idempotency_key: 'changed-price-test', items: [{ ...saleInput.items[0], expected_unit_price: 500 }], payments: [] }), /Price.*has changed/);

const transfer = await DB.createTransfer({
  source_location_id: locations[1].id,
  destination_location_id: locations[0].id,
  note: 'Workflow test transfer',
  lines: [{ variant_id: product.variants[0].id, quantity: 3 }]
});
await DB.dispatchTransfer(transfer.id);
await DB.receiveTransfer(transfer.id);
assert.equal((await DB.listTransfers()).find(row => row.id === transfer.id).status, 'received', 'transfer reaches received state');

const supplier = await DB.saveSupplier({ name: 'Workflow Test Supplier' });
const purchase = await DB.createPurchase({
  supplier_id: supplier.id,
  destination_location_id: locations[0].id,
  note: 'Workflow test purchase',
  lines: [{ variant_id: product.variants[0].id, quantity: 4, unit_cost: 300 }]
});
await DB.receivePurchase(purchase.id);
assert.equal((await DB.listPurchases()).find(row => row.id === purchase.id).status, 'received', 'purchase receipt updates status');

const customer = await DB.saveCustomer({ name: 'Workflow Test Customer', phone: '9123456780', tags: [tags[0].id] });
assert.ok((await DB.listCustomers()).some(row => row.id === customer.id), 'customer and phone saved');
await assert.rejects(DB.saveCustomer({ name: 'Duplicate Phone', phone: '9123456780' }), /already belongs/);

const reports = await DB.getReports('2000-01-01', '2099-12-31');
assert.ok(reports.bills >= 1, 'sales reports include completed bill');
const dashboard = await DB.getDashboard();
assert.equal(dashboard.products, 4, 'dashboard product count reflects new product');

// Cashbook ledger, carry-forward and append-only correction workflow.
const localDate = date => `${date.getFullYear()}-${String(date.getMonth()+1).padStart(2,'0')}-${String(date.getDate()).padStart(2,'0')}`;
const cashToday = localDate(new Date());
const cashCredit = await DB.recordCashbookEntry('credit', 1500, 'Cash received for parts');
await DB.recordCashbookEntry('debit', 350, 'Local delivery expense');
await DB.correctCashbookEntry(cashCredit.id, 'credit', 1000, 'Corrected cash receipt amount');
assert.deepEqual(await DB.getCashbookEffectiveValue(cashCredit.id), { direction: 'credit', amount: 1000 }, 'cashbook effective value includes the correction');
await DB.correctCashbookEntry(cashCredit.id, 'credit', 1100, 'Adjusted corrected receipt again');
assert.deepEqual(await DB.getCashbookEffectiveValue(cashCredit.id), { direction: 'credit', amount: 1100 }, 'repeated correction recalculates the effective value');
const cashTodayData = await DB.getCashbookData({ workerId: 'demo-owner', from: cashToday, to: cashToday });
assert.equal(cashTodayData.entries.length, 4, 'cashbook records and repeated corrections are retrievable for the signed-in worker');
assert.equal(cashTodayData.summary[0].credits, 1600, 'cashbook credits include the net correction adjustment');
assert.equal(cashTodayData.summary[0].debits, 850, 'cashbook debits include the correction adjustment');
assert.equal(cashTodayData.summary[0].closing_balance, 750, 'closing balance reflects the corrected original and normal debit');
assert.equal(cashTodayData.entries.find(row => row.id === cashCredit.id).amount, 1500, 'original cashbook entry remains unchanged');
const tomorrowDate = new Date();
tomorrowDate.setDate(tomorrowDate.getDate() + 1);
const tomorrow = localDate(tomorrowDate);
const nextDayData = await DB.getCashbookData({ workerId: 'demo-owner', from: tomorrow, to: tomorrow });
assert.equal(nextDayData.summary[0].opening_balance, 750, 'previous closing balance carries forward to next day');
assert.equal(nextDayData.summary[0].closing_balance, 750, 'quiet day preserves carried-forward balance');
assert.ok((await DB.listAudit()).some(row => row.action === 'cashbook_correction'), 'cashbook corrections create audit events');
const flipEntry = await DB.recordCashbookEntry('debit', 200, 'Initial petty cash debit');
await DB.correctCashbookEntry(flipEntry.id, 'credit', 50, 'Corrected direction and amount');
assert.deepEqual(await DB.getCashbookEffectiveValue(flipEntry.id), { direction: 'credit', amount: 50 }, 'correction can reverse debit into credit using the net adjustment');
assert.ok((await DB.listAudit({ action: 'cashbook_correction', from: cashToday, to: cashToday })).length >= 2, 'cashbook audit filtering returns matching corrections');

const roleMap = await DB.listRolePermissions();
assert.ok(roleMap.worker.includes('stock.adjust'), 'worker receives the default operational permission set');
assert.ok(!roleMap.worker.includes('price.write'), 'worker does not receive price editing by default');
await DB.setRolePermissions('worker', ['catalog.read', 'stock.read']);
assert.deepEqual((await DB.listRolePermissions()).worker, ['catalog.read', 'stock.read'], 'owner role editor persists worker permissions in Demo Mode');

console.log('All Demo Mode workflow checks passed, including mobile UX source regressions, stock, billing price overrides, audit date filtering, cashbook carry-forward and permission editing.');
