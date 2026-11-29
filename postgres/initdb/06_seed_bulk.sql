
INSERT INTO client (email, first_name, last_name, phone, role, default_address)
SELECT
    'client_bulk_' || i || '@example.dz',
    'First' || i,
    'Last' || i,
    '06' || LPAD((random()*99999999)::int::text, 8, '0'),
    'client',
    ROW(
        i || ' Rue Test',
        (ARRAY['Constantine','Alger','Oran','Annaba','Setif'])[floor(random()*5+1)],
        'Region',
        LPAD((random()*99999)::int::text, 5, '0'),
        'DZ'
    )::address_t
FROM generate_series(1, 500) AS i;

INSERT INTO seller (email, first_name, last_name, phone, role, business_name, payout_account)
SELECT
    'seller_bulk_' || i || '@example.dz',
    'Seller' || i,
    'Owner' || i,
    '05' || LPAD((random()*99999999)::int::text, 8, '0'),
    'seller',
    'Bulk Store ' || i,
    'DZ59-' || LPAD(i::text, 6, '0')
FROM generate_series(1, 50) AS i;



INSERT INTO product (seller_id, sku, title, description, price, tags)
SELECT
    s.user_id,
    'BULK-SKU-' || i,
    'Bulk Product ' || i,
    'Auto-generated product for performance testing',
    (random()*90000 + 1000)::numeric(10,2),
    (ARRAY[
        (ARRAY['electronics','fashion','sport','home','books'])[floor(random()*5+1)],
        (ARRAY['fragile','heavy','light','new','sale'])[floor(random()*5+1)]
    ])::text[]
FROM generate_series(1, 2000) AS i
CROSS JOIN LATERAL (
    SELECT user_id FROM seller ORDER BY random() LIMIT 1
) AS s;


INSERT INTO inventory (product_id, qty)
SELECT product_id, (random()*490 + 10)::int
FROM product
WHERE sku LIKE 'BULK-SKU-%';


INSERT INTO "order" (user_id, status, shipping_address, cod_amount, created_at, updated_at)
SELECT
    c.user_id,
    CASE
        WHEN r < 0.40 THEN 'delivered'
        WHEN r < 0.60 THEN 'rto'
        WHEN r < 0.75 THEN 'shipped'
        WHEN r < 0.90 THEN 'confirmed'
        ELSE 'pending'
    END,
    ROW(
        i || ' Rue Bulk',
        (ARRAY['Constantine','Alger','Oran','Annaba','Setif'])[floor(random()*5+1)],
        'Region',
        LPAD((random()*99999)::int::text, 5, '0'),
        'DZ'
    )::address_t,
    (random()*20000 + 500)::numeric(10,2),
    TIMESTAMPTZ '2024-01-01' + (random()*365) * INTERVAL '1 day',
    TIMESTAMPTZ '2024-01-01' + (random()*365) * INTERVAL '1 day'
FROM generate_series(1, 50000) AS i
CROSS JOIN LATERAL (SELECT random() AS r) AS rr
CROSS JOIN LATERAL (
    SELECT user_id FROM client ORDER BY random() LIMIT 1
) AS c;


INSERT INTO order_item (order_id, product_id, qty, unit_price)
SELECT
    o.order_id,
    p.product_id,
    (random()*4 + 1)::int,
    p.price
FROM "order" o
CROSS JOIN LATERAL (
    SELECT product_id, price
    FROM product
    ORDER BY random()
    LIMIT ((random()*3 + 1)::int)
) AS p
WHERE o.order_id > (SELECT MAX(order_id) FROM "order" WHERE order_id <= 2)
ON CONFLICT (order_id, product_id) DO NOTHING;



INSERT INTO rto_risk_score (order_id, score, model_ver)
SELECT
    o.order_id,
    CASE
        WHEN o.status = 'delivered' THEN random() * 0.3
        WHEN o.status = 'rto'       THEN 0.6 + random() * 0.4
        ELSE random()
    END::numeric(4,3),
    'v1'
FROM "order" o
WHERE o.order_id > 2
ON CONFLICT (order_id) DO NOTHING;


INSERT INTO cod_collection (order_id, amount, collected_by, collected_at)
SELECT
    o.order_id,
    o.cod_amount,
    'agent-' || LPAD((random()*20)::int::text, 2, '0'),
    o.created_at + INTERVAL '3 days'
FROM "order" o
WHERE o.status = 'delivered'
  AND random() < 0.95
ON CONFLICT (order_id) DO NOTHING;



REFRESH MATERIALIZED VIEW mv_seller_daily_cod;



DO $$
DECLARE
    v_users     BIGINT;
    v_clients   BIGINT;
    v_sellers   BIGINT;
    v_products  BIGINT;
    v_orders    BIGINT;
    v_items     BIGINT;
    v_scores    BIGINT;
    v_cods      BIGINT;
BEGIN
    SELECT COUNT(*) INTO v_users    FROM app_user;
    SELECT COUNT(*) INTO v_clients  FROM client;
    SELECT COUNT(*) INTO v_sellers  FROM seller;
    SELECT COUNT(*) INTO v_products FROM product;
    SELECT COUNT(*) INTO v_orders   FROM "order";
    SELECT COUNT(*) INTO v_items    FROM order_item;
    SELECT COUNT(*) INTO v_scores   FROM rto_risk_score;
    SELECT COUNT(*) INTO v_cods     FROM cod_collection;

    RAISE NOTICE '=== CashCart bulk seed complete ===';
    RAISE NOTICE 'app_user       : %', v_users;
    RAISE NOTICE 'client         : %', v_clients;
    RAISE NOTICE 'seller         : %', v_sellers;
    RAISE NOTICE 'product        : %', v_products;
    RAISE NOTICE 'order          : %', v_orders;
    RAISE NOTICE 'order_item     : %', v_items;
    RAISE NOTICE 'rto_risk_score : %', v_scores;
    RAISE NOTICE 'cod_collection : %', v_cods;
END $$;