# Chandra Motor Works — application architecture (release 1.4.0)

## Runtime

```text
Phone / desktop browser
  ├─ index.html                 Theme preload, PWA entry point
  ├─ css/styles.css             Responsive components and theme tokens
  └─ Vanilla JS ES modules
       ├─ js/app.js             Routes, screens, forms and UI interactions
       ├─ js/services/store.js  Demo Mode / Supabase data adapter
       ├─ js/supabase-client.js Lazy Supabase client
       └─ js/config.js          Supabase URL, publishable key, Demo Mode flag
                 │
                 ▼
              Supabase
                ├─ Auth identities and shop memberships
                ├─ PostgreSQL, RLS and permission-checked RPCs
                ├─ Product image Storage
                └─ Realtime refresh notifications
```

The app remains a static HTML/CSS/JavaScript application hosted from a GitHub Pages-compatible relative path. No app server or new runtime dependency was added. Existing tables, UUID relationships, auth users, RLS policies and RPC signatures are retained.

## Product-first overview

The home screen presents the product catalogue first: active product count, variants, categories, product images, current price or price range, and stock by unit for users with stock permission. Stock quantities are grouped only when units match. It no longer presents one combined total of pieces, metres, kilograms or other unlike units. Secondary panels show in-stock variants, out-of-stock variants and low-stock lines; sales figures appear only for users with `sales.read`.

## Categories, product editing and catalogue density

- The product catalogue filter is a horizontally scrollable row of compact category tiles. Each category shows product and variant counts. Multiple categories can be selected together; **All** clears the selection.
- The product edit form uses a compact horizontal single-choice category rail. The product's current category is preselected. The selected ID is posted through the form's hidden `category_id` field, preventing category reset when another field is edited.
- Product and variant metadata fields remain out of the way. Specifications and barcode are collapsed under variant details; product description is collapsed at the bottom of the product form.
- Tag controls and the Tags screen are not exposed in the UI. Existing product/customer tag associations remain in storage and are preserved when records are edited; this release does not delete tag tables or links.
- Catalogue and stock-card density can be set independently: 2–5 columns for desktop/large screens and 1–3 columns for phones. Defaults are four desktop columns and two phone columns. Values are stored in the existing `application_settings` key/value table.

## Stock workflow

`renderStock()` reads existing product variants, stock balances and locations. Location filters are compact icon chips (All, Main Shop, Godown); stock status is a segmented All / In stock / Out of stock filter backed by actual location balances.

The stock table remains available on wider screens. Phone screens use compact cards. **Adjust** expands controls inside the selected row/card: Stock In/Out, exact quantity, slider, optional reason, save and a collapsed Movement History section. A location-row action already knows the variant and location, so it does not restart category/product/variant navigation. Product-card shortcuts and Replenishment shortcuts open the same item/location inline editor. The separate **Find an item** action remains as a fallback when staff start without a selected row.

The Find an item workflow defaults to Main Shop when a matching location exists; the Godown remains a separate reserve location. Existing location IDs are not changed. Adjustments continue through `DB.adjustStock()` and the existing `record_stock_adjustment` RPC. Database permission checks and negative-stock protection remain authoritative.

## Price management and billing

Price management expands its slider/exact editor inside the selected desktop row or phone card. It saves through the existing price update path and price history. Billing continues to request price confirmation for each item before adding it to the cart. A permitted user may adjust only that bill line; the original catalogue price remains unchanged.

For Supabase mode, `complete_sale` receives the original expected price and optional `unit_price_override`, checks `price.write` on the server, calculates the bill using the actual line price and writes the actual unit price to `sale_lines`. A price override writes a linked audit event. This is covered by the carried-forward `20261214_bill_line_price_overrides.sql` migration; release 1.4.0 introduces no changes to that RPC.

## Cashbook

The cashbook keeps per-worker credit/debit entries, append-only corrections, opening/closing carry-forward, worker filtering, CSV and print. Multi-day filters show the period history in a table. When the selected range is exactly one business date, transaction history is grouped by local hour; each transaction displays its local time to seconds, direction, description, amount and correction action where permitted. The daily balance summary remains visible above the hourly timeline.

The Transactions CSV, Balance CSV and Print controls wrap responsively on narrow screens rather than overlapping.

## Appearance and display preferences

Settings stores these values in the existing `application_settings` table:

- `accent_color` — primary actions, active navigation, selected tiles and sliders.
- `sidebar_color` — navigation background, with text contrast chosen automatically.
- `light_background` / `dark_background` — page backgrounds.
- `light_surface` / `dark_surface` — cards, panels, modal and top-bar surfaces.
- `light_ink` / `dark_ink`, `light_muted` / `dark_muted`, `light_line` / `dark_line` — main text, secondary text and borders in each mode. The settings UI keeps these advanced controls collapsed by default.
- `catalog_columns` / `mobile_grid_columns` — card density.

`index.html` reads the local appearance cache before CSS loads to avoid a default-green flash. `js/app.js` loads saved application settings on startup and recalculates the accent and its readable foreground colour. Light/Dark mode remains user-selectable. Success, warning and error indicators retain separate semantic colours rather than inheriting the accent.

## Cash, stock and security model preserved

- Product images remain attached at product level and are reused across screens.
- Stock balances remain keyed by `(variant_id, location_id)` with append-only stock movements.
- Sales, payments, transfers, purchases and stock adjustments continue through existing adapter/RPC operations.
- Existing Owner, Manager and Worker roles and permission checks are unchanged.
- Realtime refresh is deferred while the user has an active modal or bill cart.
- The PWA service worker caches the app shell only; it does not queue transactions offline.

## Files changed in release 1.4.0

- `js/app.js`: product category tile selection, unit-aware stock summary, product-first dashboard, existing inline stock/price/cashbook interactions.
- `css/styles.css`: category rail, editable card density, theme surfaces, responsive stock/cashbook layouts and compact category tiles.
- `index.html`: early theme preload with contrast-aware accent/sidebar foregrounds.
- `sw.js`: cache key bumped to `cmw-app-v1.4.0`.
- `package.json`: version set to `1.4.0`.
- `tests/demo-workflows.mjs`: regression assertions for category selection, tag UI removal, unit-safe stock summaries, permission-aware dashboard and single-day cashbook timeline.
- `README.md` and `docs/*`: updated implementation, architecture, deployment and testing notes.

## Database impact

**No new SQL migration is required for release 1.4.0.** The release uses existing categories and `application_settings` key/value rows. It does not add, remove, rename or truncate tables/columns, change RPC signatures, modify RLS policies, or delete existing records. Existing tag associations are retained but hidden from the application UI.

For a production project, the earlier `20261213_cashbook_audit_permissions.sql` and `20261214_bill_line_price_overrides.sql` migrations remain prerequisites for the corresponding earlier features if they have not already been applied. Do not rerun `supabase/setup.sql` on a populated database.
