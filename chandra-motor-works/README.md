# Chandra Motor Works — Shop Management System

**Release 1.4.0** · Mobile-first HTML/CSS/Vanilla JavaScript app for GitHub Pages, with Supabase for shared shop data, authentication, storage and database transactions.

## What's included

| Area | Current workflow |
|---|---|
| Overview | Product-first dashboard with active product/variant/category counts, product images and live price ranges; optional stock summaries are grouped by unit, never mixed into one total |
| Products | Product/category browsing with horizontal multi-select category tiles, searchable product cards, product images, edit/archive, variants and SKU |
| Product editing | Compact horizontal single-category picker with existing category preselected; specifications/barcode and product notes are collapsed; tags are hidden in the UI while existing tag data is retained |
| Catalogue density | User-adjustable cards per row: desktop 2–5 (default 4), phone 1–3 (default 2) |
| Price management | Inline slider or exact-price editor inside the selected product row/card; price history remains available |
| Stock | Main Shop/Godown location chips, All/In stock/Out filters, inline row/card adjustment, Stock In/Out, slider/exact quantity, reason and collapsed movement history |
| Billing | Progressive product selection, per-item price confirmation, permission-checked one-time price override, customer/Walk-in, taxes, payment and invoice |
| Customers | Search and edit customers, quick selection during billing, Walk-in sales and empty states; existing tag associations are retained but not shown |
| Transfers / purchases | Existing stock transfer, dispatch/receive and purchase receiving flows with mobile action cards |
| Replenishment | Shop target, Godown reserve stock, shortage suggestions and direct adjustment actions |
| Cashbook | Per-worker ledger, dated filters, daily opening/closing balance, one-day hourly transaction timeline, exact local times, CSV and print |
| Reports / audit | Existing reports, exports and owner activity log with date, worker and action filtering |
| Settings | Shop details, Light/Dark Mode, accent colour, sidebar colour, light/dark page backgrounds, card surfaces, text, muted text and borders, plus display density |
| PWA | Installable shell and static asset cache; cache version `1.4.0` |

## Demo Mode and Supabase Mode

The source defaults to Demo Mode and uses browser `localStorage` sample records. Demo data stays on that browser/device and is not shared or suitable for production.

For shared shop data, edit `js/config.js` with your Supabase project URL and publishable/anon key, then set `DEMO_MODE=false`. Never put a Supabase service-role key in client code.

For a brand-new test project, run `supabase/setup.sql` once, then apply the existing incremental migrations required by the feature set. For an existing populated project, do **not** rerun `setup.sql`. Check migration history first:

- `20261213_cashbook_audit_permissions.sql` for the previous cashbook/audit/permission features.
- `20261214_bill_line_price_overrides.sql` for the previous bill-line price override feature.

**Release 1.4.0 adds no SQL migration and does not change database schema or stored records.** Existing product/customer tag associations remain stored; only their UI is removed.

## Test locally

Use Node.js 20 or later:

```bash
npm test
```

To preview the app, run an HTTP server from the project root:

```bash
python -m http.server 8000
```

Then open `http://localhost:8000`. Do not open the app with a `file://` URL.

## GitHub Pages deployment

Extract the release ZIP and upload the **contents** of its project folder to the repository root, keeping `index.html`, `css/`, `js/`, `assets/`, `manifest.webmanifest`, `sw.js` and other folders in place. Keep your current GitHub Pages Actions workflow and production `js/config.js` values. After deployment, refresh/reopen the site so the `cmw-app-v1.4.0` service-worker cache is installed.

See `docs/ARCHITECTURE.md`, `docs/IMPLEMENTATION-SUMMARY.md`, `docs/TEST-REPORT.md` and `docs/DEPLOYMENT.md` for the current details and testing limitations.
