# Chandra Motor Works — Shop Management System

A mobile-first shop-management web application (latest UX refinement: **1.3.0**) built with **HTML, CSS and Vanilla JavaScript ES modules**. It is designed for static hosting on **GitHub Pages** and uses **Supabase** for shared multi-device data, authentication, PostgreSQL, image storage and secure database transactions. There is no separate Python or Node application server.

## What is implemented

| Area | Implemented workflows |
|---|---|
| Dashboard | Today’s bill total, active products, customers, total units, low-stock count and recent bills |
| Product catalogue | Create/edit/archive products, multiple variants, SKU, unit, barcode, flexible specifications, categories, tags, product photos and opening stock |
| Categories and tags | Add parent/child categories, tag groups and reusable tags; filter product catalogue by category and tag |
| Price management | Change retail price by variant using a synchronized slider or exact manual entry; keep old prices in price history; retail price used when a sale is completed |
| Inventory | Progressive category/product/variant stock adjustment; Shop/Godown icon tiles, Stock In/Out actions, slider/exact quantity entry, compact stock-status filters, negative-stock protection and stock movement ledger |
| Customers | Add/edit customer, normalized mobile number, tags, search by name/mobile, phone-friendly customer cards, bill count and lifetime sales totals |
| Billing | Progressive category/product/variant selection; per-item default-price confirmation or permission-checked one-time price adjustment; quantities, discounts, customer/Walk-in, location, partial payment, later collection, balance tracking and atomic stock deduction |
| Bills | Bill history with in-card Collect due / View-print actions on phones, search/filter and printable invoice (browser Print → Save as PDF) |
| Stock transfers | Create draft, dispatch from source and receive into destination; phone-friendly transfer cards keep dispatch/receive beside each transfer; status and movements are tracked |
| Replenishment | Set target stock for Main Shop; phone-friendly cards keep Shop/Godown adjust and transfer actions next to each item; calculate shortage and purchase requirement |
| Purchases | Add suppliers, create purchase requests with lines and destination, receive goods into stock from action-first mobile purchase cards |
| Worker cashbook | Per-user credit/debit ledger, immutable corrections, day/week/month/custom filters, daily opening/closing carry-forward, CSV and print reports; owner can view all workers |
| Workers & permissions | Owner adds existing Supabase Auth users, enables/disables access and edits Manager/Worker operational permission sets; price permission is off by default and owner-only controls cannot be delegated |
| Reports | Sales revenue, bills, quantity sold, average bill, top-selling products, inventory retail-price estimate and CSV export |
| Settings | Shop details, GSTIN, tax percentage, bill prefix, footer, dynamic stock locations and persistent accent-colour presets/custom colour across Light/Dark Mode |
| Activity audit | Owner-only event history with actor, time, entity, before/after data where available, worker/action/date filters, CSV and print reports; cashbook entries remain separate ledger records |
| Themes & mobile shell | Persistent Light/Dark Mode, configurable accent colour, mobile drawer close/overlay/back handling, progressive mobile pickers, touch-friendly controls and reduced-motion support |
| Product images | Shared product photo thumbnails reused across catalogue, billing picker, stock, price, replenishment, transfers and purchases; no duplicate image records |
| Shared updates | Supabase Realtime refresh signals for open screens; refresh is deferred while a bill cart or edit modal is active |
| PWA | Installable app shell and static-file cache; online/offline indicator |

The app is **not a hardcoded product catalogue**. The few initial products shown in Demo Mode are clearly marked sample data saved in that browser; the actual catalogue is created by the shop owner and stored in the database.

## Two operating modes

### 1. Demo Mode — works immediately

The project opens in Demo Mode by default. It uses browser `localStorage` and includes clearly labelled sample products, variants, tags, customers, Main Shop and Godown locations. You can test product entry, billing, price changes, stock adjustments, transfers, replenishment, purchases, reports and settings without a Supabase account.

**Demo Mode is local to one browser on one device.** It does not synchronize between phones, is not a secure production database, and should only contain test data. Clearing browser storage can remove demo records.

### 2. Supabase Mode — shared shop data

To use the real shop across the owner's and workers' phones:

1. Create a Supabase project.
2. Open `js/config.js`.
3. Replace `SUPABASE_URL` and `SUPABASE_ANON_KEY` with your project URL and publishable/anon key.
4. Change `DEMO_MODE` from `true` to `false`.
5. In Supabase SQL Editor, run `supabase/setup.sql` once in a new/test project.
6. Run `supabase/migrations/20261213_cashbook_audit_permissions.sql` and then `supabase/migrations/20261214_bill_line_price_overrides.sql` once each. Existing populated projects must use the incremental migrations only; do not rerun `setup.sql`.
7. Create the owner's email/password user in Supabase → Authentication → Users.
8. Copy that user's UUID. At the bottom of `setup.sql`, uncomment the two owner-bootstrap statements, replace `AUTH-USER-UUID`, and run them once in SQL Editor. Alternatively, run the same two statements manually with the real UUID.
9. Sign in to the deployed app using that owner's Auth email/password.
10. Invite/create each worker under Supabase → Authentication → Users, then open Workers in the app and grant shop membership with their Auth UUID and selected role.

Only the Supabase **publishable/anon** key belongs in browser code. Never place a `service_role` key in this repository or any HTML/JavaScript file.

## Developer workflow tests

With Node.js 20 or later installed, run these local data-layer checks from the project root:

```bash
npm test
```

The test script exercises Demo Mode workflows plus source-level UI regression checks for collapsed product metadata, direct stock shortcuts and action-first mobile record cards. The Demo Mode data adapter covers product creation, variants and opening stock, price history, stock adjustments and negative-stock protection, replenishment calculations, tax and bill totals, partial-payment collection, overpayment protection, duplicate bill retries, price-change checks, one-time bill-line price overrides and audit date filtering, transfers, purchase receipt, customer phone validation, dashboard/report totals, cashbook credits/debits/corrections, next-day balance carry-forward and role-permission editing. It does not connect to a live Supabase database or replace owner/worker RLS tests.

## Deployment

### Local testing

Do not open `index.html` as a `file://` URL. Browser ES modules and service workers need an HTTP origin. Use VS Code Live Server, or from this folder run:

```bash
python -m http.server 8000
```

Then open `http://localhost:8000`.

### GitHub Pages

1. Create a GitHub repository for Chandra Motor Works.
2. Upload the **contents** of this folder to the repository root (so `index.html` is at the root).
3. In GitHub repository Settings → Pages, select **Deploy from a branch**, choose `main`, and choose `/ (root)`.
4. Open the published GitHub Pages URL on each phone.
5. Use the browser's **Add to Home Screen / Install app** option.

The project uses relative asset paths so it can run from a GitHub Pages project subpath. The Supabase URL and public key are browser-visible by design; RLS and RPC permissions protect the data.

## Built-in defaults and business assumptions

These are initial configurable choices because the shop's final accounting/operational rules have not all been supplied:

- One catalogue retail price per variant is maintained. At checkout, a permitted user can confirm that price or enter a one-time selling price for an individual bill line. A one-time override is saved to the transaction snapshot and audit event only; it does not update the catalogue price.
- Shop-wide tax defaults to **0%** until the owner sets a rate in Settings. GSTIN is optional. This is a basic tax calculation/receipt, **not a certified GST-compliant invoice implementation**: HSN/SAC, place-of-supply, CGST/SGST/IGST splits, e-invoice/e-way bill and statutory invoice validations are not implemented.
- Line and bill discounts are supported.
- Cash, UPI, card and bank transfer are offered in the screen; partial payment is recorded, the unpaid balance is shown, and later collections can be added from Bill History.
- Transfers have draft → dispatched → received states. Dispatched stock is removed from the source immediately and becomes available at destination only when received.
- Products are archived instead of deleted so past sale lines retain their snapshots.
- Product photos are placed in a public-read Supabase Storage bucket. Do not upload private/customer-sensitive images.
- The roles remain Owner, Manager and Worker. The incremental migration gives Worker common operational permissions while keeping price editing, user administration and shop settings excluded by default. The owner can edit operational permissions in Workers → Role permissions; `team.manage` and `settings.write` are never delegated by that UI/database function.
- Returns, partial returns, void/refund workflows, supplier payment accounting, purchase invoice/GST reconciliation, wholesale pricing UI, barcode scanning, offline billing and multi-currency are not enabled in this version.

## Important transaction and security behavior

- `complete_sale()` is a PostgreSQL transaction: it validates the catalogue price and available stock, enforces `price.write` for a one-time line-price override, records the actual unit price in the sale-line snapshot and audit log, records payments, updates stock balances and writes stock movements together. If any part fails, the transaction rolls back.
- Sale submission uses an idempotency UUID so a retry does not create a duplicate bill.
- `record_stock_adjustment()` locks the balance row and blocks negative stock.
- Transfers deduct stock at dispatch and add it at receipt, with separate stock movements.
- Purchase receipt adds stock and writes stock movements in one database transaction.
- Price changes append to `price_history`; they do not rewrite old bill prices.
- RLS is enabled on exposed tables. High-risk operations are RPC-only; the browser does not write stock balances, sales or price history directly.
- A user's role is checked in PostgreSQL functions and RLS policies. Hiding a button in the browser is not the security boundary.
- The service worker caches app files only. It does not queue sales or stock operations while offline.

## Suggested first deployment test

1. Create one test product with two variants and an opening stock balance at both locations.
2. Change one variant's price and verify its price history.
3. Create a bill and verify the correct location's stock decreases and a bill appears in Bill History.
4. Attempt a sale larger than available stock and confirm it is rejected without a partial bill.
5. Create a transfer, dispatch it, check source stock, receive it, and check destination stock.
6. Create a purchase order, receive it, and check the chosen location's stock.
7. Create a worker Auth account, grant Worker membership, and confirm the permissions shown in Workers → Role permissions. By default the Worker can perform assigned operational tasks but cannot change prices, change shop settings, manage user accounts or read other workers' cashbooks/audit logs.
8. Test on at least two phones simultaneously before entering real shop data.

See `docs/DEPLOYMENT.md`, `docs/IMPLEMENTATION-SUMMARY.md`, `docs/TEST-REPORT.md`, `docs/SECURITY-AND-TESTING.md` and `docs/CONFIGURATION-DECISIONS.md` before using it for live transactions.
