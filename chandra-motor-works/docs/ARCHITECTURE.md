# Chandra Motor Works architecture

## Runtime structure

```text
Mobile / desktop browser
  ├─ index.html: startup theme preload + app mount
  ├─ css/styles.css: responsive layout, tokens and Light/Dark overrides
  └─ Vanilla JavaScript ES modules
       ├─ js/app.js: route controller, screens, modals and UI interactions
       ├─ js/services/store.js: Demo Mode / Supabase data adapter
       ├─ js/supabase-client.js: lazy Supabase client
       └─ js/config.js: project URL, publishable key and Demo Mode flag
                    │ HTTPS (Supabase mode)
                    ▼
              Supabase
                ├─ Auth: individual user identities
                ├─ PostgreSQL + RLS + permission-checking RPCs
                ├─ Storage: product-images bucket
                └─ Realtime: best-effort refresh notifications
```

The app remains a static HTML/CSS/JavaScript project. There is no application server or new third-party runtime dependency. GitHub Pages-compatible relative paths remain in use. The existing data model, UUID relationships, Supabase Auth identities, tables, RLS policies and RPC names are preserved.

## Existing data and transaction model

- A product has one or more existing product variants. Stock is tracked by `(variant_id, location_id)` and the current balance is updated alongside append-only stock movements.
- Product photos remain attached at product level through the existing `product_images` records and Storage paths. Billing and stock pickers reuse these images; no duplicate product or variant rows are created by the new selection flows.
- Billing remains an atomic `complete_sale` operation. `sale_lines.unit_price` stores the actual transaction price snapshot; it does not depend on later catalogue changes.
- Catalogue price changes still use the existing price management RPC and `price_history`.
- Stock adjustments, transfers, purchase receiving, customer management, cashbook, reports, and audit reads continue through the existing adapter/RPC model.
- Realtime refresh is deferred while a modal or active bill cart is open, to avoid discarding in-progress user input.

## Updated stock experience

`renderStock()` continues to load the existing stock, location, product and category data. The filter row now uses a compact `All / In stock / Out of stock` segmented control backed by actual stock quantities. The adjustment modal is progressive:

1. Existing category records are shown as compact category tiles with counts.
2. Selecting a category reveals only its products, with product search and existing photos.
3. Selecting a product reveals that product's existing variants.
4. The final stage exposes the existing active locations as mutually exclusive Shop/Godown-style icon tiles, Stock In/Stock Out controls, and synchronized slider/exact quantity entry.

The final confirmation still calls `DB.adjustStock()` and the existing `record_stock_adjustment` RPC in Supabase mode. Backend negative-stock and permission checks remain authoritative. The reason field remains optional, matching the existing adjustment business rule.

## Updated billing price flow

The billing catalogue is progressive (`category → product → variant`) and uses the existing product/category/variant records. Every add attempt opens a per-line price confirmation:

- **Confirm Price** uses the current catalogue price.
- **Adjust Price** is enabled only for a user with `price.write`, and offers a synchronized slider and exact amount input.

An adjusted amount is held only in the current cart line and is not written back to `variant_prices` or `price_history`. The adapter sends the original expected price plus the optional `unit_price_override` to `complete_sale`. The server checks the original price has not changed, checks `price.write`, validates the adjusted amount, and calculates subtotal/discount/tax/total using that amount. It stores the actual unit price in the existing `sale_lines.unit_price` snapshot. Each genuine override writes a `price_override` audit event with original and adjusted prices, variant, quantity, actor, sale UUID and bill number; `created_at` is supplied by the existing audit table default.

Duplicate confirmation clicks are blocked while the price prompt is pending. Existing idempotency-key handling still prevents a sale retry from creating a second bill.

## Audit log correction

The audit and cashbook screen code in `js/app.js` calls `localDateFrom()` when creating week ranges and comparing local dates. That helper existed in `js/services/store.js` but was not defined in the UI module. `js/app.js` now defines the local-date formatter before the render functions use it. Audit filtering continues to call `DB.listAudit()` with the selected actor, action and date interval; no audit rows are reset or recreated. Database/permission failures continue to surface as data-loading errors rather than being hidden.

## Accent colour and themes

The app now has a centralized accent palette in `js/app.js` and CSS custom properties:

- `--accent`, `--accent-dark`, `--accent-soft`, `--accent-contrast`
- Legacy primary aliases `--green`, `--green-dark`, `--green-pale` point to those variables so existing primary components inherit the selected accent without a component-by-component rewrite.

Settings offers Deep Blue, Indigo, Violet, Teal, Amber, Rose, Slate and a custom colour input. The selected value is saved under the existing `application_settings` key/value store as `accent_color`; no schema migration is needed. A local cache is used to paint the selected colour before the stylesheet and app bundle finish loading. Accent variables are recalculated when switching Light/Dark Mode. Success, warning and error indicators retain separate semantic colours.

## Other mobile selection refinements

- Billing includes searchable customer selection, explicit Walk-in sale, and customer creation from the billing flow. It uses real saved customers only; no customer records are seeded by this change.
- Purchase and stock-transfer item rows now start with a search field and only populate the variant selector with matching existing products/variants. Quantity/location and transaction operations are unchanged.
- Long lists remain searchable, while the two fixed locations and stock operation types use compact tiles.

## Files and extension points

- `index.html`: pre-paint theme/accent initialization.
- `css/styles.css`: centralized accent tokens and mobile stock/billing/picker controls.
- `js/app.js`: stock, billing, settings, customer, transfer/purchase selection and audit UI.
- `js/services/store.js`: one-time price override handling in Demo Mode and RPC payload.
- `supabase/setup.sql`: updated `complete_sale` definition for new database installations.
- `supabase/migrations/20261214_bill_line_price_overrides.sql`: incremental replacement of the existing `complete_sale` function for existing databases.
- `sw.js`: cache version bumped to `1.3.0` so the updated shell is fetched.
- `tests/demo-workflows.mjs`: coverage for transaction-only price overrides and audit date filtering.

## Database impact

No tables or columns are added, removed or renamed. The 20261214 migration replaces the existing `public.complete_sale(uuid, uuid, jsonb, jsonb, numeric, uuid)` function body without changing its signature. It retains the authenticated execute grant and relies on existing `public.has_permission('price.write')` and `audit_events` structures. Accent colour uses the existing application-settings table. Existing business data and audit history remain untouched.


## Mobile navigation refinement — release 1.3.0

This refinement reduces repeated navigation without changing the underlying inventory or transaction model:

- Product edit keeps the frequently used name, category, SKU, photo and variant inputs at the top. Variant specifications/barcode live in a collapsed **More variant details** section; product description and tags live in a collapsed **Optional product details** section after the variant list. The controls remain part of the same form and continue to save through the existing product adapter.
- Stock is rendered as compact cards on phone-width screens and retains the data table on wider screens. Each stock row has a direct **Adjust stock** action. It passes the selected variant and location into the existing adjustment modal, resolving the owning product automatically; staff do not need to repeat category, product and variant selection. The modal returns to the screen from which it was opened after saving.
- Product cards provide an in-context stock shortcut that starts at the selected product's variants. Replenishment rows provide direct Shop and Godown adjustment actions for the corresponding variant/location. These shortcuts use the same `stockAdjustment()` flow and `DB.adjustStock()` backend operation; they do not create duplicate catalogue data. Replenishment is also presented as compact stock/target cards on phones, keeping the relevant adjust, target and transfer actions beside the quantities.
- Billing opens the existing per-item price confirmation as soon as a variant is selected. The extra intermediate **Add selected variant** tap is no longer required. Quantity and line discount remain editable before selection, and the existing bill-line price confirmation, permission, calculation and audit paths are retained.
- The purchase and transfer item entry already uses search-before-select variant fields; this refinement preserves that progressive search pattern. Purchase receiving, stock transfers, bill history and customer records now use action-first cards at phone widths, while retaining the existing full tables on larger screens. Important actions such as Receive stock, Dispatch/Receive transfer, Collect due, View/print, Customer history and Edit stay on the same card as the record. Customer selection remains searchable with the existing walk-in path and quick-create option.

No database migration is required for release 1.3.0. The changes are limited to frontend rendering/navigation, cache versioning, regression tests and documentation. Existing stock, sale, customer, product, category, variant, audit and permission records are not modified by deployment itself.
