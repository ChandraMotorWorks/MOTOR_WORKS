# Business configuration decisions

The following assumptions are explicit and should be confirmed before production accounting use. Release 1.4.0 hides tags in the UI but keeps existing tag data and relationships intact:

| Topic | Current implementation default | Where to change / next decision |
|---|---|---|
| Locations | Main Shop and Godown are seeded as database rows | Settings can add more locations; change their labels if needed |
| Price types | Retail price is used by billing | Schema supports `price_type`; wholesale/customer-specific price selection is not wired into the UI |
| GST | Shop-wide tax rate defaults to 0% | Settings; statutory GST invoice logic still requires a separate requirements pass |
| Discounts | Per-line and bill-level amount discounts | Discount approval limits are not configured |
| Payment methods | Cash, UPI, card, bank transfer | Payment references are optional; settlement reconciliation not implemented |
| Credit / outstanding | Partial payment and balance due can be recorded | Customer credit limits, ageing and collection reminders are not implemented |
| Returns | Not enabled | Decide full/partial return, restock, refund and credit-note rules |
| Stock transfers | Dispatch then receive | In-transit stock is implied by transfer status, not included in available location stock |
| Units | Free-text unit per variant; numeric quantities support fractions | Define allowed units and conversion rules if the shop sells in multiple units |
| Worker access | Worker, Manager and Owner roles | Adjust role-permission seed rows in setup SQL to match actual staff duties |
| Bill number | Prefix + financial year + sequential number | Confirm preferred format and any statutory numbering needs |
| Product images | Public-read product image bucket | Use private storage and signed URLs if product photos must be restricted |
| Purchases | Purchase request and receive into location | Supplier invoice, tax, payment and landed-cost accounting not implemented |

## Data ownership

Product, variant, category, tag, location, customer, supplier, price, stock, bill, transfer and purchase records are stored in Supabase in production mode. Tags are not currently exposed as a product/customer workflow in the UI; existing stored tag records and links are preserved. Product/variant and sale identifiers are UUID-based. Sales keep product/variant text snapshots so later catalogue edits do not change old receipts.
