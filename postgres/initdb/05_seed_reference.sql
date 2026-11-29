
INSERT INTO seller (email, first_name, last_name, phone, role, business_name, payout_account)
VALUES
  ('seller@cashcart.dz', 'Karim', 'Benali', '0555111111', 'seller', 'Benali Electronics', 'DZ59-001-123456'),
  ('seller2@cashcart.dz', 'Samir', 'Haddad', '0555222222', 'seller', 'Haddad Sports', 'DZ59-002-654321');

INSERT INTO client (email, first_name, last_name, phone, role, default_address)
VALUES
  ('client1@example.dz', 'Amine', 'Cherif', '0661333333', 'client',
   ROW('12 Rue Didouche', 'Constantine', 'Constantine', '25000', 'DZ')::address_t),
  ('client2@example.dz', 'Leila', 'Mansouri', '0661444444', 'client',
   ROW('45 Bd Zighoud', 'Alger', 'Alger', '16000', 'DZ')::address_t),
  ('client3@example.dz', 'Yacine', 'Boudiaf', '0661555555', 'client',
   ROW('8 Rue des Frères', 'Oran', 'Oran', '31000', 'DZ')::address_t);

-- Admin: role='admin' goes directly into app_user (no child table for admin)
INSERT INTO app_user (email, first_name, last_name, phone, role)
VALUES ('admin@cashcart.dz', 'Admin', 'CashCart', '0770000000', 'admin');


INSERT INTO product (seller_id, sku, title, description, price, tags)
SELECT s.user_id, v.sku, v.title, v.description, v.price, v.tags
FROM seller s
CROSS JOIN (VALUES
  ('SKU-TV-001', 'Smart TV 55"', '4K UHD Android TV', 85000.00, ARRAY['electronics','tv','4k']),
  ('SKU-PH-001', 'Smartphone X', '6.5" 128GB dual SIM', 45000.00, ARRAY['electronics','phone','android']),
  ('SKU-PH-002', 'Smartphone Y', '6.1" 64GB', 30000.00, ARRAY['electronics','phone','android']),
  ('SKU-HEAD-01', 'Wireless Headphones', 'Bluetooth 5.0 noise cancelling', 12000.00, ARRAY['electronics','audio','bluetooth']),
  ('SKU-SHOE-01', 'Running Shoes', 'Size 42-45', 8500.00, ARRAY['fashion','shoes','sport'])
) AS v(sku, title, description, price, tags)
WHERE s.email = 'seller@cashcart.dz';

INSERT INTO product (seller_id, sku, title, description, price, tags)
SELECT s.user_id, v.sku, v.title, v.description, v.price, v.tags
FROM seller s
CROSS JOIN (VALUES
  ('SKU-BALL-01', 'Football', 'Official size 5', 3500.00, ARRAY['sport','football']),
  ('SKU-GYM-01', 'Yoga Mat', 'Non-slip 6mm', 2500.00, ARRAY['sport','fitness']),
  ('SKU-DUMB-01', 'Dumbbells Set', '5kg pair', 4500.00, ARRAY['sport','fitness','heavy'])
) AS v(sku, title, description, price, tags)
WHERE s.email = 'seller2@cashcart.dz';


INSERT INTO inventory (product_id, qty)
SELECT product_id, 50 FROM product WHERE is_active = TRUE;


SELECT fn_place_cod_order(
  (SELECT user_id FROM client WHERE email='client1@example.dz'),
  (SELECT product_id FROM product WHERE sku='SKU-TV-001'),
  1,
  ROW('12 Rue Didouche', 'Constantine', 'Constantine', '25000', 'DZ')::address_t
);


SELECT fn_place_cod_order(
  (SELECT user_id FROM client WHERE email='client2@example.dz'),
  (SELECT product_id FROM product WHERE sku='SKU-PH-001'),
  2,
  ROW('45 Bd Zighoud', 'Alger', 'Alger', '16000', 'DZ')::address_t
);


INSERT INTO rto_risk_score (order_id, score, model_ver)
VALUES
  (1, 0.15, 'v1'), 
  (2, 0.72, 'v1');  

UPDATE "order" SET status = 'shipped' WHERE order_id = 1;
CALL proc_collect_cod(1::BIGINT, 85000.00::NUMERIC, 'agent-01'::TEXT);