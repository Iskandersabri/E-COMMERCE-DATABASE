# CashCart — Decision Log

Every non-trivial design choice, with its justification.

## D1 — Domain: COD e-commerce

COD introduces three distinct workloads: transactional core (orders,
inventory), document-shaped catalog, and analytical risk features. This
makes it a natural fit for polyglot persistence.

## D2 — Composite type `address_t`

Shipping address is a value object: no identity of its own, always read as a
unit. Wrapping it in a composite type keeps the `order` row narrow and gives
the API a 1:1 Pydantic mapping.

## D3 — Inheritance `app_user` → `client` / `seller`

PostgreSQL inheritance does not enforce FK targets on the parent and does
not inherit PRIMARY KEY / IDENTITY. We accept this trade-off because it
demonstrates the Ch.3 feature; we compensate with:

- a shared `SEQUENCE app_user_id_seq` (instead of IDENTITY, which cannot
  be inherited),
- explicit `UNIQUE(user_id)` on `client` and `seller` so FKs can reference
  them,
- a trigger `trg_product_seller_chk` enforcing that `product.seller_id`
  references an actual seller.

## D4 — `product.tags TEXT[]`

Tags are a small unordered set filtered by containment (`@>`). A junction
table would be 3NF-correct but operationally heavy for this access pattern.
The array is also the target of the GIN index in Component C.

## D5 — Critical operation: `fn_place_cod_order`

Prevents lost update / write skew on `inventory.qty` via `SELECT ... FOR
UPDATE` on the inventory row. The `CHECK (qty >= 0)` constraint is a
belt-and-braces guard. Entire function body runs in the caller's transaction
— failure rolls back everything.

## D6 — `proc_collect_cod` with `ON CONFLICT DO NOTHING`

The `UNIQUE(order_id)` on `cod_collection` plus `ON CONFLICT DO NOTHING`
prevents double-collection (a real financial anomaly) idempotently.

## D7 — Audit via generic `audit_log` (JSONB)

One table audits many source tables without schema change per table. The
trigger `trg_audit_inventory` writes here on every inventory change,
demonstrating the JSONB column.

## D8 — MongoDB for the catalog

See `docs/justification_B.md`.

## D9 — Export via `\copy` with custom delimiters

`07_export_products.sql` uses `\copy` with `\x01` delimiter and `\x02`
quote to avoid JSON escaping issues inside a CSV-like output. A production
system would use `COPY ... TO` directly or a CDC pipeline.

## D10 — One-way projection (PostgreSQL → MongoDB)

For the capstone, the sync is manual: export JSON from PostgreSQL, import
into MongoDB via `sync_mongo.sh`. A production system would use an outbox
table + worker or a CDC tool. This is documented as a trade-off in the
justification.
