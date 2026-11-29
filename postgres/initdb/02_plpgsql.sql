
CREATE OR REPLACE FUNCTION fn_order_total(p_order_id BIGINT)
RETURNS NUMERIC
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_total NUMERIC;
BEGIN
    SELECT COALESCE(SUM(qty * unit_price), 0)
      INTO v_total
      FROM order_item
     WHERE order_id = p_order_id;

    RETURN v_total;
END;
$$;


CREATE OR REPLACE FUNCTION fn_rto_risk_tier(p_score NUMERIC)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
AS $$
    SELECT CASE
             WHEN p_score < 0.33 THEN 'low'
             WHEN p_score < 0.66 THEN 'medium'
             ELSE 'high'
           END;
$$;



CREATE OR REPLACE FUNCTION fn_place_cod_order(
    p_user_id      BIGINT,
    p_product_id   BIGINT,
    p_qty          INTEGER,
    p_address      address_t
) RETURNS BIGINT
LANGUAGE plpgsql
AS $$
DECLARE
    v_available  INTEGER;
    v_unit_price NUMERIC;
    v_order_id   BIGINT;
BEGIN
    IF p_qty <= 0 THEN
        RAISE EXCEPTION 'Quantity must be positive, got %', p_qty;
    END IF;

    SELECT qty
      INTO v_available
      FROM inventory
     WHERE product_id = p_product_id
       AND warehouse  = 'MAIN'
       FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'No inventory row for product %', p_product_id;
    END IF;

    IF v_available < p_qty THEN
        RAISE EXCEPTION 'Insufficient stock: available=%, requested=%',
              v_available, p_qty;
    END IF;

   
    UPDATE inventory
       SET qty = qty - p_qty,
           updated_at = now()
     WHERE product_id = p_product_id
       AND warehouse  = 'MAIN';

 
    SELECT price INTO v_unit_price FROM product WHERE product_id = p_product_id;

    INSERT INTO "order" (user_id, status, shipping_address, cod_amount)
    VALUES (p_user_id, 'pending', p_address, p_qty * v_unit_price)
    RETURNING order_id INTO v_order_id;

    INSERT INTO order_item (order_id, product_id, qty, unit_price)
    VALUES (v_order_id, p_product_id, p_qty, v_unit_price);

    RETURN v_order_id;
END;
$$;


CREATE OR REPLACE FUNCTION tf_audit_inventory()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO audit_log (table_name, row_id, action, payload)
    VALUES (
        'inventory',
        NEW.inventory_id,
        TG_OP,
        to_jsonb(NEW)
    );
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_audit_inventory ON inventory;
CREATE TRIGGER trg_audit_inventory
AFTER INSERT OR UPDATE ON inventory
FOR EACH ROW
EXECUTE FUNCTION tf_audit_inventory();

CREATE OR REPLACE FUNCTION tf_product_seller_chk()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_role TEXT;
BEGIN
    SELECT role INTO v_role FROM app_user WHERE user_id = NEW.seller_id;

    IF v_role IS NULL THEN
        RAISE EXCEPTION 'seller_id % does not exist', NEW.seller_id;
    END IF;

    IF v_role <> 'seller' THEN
        RAISE EXCEPTION 'user % is a %, not a seller', NEW.seller_id, v_role;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_product_seller_chk ON product;
CREATE OR REPLACE FUNCTION tf_product_seller_chk()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_role TEXT;
BEGIN
    SELECT role INTO v_role FROM app_user WHERE user_id = NEW.seller_id;

    IF v_role IS NULL THEN
        RAISE EXCEPTION 'seller_id % does not exist', NEW.seller_id;
    END IF;

    IF v_role <> 'seller' THEN
        RAISE EXCEPTION 'user % is a %, not a seller', NEW.seller_id, v_role;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_product_seller_chk ON product;
CREATE TRIGGER trg_product_seller_chk
BEFORE INSERT OR UPDATE OF seller_id ON product
FOR EACH ROW
EXECUTE FUNCTION tf_product_seller_chk();


CREATE OR REPLACE PROCEDURE proc_collect_cod(
    p_order_id BIGINT,
    p_amount   NUMERIC,
    p_agent    TEXT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_status TEXT;
BEGIN
    IF p_amount <= 0 THEN
        RAISE EXCEPTION 'Collection amount must be positive';
    END IF;

    SELECT status INTO v_status FROM "order" WHERE order_id = p_order_id FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Order % does not exist', p_order_id;
    END IF;

    IF v_status NOT IN ('shipped','delivered') THEN
        RAISE EXCEPTION 'Cannot collect COD for order % in status %',
              p_order_id, v_status;
    END IF;

    INSERT INTO cod_collection (order_id, amount, collected_by)
    VALUES (p_order_id, p_amount, p_agent)
    ON CONFLICT (order_id) DO NOTHING;

    UPDATE "order"
       SET status = 'delivered',
           updated_at = now()
     WHERE order_id = p_order_id;
END;
$$;