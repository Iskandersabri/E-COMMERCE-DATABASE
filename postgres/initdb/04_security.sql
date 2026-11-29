
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'app_read') THEN
        CREATE ROLE app_read NOLOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'app_write') THEN
        CREATE ROLE app_write NOLOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'admin') THEN
        CREATE ROLE admin NOLOGIN BYPASSRLS;
    END IF;
END $$;


GRANT USAGE ON SCHEMA public TO app_read;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO app_read;
GRANT SELECT ON ALL SEQUENCES IN SCHEMA public TO app_read;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO app_read;


GRANT USAGE ON SCHEMA public TO app_write;
GRANT SELECT, INSERT, UPDATE ON
    app_user, client, seller, product, inventory,
    "order", order_item, cod_collection, rto_risk_score
TO app_write;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO app_write;


REVOKE ALL ON audit_log FROM app_write;

-- admin: full control
GRANT ALL ON ALL TABLES    IN SCHEMA public TO admin;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO admin;
GRANT ALL ON ALL FUNCTIONS IN SCHEMA public TO admin;



-- -----------------------------------------------------------------------------
ALTER TABLE "order" ENABLE ROW LEVEL SECURITY;


DROP POLICY IF EXISTS order_client_select   ON "order";
DROP POLICY IF EXISTS order_seller_select   ON "order";
DROP POLICY IF EXISTS order_admin_all       ON "order";
DROP POLICY IF EXISTS order_client_insert   ON "order";

CREATE POLICY order_client_select ON "order"
    FOR SELECT
    TO app_read, app_write
    USING (
        current_setting('app.role', true) = 'client'
        AND user_id = current_setting('app.user_id', true)::BIGINT
    );

CREATE POLICY order_seller_select ON "order"
    FOR SELECT
    TO app_read, app_write
    USING (
        current_setting('app.role', true) = 'seller'
        AND EXISTS (
            SELECT 1
              FROM order_item oi
              JOIN product p ON p.product_id = oi.product_id
             WHERE oi.order_id = "order".order_id
               AND p.seller_id = current_setting('app.user_id', true)::BIGINT
        )
    );

CREATE POLICY order_client_insert ON "order"
    FOR INSERT
    TO app_write
    WITH CHECK (
        current_setting('app.role', true) = 'client'
        AND user_id = current_setting('app.user_id', true)::BIGINT
    );

CREATE POLICY order_admin_all ON "order"
    FOR ALL
    TO admin
    USING (true)
    WITH CHECK (true);


ALTER TABLE client ENABLE ROW LEVEL SECURITY;
ALTER TABLE seller ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS client_self     ON client;
DROP POLICY IF EXISTS client_admin    ON client;
DROP POLICY IF EXISTS seller_self     ON seller;
DROP POLICY IF EXISTS seller_admin    ON seller;

CREATE POLICY client_self ON client
    FOR SELECT TO app_read, app_write
    USING (user_id = current_setting('app.user_id', true)::BIGINT);

CREATE POLICY client_admin ON client
    FOR ALL TO admin USING (true) WITH CHECK (true);

CREATE POLICY seller_self ON seller
    FOR SELECT TO app_read, app_write
    USING (user_id = current_setting('app.user_id', true)::BIGINT);

CREATE POLICY seller_admin ON seller
    FOR ALL TO admin USING (true) WITH CHECK (true);