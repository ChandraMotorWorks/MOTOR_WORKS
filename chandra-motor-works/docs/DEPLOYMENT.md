# Deployment guide — release 1.4.0

## Before replacing the hosted front end

1. Download the current GitHub repository as a rollback copy.
2. Take a Supabase backup using your normal project backup process.
3. Confirm that `js/config.js` in the build contains the correct Supabase project URL and publishable/anon key, and that `DEMO_MODE=false` for production. Never add a service-role key to the front end.

## Database migration status

**Release 1.4.0 needs no SQL migration.** It only uses existing product/category/variant/stock data and existing `application_settings` key/value rows. It does not add columns, tables, RPCs or policies.

Keep the previous migration prerequisites:

- `supabase/migrations/20261213_cashbook_audit_permissions.sql` is needed for the existing cashbook/audit/role-permission features if it has not already been applied.
- `supabase/migrations/20261214_bill_line_price_overrides.sql` is needed for the previous bill-line price override feature if it has not already been applied.

Check migration history before applying either. Apply a missing migration once in staging first. Do not run `supabase/setup.sql` over an existing populated production database.

## Replace the GitHub Pages front end

1. Keep a copy of the current deployed repository for rollback.
2. Extract `chandra-motor-works-v1.4.0.zip`.
3. Upload the **contents** of the included project folder to the same GitHub Pages repository root. `index.html` must remain at the root, with `assets/`, `css/`, `docs/`, `js/`, `supabase/`, `tests/`, `.nojekyll`, `manifest.webmanifest` and `sw.js` beside it.
4. Keep the production Supabase URL and publishable/anon key in `js/config.js`. The repository ZIP from this build retains the supplied project configuration; verify it before committing.
5. Commit and push through the same branch/deployment workflow already used by GitHub Pages.
6. Wait for the new Actions run to complete, then open the published URL. The service worker cache key is `cmw-app-v1.4.0`. Close old tabs/installed app windows, reopen the site and refresh if an old shell is still shown.
7. Sign in with staging Owner, Manager and Worker accounts. Verify product-category editing, stock adjustments at both locations, price editing permissions, billing, cashbook filters and exports before production rollout.

## Local preview

Do not open `index.html` directly with a `file://` URL. Use VS Code Live Server or run:

```bash
python -m http.server 8000
```

Then open `http://localhost:8000`.

## Rollback

For a front-end rollback, restore the previous static project version from the saved repository copy. Release 1.4.0 makes no database schema or stored-record changes, so no database rollback is required for this release.
