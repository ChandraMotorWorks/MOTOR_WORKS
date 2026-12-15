# Implementation summary — release 1.4.0

## Delivered

- The home page is product-first: active products, variants, categories, images, current prices and (when permitted) stock quantities grouped by unit. It no longer adds unlike units into a misleading total.
- Product categories are displayed as compact horizontal icon tiles with product/variant counts. Catalogue filtering supports multiple selected categories. Product edit uses a horizontal category picker with the existing category preselected and saved through `category_id`.
- Tag controls and tag management UI are removed. Existing tags/tag associations are not deleted and are carried through product/customer edits so saved records are not silently cleared.
- Catalogue grid density defaults to 4 cards per row on desktop and 2 on phones. Users can adjust desktop density from 2–5 and phone density from 1–3. Stock phone cards use the same mobile density preference.
- Stock supports compact location chips and status filters. Adjusting stock expands the editor inside the selected row/card; product and replenishment shortcuts retain their selected item/location. Movement history is collapsed inside the editor.
- Price management retains inline, expandable slider/exact editing in the row/card.
- Accent, sidebar, light/dark backgrounds and card surfaces are configurable. Advanced controls also configure main text, muted text and borders independently in Light and Dark modes. Text contrast on accent buttons and the sidebar is calculated from the selected colour; semantic success/warning/error colours remain separate.
- A one-day cashbook history is grouped by hour and each transaction shows its local time to seconds. Daily balances remain visible. Export and print buttons wrap at phone widths.
- Bumped the service-worker cache version to `1.4.0`.

## Files changed in this release

`index.html`, `css/styles.css`, `js/app.js`, `sw.js`, `package.json`, `tests/demo-workflows.mjs`, `README.md`, and the documentation in `docs/`.

The existing `js/services/store.js`, Supabase schema, SQL migrations, RPCs, RLS policies, role permissions and data relationships are carried forward unchanged from the previous release.

## Preservation notes

No product, category, variant, stock, customer, cashbook, bill, payment, audit, image or tag record is deleted or reset. Product/customer tag relations remain stored but are no longer presented as editable UI controls. Quantities remain stored in each variant's existing unit and at each existing location.

## Database impact

No new migration is required for release 1.4.0. It uses existing `categories` and `application_settings` storage. The previous 20261213 cashbook/audit/permissions and 20261214 bill-line price-override migrations are still required if those prior features have not yet been installed. See `DEPLOYMENT.md`.
