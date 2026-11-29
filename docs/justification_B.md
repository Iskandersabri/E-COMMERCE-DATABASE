# Component B — Why MongoDB for the Product Catalog

## 1. The access pattern

The product catalog in CashCart is read-heavy and deeply nested. Every product
page render needs the title, description, all variants (color, size, price,
stock hint), all media (images, videos), all reviews, and aggregate stats in
a single user request. The write pattern is infrequent (sellers edit a product
a few times per month) and schema-flexible (a phone has `storage` variants,
a TV has `screen_size`, a shoe has `size` — different attributes per category).

## 2. Why MongoDB fits this access pattern

- **One document = one product page.** A product render is a single
  `findOne({product_id})` — no joins, no N+1 queries, no application-side
  assembly. In PostgreSQL this would be a 5-table join (`product`,
  `product_variant`, `product_media`, `review`, `product_stats`) repeated on
  every page view.
- **Schema flexibility.** Adding a new attribute (e.g. `battery_life` for
  phones) is a write, not a migration. PostgreSQL would require an `ALTER
  TABLE` on a shared table — disruptive and slow.
- **Embedded arrays are first-class.** Variants and reviews live inside the
  document, so filtering on `variants.sku` or aggregating `reviews.rating`
  is a native operation, not a join.
- **Text search is built in.** MongoDB's text index gives us title+description
  search without adding `tsvector` columns and triggers in PostgreSQL.

## 3. What we would lose by keeping it in PostgreSQL

- **Read latency.** The 5-table join is measurably slower than a single
  document read, especially under concurrent dashboard load.
- **Schema agility.** Every new attribute would be a migration across shared
  tables, slowing the seller-facing product editor.
- **Application complexity.** The FastAPI backend would need to assemble
  product pages from 5 result sets and cache the composition — extra code,
  extra bugs.

## 4. What we lose by moving it to MongoDB (honest trade-off)

- **Cross-store consistency.** The PostgreSQL `product` table remains the
  source of truth for orders (which must reference a stable `product_id`).
  We keep the two stores in sync via a one-way projection: PostgreSQL exports
  `products.json`, MongoDB imports it. This is acceptable for the capstone
  because the catalog changes rarely; a production system would use a CDC
  (change data capture) pipeline or an outbox table + worker.
- **Joins with relational data.** Reports that combine product metadata with
  order data must be done in PostgreSQL (or in the application), not in
  MongoDB.
- **Transactional guarantees.** MongoDB 8 supports multi-document
  transactions, but we deliberately keep the catalog outside the order
  transaction path so the two stores' failure domains stay separate.

## 5. The five queries

The MongoDB side implements five meaningful queries (see
`mongo/initdb/02_queries.js`):

1. **Single-document fetch** by `product_id` — the core read pattern.
2. **Category + tag filter** — indexed array lookup for catalog browsing.
3. **Aggregation** — average rating and review count per seller (unwinds
   embedded reviews, no JOIN needed).
4. **Aggregation** — RTO rate rollup by category (from embedded `stats`).
5. **Full-text search** — title + description via a native text index.

## Conclusion

MongoDB is the right engine for the catalog slice because the access pattern
is document-shaped (one product = one read), the schema is genuinely
heterogeneous across categories, and the read:write ratio strongly favours a
denormalized representation. The relational core (orders, inventory, COD
collection) stays in PostgreSQL where ACID and foreign keys matter.