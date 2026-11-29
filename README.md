# CashCart — Smart COD Commerce Engine

A polyglot persistence capstone: PostgreSQL 18 as the relational core,
MongoDB 8 for the product catalog slice. The domain is Cash-on-Delivery
(COD) e-commerce, with AI-driven RTO risk scoring and demand forecasting.

**Course:** Advanced Databases (UEF11) — Université Constantine 2 — 2026/2027

---

## Architecture at a glance

```
┌─────────────────────────────┐         ┌──────────────────────────────┐
│  PostgreSQL 18 (core)       │         │  MongoDB 8 (catalog slice)   │
│  • 10 tables in 3NF         │  JSON   │  • products collection       │
│  • composite type address_t │ ──────▶ │  • variants, media, reviews  │
│  • inheritance app_user     │ export  │  • stats (aggregated)        │
│  • PL/pgSQL functions       │         │  • 6 indexes                 │
│  • RLS + 3 roles            │         │                              │
│  • 50k+ orders (bulk seed)  │         │                              │
└─────────────────────────────┘         └──────────────────────────────┘
            │
            ▼
     exports/products.json  (one-way projection)
```

The relational core is the source of truth for orders, inventory, and COD
collection. The catalog slice lives in MongoDB because it is document-shaped
and read-heavy. A one-way projection keeps the two stores in sync.

---

## Quickstart (from zero)

```bash
# 1. Clone / enter the project
cd smart-cod-capstone

# 2. Create the shared export directory
mkdir -p exports

# 3. Start PostgreSQL + MongoDB
docker compose --profile sql --profile doc up -d

# 4. Wait for PostgreSQL to finish its init scripts (incl. 50k bulk orders)
docker compose logs -f postgres
#    ...until you see:  === CashCart bulk seed complete ===
#    then Ctrl+C

# 5. Wait for MongoDB to import the catalog
docker compose logs -f mongo
#    ...until you see:  === CashCart MongoDB seed complete ===
#    then Ctrl+C

# 6. Verify
docker compose ps
```

**Expected state after first boot:**

| Store                   | Count   |
| ----------------------- | ------- |
| PostgreSQL `product`    | ~2008   |
| PostgreSQL `"order"`    | ~50002  |
| PostgreSQL `order_item` | ~200000 |
| MongoDB `products`      | 2008    |

---

## Connect

```bash
# PostgreSQL
docker compose exec postgres psql -U cashcart_app -d cashcart

# MongoDB
docker compose exec mongo mongosh \
  -u cashcart_app -p cashcart_dev_2026 \
  --authenticationDatabase admin cashcart
```

**Connection strings (for FastAPI later):**

- PostgreSQL: `postgresql://cashcart_app:cashcart_dev_2026@localhost:5434/cashcart`
- MongoDB: `mongodb://cashcart_app:cashcart_dev_2026@localhost:27018/cashcart?authSource=admin`

> Note the **non-default host ports** (5434 and 27018) — chosen to avoid
> conflicts with any other Postgres/Mongo instance on the host.

---

## Reset (wipe everything and rebuild)

```bash
docker compose --profile sql --profile doc down -v
docker compose --profile sql --profile doc up -d
```

The `-v` is critical: it removes the `pgdata` and `mongodata` volumes so
init scripts run again.

---

## Sync MongoDB after changing PostgreSQL

If you modify product data in PostgreSQL, re-run the projection:

```bash
./sync_mongo.sh
```

This re-exports `products.json` from PostgreSQL and reloads the MongoDB
collection. It is idempotent (drops the collection before re-inserting).

---

## Folder map

```
smart-cod-capstone/
├── docker-compose.yml
├── README.md                     ← this file
├── decision_log.md               ← design decisions + justifications
├── sync_mongo.sh                 ← re-run PostgreSQL → MongoDB projection
├── .gitignore
├── exports/                      ← shared volume (products.json)
├── postgres/
│   └── initdb/
│       ├── 01_schema.sql         ← 10 tables, composite type, inheritance
│       ├── 02_plpgsql.sql        ← 3 functions, 2 triggers, 1 procedure
│       ├── 03_views.sql          ← 1 view + 1 materialized view
│       ├── 04_security.sql       ← 3 roles, GRANT/REVOKE, RLS
│       ├── 05_seed_reference.sql ← hand-written reference rows
│       ├── 06_seed_bulk.sql      ← 50k+ orders via generate_series
│       └── 07_export_products.sql← exports products.json for MongoDB
├── mongo/
│   └── initdb/
│       ├── 01_seed_products.js   ← imports products.json, creates indexes
│       └── 02_queries.js         ← 5 meaningful queries
└── docs/
    └── justification_B.md        ← why MongoDB for the catalog
```

---

## How each rubric requirement is met

### Component A — PostgreSQL object-relational core

| Requirement                              | Where             | Notes                                                                                                                                                                                |
| ---------------------------------------- | ----------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| ≥6 tables in 3NF with PK/FK/CHECK/UNIQUE | `01_schema.sql`   | **10 tables**: `app_user`, `client`, `seller`, `product`, `inventory`, `"order"`, `order_item`, `cod_collection`, `rto_risk_score`, `audit_log`                                      |
| Composite type                           | `01_schema.sql`   | `address_t` on `"order"` and `client`                                                                                                                                                |
| Array / collection column                | `01_schema.sql`   | `product.tags TEXT[]`                                                                                                                                                                |
| Inheritance                              | `01_schema.sql`   | `app_user` → `client`, `seller`                                                                                                                                                      |
| ≥2 functions, ≥1 trigger, ≥1 procedure   | `02_plpgsql.sql`  | **3 functions** (`fn_order_total`, `fn_rto_risk_tier`, `fn_place_cod_order`), **2 triggers** (`trg_audit_inventory`, `trg_product_seller_chk`), **1 procedure** (`proc_collect_cod`) |
| Transaction-safe critical operation      | `02_plpgsql.sql`  | `fn_place_cod_order` uses `SELECT ... FOR UPDATE` — prevents lost update / write skew on `inventory.qty`. Second guard: `CHECK (qty >= 0)`                                           |
| ≥1 view + ≥1 materialized view           | `03_views.sql`    | `v_order_summary`, `mv_seller_daily_cod` (+ unique index for `CONCURRENTLY`)                                                                                                         |
| Roles + GRANT/REVOKE + RLS               | `04_security.sql` | `app_read`, `app_write`, `admin`; RLS on `"order"`, `client`, `seller`                                                                                                               |

### Component B — MongoDB store

| Requirement                             | Where                              | Notes                                              |
| --------------------------------------- | ---------------------------------- | -------------------------------------------------- |
| Fitting engine chosen                   | `docs/justification_B.md`          | MongoDB (document store)                           |
| Native model (not a SQL copy)           | `mongo/initdb/01_seed_products.js` | Embedded `variants`, `media`, `reviews`, `stats`   |
| ≥5 meaningful queries incl. aggregation | `mongo/initdb/02_queries.js`       | 5 queries (2 aggregations, 1 text search)          |
| Written justification                   | `docs/justification_B.md`          | Access pattern, why MongoDB, what PostgreSQL loses |

---

## Testing the critical operation (concurrency)

```sql
-- As cashcart_app
-- Setup: product with qty = 2
SELECT product_id FROM product WHERE sku='SKU-TV-001';

-- Buyer 1 buys 2 (succeeds, stock → 0)
SELECT fn_place_cod_order(
  1, (SELECT product_id FROM product WHERE sku='SKU-TV-001'), 2,
  ROW('1 Rue Test','Constantine','Constantine','25000','DZ')::address_t
);

-- Buyer 2 buys 1 (fails — insufficient stock)
SELECT fn_place_cod_order(
  2, (SELECT product_id FROM product WHERE sku='SKU-TV-001'), 1,
  ROW('1 Rue Test','Constantine','Constantine','25000','DZ')::address_t
);
-- Expected: ERROR: Insufficient stock: available=0, requested=1
```

The `FOR UPDATE` lock serialises the two transactions on the inventory row:
the second waits, sees `qty = 0`, and raises. The `CHECK (qty >= 0)` would
catch any bypass.

---

## Testing the procedure (idempotent COD collection)

```sql
UPDATE "order" SET status='shipped' WHERE order_id = 1;
CALL proc_collect_cod(1::BIGINT, 85000.00::NUMERIC, 'agent-01'::TEXT);
CALL proc_collect_cod(1::BIGINT, 85000.00::NUMERIC, 'agent-01'::TEXT);

SELECT COUNT(*) FROM cod_collection WHERE order_id = 1;
-- Expected: 1  (the second call is a no-op thanks to UNIQUE(order_id) + ON CONFLICT)
```

---

## Testing RLS

```sql
-- As cashcart_app (table owner): see all orders
SELECT COUNT(*) FROM "order";

-- As app_read with client identity
SET ROLE app_read;
SET app.user_id = '1';
SET app.role = 'client';
SELECT COUNT(*) FROM "order";      -- only client 1's orders
RESET ROLE;

-- As app_read with seller identity
SET ROLE app_read;
SET app.user_id = '1';
SET app.role = 'seller';
SELECT COUNT(*) FROM "order";      -- only orders containing seller 1's products
RESET ROLE;
```

---

## The five MongoDB queries

Run them with:

```bash
docker compose exec mongo mongosh \
  -u cashcart_app -p cashcart_dev_2026 \
  --authenticationDatabase admin cashcart \
  --file /docker-entrypoint-initdb.d/02_queries.js
```

The queries demonstrate:

1. **Single-document fetch** by `product_id` (the core read pattern)
2. **Category + tag filter** (indexed array lookup)
3. **Aggregation** — average rating per seller (unwinds embedded reviews)
4. **Aggregation** — RTO rate rollup by category
5. **Full-text search** on title + description

---

## Troubleshooting

**PostgreSQL init aborted mid-way** — check `docker compose logs postgres | grep -i error`.
Postgres runs each init file as one implicit transaction; a single error skips
the rest of that file. Common causes:

- `BIGGENERATED` typo (should be `BIGINT GENERATED`)
- `CALL proc_collect_cod(1, ...)` without `::BIGINT` / `::TEXT` casts
- FK referencing `app_user` instead of `seller` / `client` (inheritance quirk)

**MongoDB says "products.json not found"** — the export step failed. Check:

```bash
docker compose exec postgres ls -la /exports/
```

**MongoDB says "Products already seeded, skipping"** — the `mongodata`
volume is not empty. Use `./sync_mongo.sh` to force a re-import, or `down -v`
for a full reset.

**`no such service: postgres`** — you forgot `--profile sql --profile doc`.
Every `docker compose` command must include both profiles.

---

## Deliverables checklist

- [x] Code + seed scripts (`postgres/initdb/*.sql`, `mongo/initdb/*.js`)
- [x] `docker-compose.yml` (lab-standard images, profiles)
- [x] `README.md` (this file)
- [x] `decision_log.md` (design justifications)
- [x] `docs/justification_B.md` (Component B write-up)
- [x] `sync_mongo.sh` (re-projection script)
- [ ] Written report (8–15 pages, separate document)
- [ ] Slide deck (10–15 slides, separate document)
- [ ] Oral defense + live demo

---

## License

Course project — not for redistribution.
