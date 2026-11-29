CREATE TEMP VIEW cashcart_product_export AS
SELECT jsonb_build_object(
    'product_id',    p.product_id,
    'seller_id',     p.seller_id,
    'sku',           p.sku,
    'title',         p.title,
    'description',   COALESCE(p.description, ''),
    'category_path', jsonb_build_array(
                         (p.tags)[1],
                         (p.tags)[2]
                     ),
    'price',         p.price,
    'tags',          to_jsonb(p.tags),
    'variants',      jsonb_build_array(
                         jsonb_build_object(
                             'sku',        p.sku || '-STD',
                             'color',      'standard',
                             'size',       NULL,
                             'price',      p.price,
                             'stock_hint', i.qty
                         )
                     ),
    'media',         jsonb_build_array(
                         jsonb_build_object(
                             'type', 'image',
                             'url',  '/media/' || p.sku || '.jpg',
                             'alt',  p.title
                         )
                     ),
    'reviews',       '[]'::jsonb,
    'stats',         jsonb_build_object(
                         'avg_rating',        0,
                         'review_count',      0,
                         'rto_rate_last_30d', 0
                     ),
    'created_at',    p.created_at
) AS product_doc
FROM product p
JOIN inventory i ON i.product_id = p.product_id AND i.warehouse = 'MAIN';

\copy (SELECT COALESCE(jsonb_agg(product_doc), '[]'::jsonb) FROM cashcart_product_export) TO '/exports/products.json' WITH (FORMAT csv, DELIMITER E'\x01', QUOTE E'\x02', ESCAPE E'\x02')
