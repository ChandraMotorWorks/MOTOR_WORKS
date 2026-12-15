# Security and testing checklist

## Before real shop use

- [ ] Run `supabase/setup.sql` only in a new/test Supabase project first.
- [ ] Confirm the owner account is the only account with the Owner role.
- [ ] Confirm every worker uses an individual Supabase Auth identity.
- [ ] Never put the Supabase service-role key in client code.
- [ ] Verify `DEMO_MODE=false` and the project URL/publishable key are correct.
- [ ] Keep RLS enabled on all exposed tables.
- [ ] Check the product image bucket is public-read only because images are intended to be product photos, not customer documents.
- [ ] Use a strong password and enable the Supabase account protections available on the chosen plan.
- [ ] Configure project backups and understand the chosen plan's retention/recovery options.

## Local Demo Mode tests

From the project root, run `npm test` with Node.js 20 or later. This checks the local data adapter and representative shop workflows; it does not execute the Supabase SQL or replace tests against a real Supabase test project.

## Transaction tests

- [ ] Sale succeeds with sufficient stock and deducts exactly the sold quantity.
- [ ] Sale is rejected when stock is insufficient; no bill, payment or stock movement is left behind.
- [ ] Repeating a request with the same idempotency key does not create a second sale.
- [ ] A multi-line sale containing the same variant twice checks the total requested quantity.
- [ ] Two users selling the last units concurrently cannot create negative stock.
- [ ] Price changes preserve prior price history and do not modify historical sale snapshots.
- [ ] Stock adjustment cannot make a balance negative.
- [ ] Dispatch reduces source stock once; a second dispatch is rejected.
- [ ] Receive adds destination stock once; a second receipt is rejected.
- [ ] Purchase receipt adds stock once; a second receipt is rejected.

## Permission tests

- [ ] Worker can read the catalogue/stock, create bills, collect outstanding payments, manage customers, create/edit products, adjust stock, create/receive transfers and create/receive purchases under the migration's default mapping.
- [ ] Worker cannot change prices, manage user accounts, change shop settings, view reports by default, or read another worker's cashbook/audit history.
- [ ] Manager has its seeded operational permissions but does not receive price.write by default; it cannot manage workers or change global settings.
- [ ] Owner can explicitly grant price.write through Workers → Role permissions when business policy allows it; team.manage and settings.write remain owner-only.
- [ ] Disabled membership cannot read shop data or call privileged RPCs.
- [ ] An authenticated user who is not a shop member cannot read shop records.

## Operational tests

- [ ] Create a category and product after app deployment; verify the product is immediately selectable for billing and stock management.
- [ ] Upload a product image and verify the same image appears in catalogue, billing selection, stock, price management, replenishment, transfer and purchase screens without duplicate product_images records.
- [ ] Confirm the mobile navigation drawer closes with its X button, outside tap and Android/browser back action.
- [ ] Switch light/dark themes, reload the app and verify the selected theme persists.
- [ ] Change a price using the slider, then exact manual entry; confirm both persist to the same variant and create price_history records.
- [ ] Add worker cashbook credits/debits, verify opening/closing balances and next-day carry-forward, then add an owner correction, confirm only the net adjustment is posted, and confirm the original transaction remains unchanged.
- [ ] Confirm owner can view all worker cashbooks and activity audit; confirm a worker can only view their own cashbook and cannot read or mutate audit_events.
- [ ] Search customer by mobile number and verify duplicate phone numbers are rejected.
- [ ] Complete a bill, print/save as PDF and verify bill snapshots.
- [ ] Check partial payment, later payment collection, paid/partial status and overpayment rejection.
- [ ] Check replenishment with target quantity, Main Shop stock and Godown stock.
- [ ] Verify report period boundaries and CSV export.
- [ ] Check session expiry, sign-out and account disablement.
- [ ] Verify no write operation is queued when offline; reconnect and make a fresh, deliberate transaction.

## Interface configuration notes

- Tags are intentionally hidden from the day-to-day product and customer UI. Existing tag associations remain stored and are preserved when records are edited.
- Product catalogue category filtering is multi-select; the product editor category assignment is single-select and preselects the saved category.
- The default catalogue density is four columns on desktop and two on mobile; users can adjust density in the interface.
- Appearance settings centralize the accent, sidebar and light/dark surface colours. Semantic success and error colours remain reserved for status feedback.

## Known limitation

The project has been checked for JavaScript syntax and local Demo Mode data workflows. The incremental SQL migration has not been executed against your Supabase project, the UI could not be fully exercised in a real browser automation session in this environment, the app has not been tested with your real shop data, and it has not been independently penetration-tested. Execute the above checklist in a test project before relying on it for cash, stock or tax records.
