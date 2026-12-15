# Test report — release 1.4.0

## Automated checks completed in this build

| Check | Result |
|---|---|
| `node --check js/app.js` | Passed |
| `node --check js/services/store.js` | Passed |
| `node --check sw.js` | Passed |
| Inline `index.html` startup script syntax (`node --check`) | Passed |
| `npm test` Demo Mode workflow suite | Passed |
| Product category tile markup, multi-select rail and product edit category persistence assertions | Passed (source regression tests) |
| Product and customer tag UI removal plus existing tag metadata preservation assertions | Passed (source regression tests) |
| Unit-aware product stock summary assertion | Passed (source regression test) |
| Dashboard permission-aware stock/sales loading assertion | Passed (Demo Mode data-adapter test) |
| Full appearance palette settings persistence and early-load restoration assertions | Passed (source regression tests) |
| Stock row inline adjustment and Replenishment exact variant/location shortcuts | Passed (source regression tests) |
| Billing line-price override, audit and unchanged catalogue price | Passed (Demo Mode workflow test) |
| Cashbook one-day hourly grouping and local transaction-time assertions | Passed (source regression tests) |
| Cashbook credit/debit/correction, date filtering and balance carry-forward | Passed (Demo Mode workflow tests) |
| CSS parser (`tinycss2`) | Passed: 657 rules parsed, zero parse errors |

## What Demo Mode tests exercise

The workflow suite uses the application's actual Demo Mode data adapter. It creates products/variants and opening stock, changes prices and price history, adjusts stock and rejects negative balances, calculates replenishment, completes sales and one-time bill-line price overrides, checks audit records and date ranges, collects payments, prevents overpayment/duplicate bills, completes transfers and purchase receipt, validates customer phones, tests dashboard permission options and exercises cashbook corrections/carry-forward and role permission persistence.

## Browser / visual limitation

The release was reviewed at source and responsive-CSS level. A headless Chromium load attempt timed out in this environment before a browser-driven interaction run could be completed. Therefore, category tile tapping, actual touch target feel, responsive overflow, modal rendering and one-day cashbook visual layout have **not** been marked as interactive browser tests. Please validate on the actual Android phone after deployment.

## Not tested against production services

- No connection to the live Supabase project was available. No live SQL migration was run because this release has no new migration.
- Production RLS and Owner/Manager/Worker access, live stock transactions, audit actor/timestamp values, Storage, Realtime and payment/billing data were not tested against the real shop database.
- Actual Android PWA install/update, physical printer/browser print output, and a second device were not tested.
- GitHub Pages deployment was not performed in this environment.

Do not interpret the untested items as passed. Use a staging Supabase project and a phone test before relying on the updated front end for live shop operations.
