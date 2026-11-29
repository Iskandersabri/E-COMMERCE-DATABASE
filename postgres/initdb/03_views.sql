
CREATE OR REPLACE VIEW v_order_summary AS
SELECT
    o.order_id,
    o.user_id,
    u.email            AS buyer_email,
    u.first_name       AS buyer_first_name,
    u.last_name        AS buyer_last_name,
    o.status,
    o.cod_amount,
    o.currency,
    o.created_at,
    fn_order_total(o.order_id)                     AS computed_total,
    r.score                                        AS rto_score,
    fn_rto_risk_tier(r.score)                      AS rto_tier
FROM "order" o
JOIN app_user u        ON u.user_id = o.user_id
LEFT JOIN rto_risk_score r ON r.order_id = o.order_id;



DROP MATERIALIZED VIEW IF EXISTS mv_seller_daily_cod;

CREATE MATERIALIZED VIEW mv_seller_daily_cod AS
SELECT
    p.seller_id,
    date_trunc('day', o.created_at)::date          AS day,
    COUNT(DISTINCT o.order_id)                     AS orders_count,
    SUM(oi.qty * oi.unit_price)                    AS gross_revenue,
    COALESCE(SUM(cc.amount), 0)                    AS cod_collected,
    COUNT(*) FILTER (WHERE o.status = 'rto')       AS rto_count,
    COUNT(*) FILTER (WHERE o.status = 'delivered') AS delivered_count
FROM "order" o
JOIN order_item oi  ON oi.order_id = o.order_id
JOIN product    p   ON p.product_id = oi.product_id
LEFT JOIN cod_collection cc ON cc.order_id = o.order_id
GROUP BY p.seller_id, date_trunc('day', o.created_at)::date;


CREATE UNIQUE INDEX mv_seller_daily_cod_pk
    ON mv_seller_daily_cod (seller_id, day);