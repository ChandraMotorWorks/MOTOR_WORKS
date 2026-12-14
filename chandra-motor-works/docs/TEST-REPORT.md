# Test report — mobile UX refinement (release 1.3.0)

## Automated checks completed

| Check | Result |
|---|---|
| `node --check` for all project JavaScript files | Passed |
| Inline startup script syntax check | Passed |
| `npm test` Demo Mode workflow suite | Passed |
| Mobile UX source regression assertions (collapsed product details, direct stock entry points, mobile card layouts for stock, bill history, customers, purchases, transfers and replenishment, billing auto-confirm prompt) | Passed |
| Variant-to-product resolution for direct stock shortcuts | Passed |
| Mobile list action presence for due collection and purchase receiving | Passed (source regression assertions) |
| Product and variant creation / opening stock | Passed |
| Stock adjustment and negative-stock protection | Passed |
| Replenishment, transfer dispatch/receive and purchase receiving | Passed |
| Sale tax/total calculation, payment collection and overpayment protection | Passed |
| Bill idempotency and stale catalogue-price conflict | Passed |
| Bill-line override stores the actual adjusted price | Passed |
| Bill-line override leaves catalogue price unchanged | Passed |
| Demo audit event includes original/adjusted price and sale reference | Passed |
| Demo audit date-range filtering returns the override event | Passed |
| Customer create/search data validation and duplicate phone rejection | Passed |
| Cashbook credit/debit, corrections and next-day carry-forward | Passed |
| Worker permission mapping persistence in Demo Mode | Passed |
| CSS parser syntax scan | Passed (no parser errors) |
| Migration/function consistency review | Passed (static review only) |
| ZIP integrity check (`unzip -t`) | Passed |

## Browser test attempt and limitation

A headless Chromium smoke test was prepared for a 390 × 844 phone viewport to exercise product edit accordions, mobile stock cards, direct row-level adjustment, product-card shortcuts, billing price confirmation, exact price override and horizontal overflow. The execution environment blocked navigation to both the local HTTP test server and the local project file (`ERR_BLOCKED_BY_ADMINISTRATOR`) before the app could load. Therefore, this browser test did not run and no visual/mobile interaction result is claimed.

## What the automated test suite does not exercise

The Node test suite exercises the real Demo Mode data adapter. It does not execute the browser UI, click through the new stock or billing modals, render phone breakpoints, print invoices, or connect to Supabase. Therefore, the UX interactions and visual appearance have received source-level and responsive-CSS review, not a completed hands-on phone/browser acceptance test.

## Not tested in this environment

- The Supabase migration was not executed. No live project credentials or PostgreSQL server/`psql` executable were available.
- Owner/Manager/Worker RLS enforcement and a live denied price override for an account without `price.write` need a staging Supabase test.
- Real database audit timestamps/actors, multi-device Realtime, Storage, payment collection and production billing were not exercised against a real shop database.
- Actual Android/iOS screen readers, touch interactions, viewport overflow, PWA installation/update and invoice printing require a final device test.
- GitHub Pages deployment was not performed.

Do not interpret the untested items as passed. Run the migration in a staging Supabase project and follow the deployment checklist before using the build with live shop data.
