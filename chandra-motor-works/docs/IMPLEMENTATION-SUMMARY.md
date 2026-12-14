# Implementation summary — mobile UX refinement (release 1.3.0)

## Delivered changes

- Stock adjustment now uses progressive Category → Product → Variant → Quantity/Location selection. Shop and Godown are exclusive icon tiles; Stock In/Out are visible action tiles; quantity slider and exact input share one value.
- Stock list filters are compact and filter the actual quantity rows: All, In stock and Out of stock.
- Billing uses progressive product browsing and asks for a price decision for every item before adding it. A permitted user can choose a bill-line-only adjusted price using slider or exact entry. The original catalogue price remains unchanged.
- `complete_sale` checks `price.write` server-side, uses the adjusted unit price for all bill calculations and invoice snapshots, and records override details in the existing audit log.
- Fixed the audit UI `localDateFrom is not defined` ReferenceError by adding the missing local-date helper in `js/app.js`.
- Added configurable accent presets and a custom colour setting, persisted via the existing `application_settings` key/value store and preloaded from local cache to avoid a green flash.
- Improved customer selection in billing with search, Walk-in sale and quick customer creation. Empty customer lists now explain the available next step.
- Added search-before-select variant controls to purchase and transfer forms.
- Product edit now places variant specifications/barcode and product description/tags in collapsed optional sections, with product metadata at the end of the form.
- Stock rows now have direct in-context adjustment actions. On mobile, stock rows become compact cards; selecting Adjust opens the selected variant and location directly.
- Product cards can start stock adjustment at that product's variant list; replenishment rows can start directly at the relevant Shop or Godown adjustment. Saving returns the user to the originating screen.
- Billing now opens the price-confirmation step immediately when a variant is tapped, removing the extra Add-selected-variant tap.
- Bill history, customer records, stock transfers, purchases/receiving and replenishment now switch from wide tables to action-first cards on phones; the full tables remain available on desktop. The main task button is kept beside its record rather than at the far right of a horizontally scrolling table.
- Bumped the service-worker cache key so browsers fetch the new app shell.

## Main files changed

`index.html`, `css/styles.css`, `js/app.js`, `js/services/store.js`, `supabase/setup.sql`, `supabase/migrations/20261214_bill_line_price_overrides.sql`, `sw.js`, `package.json`, `tests/demo-workflows.mjs`, and the documentation under `docs/`.

## Preserved

The app remains Vanilla JavaScript ES modules, static-hosted and GitHub Pages compatible. Existing Supabase Auth identities, Owner/Manager/Worker roles, UUID relationships, product/variant/category records, product images, pricing history, stock balance and movement tables, stock RPCs, purchase/transfer functions, payment collection, sales snapshots, RLS, cashbook and realtime architecture are retained. No live database rows were deleted or reset. No new runtime dependency was introduced.

## Database migration

Existing Supabase databases must apply `supabase/migrations/20261214_bill_line_price_overrides.sql` once after the schema and the 20261213 cashbook/audit/permissions migration. Fresh installs can use the updated `supabase/setup.sql`, then apply the 20261213 migration; the 20261214 migration is also safe to apply to keep fresh and upgraded deployments in step. See `DEPLOYMENT.md`.

## Database impact of release 1.3.0

No database schema, RPC, RLS policy, table, column or stored record changes are introduced by the navigation refinement. No additional Supabase migration is required for release 1.3.0. Keep the previously supplied 20261214 bill-line price-override migration requirement for databases using that billing feature.
