# Deployment guide — release 1.3.0

## Before replacing the hosted front end

1. Download/retain a copy of the currently deployed repository and take a Supabase database backup.
2. Confirm the production project uses the existing Chandra Motor Works schema. Do not run the initial setup script over an already populated database.
3. Review the incremental migration in a staging Supabase project first.

## Database migration status for this release

Release 1.3.0 is a frontend-only mobile navigation refinement. It adds no database objects and has no new migration. The earlier billing price-override migration remains necessary if that feature is not yet installed; apply it only once, after checking the migration history and staging it first. Do not rerun `setup.sql` against a populated project.

## Existing Supabase project

1. If not already applied, run `supabase/migrations/20261213_cashbook_audit_permissions.sql` once.
2. Run `supabase/migrations/20261214_bill_line_price_overrides.sql` once in Supabase SQL Editor. This replaces the existing `complete_sale` function body only; it adds no table or column and preserves the function signature.
3. Verify the migration completes successfully. Check that `complete_sale` still has execute permission for `authenticated` and retains its security-definer/search-path settings.
4. In a staging account, complete a normal sale at the default price. Then complete a permitted one-time price override and verify `sale_lines.unit_price` and the `price_override` audit event.
5. Test an account without `price.write`: the UI should disable Adjust Price, and a direct attempt to call the RPC with `unit_price_override` must be rejected by the database.
6. Check invoice total, tax, stock deduction, payment collection and audit access after both sale paths.

The accent colour is stored in the existing `application_settings` key/value table, so it does not need a separate migration.

## New Supabase project

1. Run the updated `supabase/setup.sql` once in the new project.
2. Create the owner Auth user, then set the owner UUID using the owner-bootstrap instructions at the bottom of the setup script / README.
3. Run `supabase/migrations/20261213_cashbook_audit_permissions.sql` once.
4. Run `supabase/migrations/20261214_bill_line_price_overrides.sql` once. It reasserts the final sale RPC definition and authenticated grant.
5. Invite workers and assign their existing Auth UUIDs under Workers. Verify role permissions before production use.

## Replace the GitHub Pages front end

1. Keep a copy of the current deployment for rollback.
2. Extract `chandra-motor-works-mobile-ux-v1.3.zip` and upload the **contents** of the included project folder to the same GitHub Pages repository root. Preserve relative folders: `assets`, `css`, `docs`, `js`, `supabase`, `tests`, plus `index.html`, `.nojekyll`, `manifest.webmanifest` and `sw.js`.
3. Keep the existing production Supabase URL and publishable/anon key in `js/config.js`. Set `DEMO_MODE=false` only for the configured production Supabase build. Never add a service-role key or database password to frontend files.
4. Commit and publish using the same branch/root configuration already used by GitHub Pages.
5. Open the hosted URL and reload the app. The service-worker cache key is now `cmw-app-v1.3.0`; if a device still shows the old shell, close the installed app/browser tab, reopen the hosted URL, and refresh. Reinstall the PWA only if the old cache persists.
6. Sign in as Owner, Manager and Worker in staging/test accounts and run the role-specific checks before production rollout.

## Rollback

For a front-end rollback, restore the previous static project version. For a database rollback, use the pre-migration backup and a reviewed reverse migration; do not manually drop data tables or audit records. The new function is backward compatible for normal sale calls because the function signature is unchanged and `unit_price_override` is optional.
