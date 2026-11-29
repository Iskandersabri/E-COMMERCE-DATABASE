DROP TABLE IF EXISTS audit_log       CASCADE;
DROP TABLE IF EXISTS rto_risk_score  CASCADE;
DROP TABLE IF EXISTS cod_collection  CASCADE;
DROP TABLE IF EXISTS order_item      CASCADE;
DROP TABLE IF EXISTS "order"         CASCADE;
DROP TABLE IF EXISTS inventory       CASCADE;
DROP TABLE IF EXISTS product         CASCADE;
DROP TABLE IF EXISTS seller          CASCADE;
DROP TABLE IF EXISTS client          CASCADE;
DROP TABLE IF EXISTS app_user        CASCADE;
DROP TYPE  IF EXISTS address_t       CASCADE;

CREATE TYPE address_t AS (
    line1    TEXT,
    city     TEXT,
    region   TEXT,
    postal   TEXT,
    country  CHAR(2)
);

CREATE SEQUENCE app_user_id_seq;

CREATE TABLE app_user (
    user_id     BIGINT PRIMARY KEY DEFAULT nextval('app_user_id_seq'),
    email       TEXT        NOT NULL UNIQUE,
    first_name  TEXT        NOT NULL,
    last_name   TEXT        NOT NULL,
    phone       TEXT,
    role        TEXT        NOT NULL
                            CHECK (role IN ('client', 'seller', 'admin')),
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);


CREATE TABLE client (
    default_address address_t,
    UNIQUE (user_id)
) INHERITS (app_user);

CREATE TABLE seller (
    business_name  TEXT NOT NULL,
    payout_account TEXT,
    UNIQUE (user_id)
) INHERITS (app_user);


ALTER TABLE client ADD CONSTRAINT client_role_chk
    CHECK (role = 'client') NOT VALID;
ALTER TABLE seller ADD CONSTRAINT seller_role_chk
    CHECK (role = 'seller') NOT VALID;

ALTER TABLE client VALIDATE CONSTRAINT client_role_chk;
ALTER TABLE seller VALIDATE CONSTRAINT seller_role_chk;

CREATE TABLE product (
    product_id  BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    seller_id   BIGINT      NOT NULL REFERENCES seller(user_id)
                            ON DELETE RESTRICT ON UPDATE CASCADE,
    sku         TEXT        NOT NULL UNIQUE,
    title       TEXT        NOT NULL,
    description TEXT,
    price       NUMERIC(10,2) NOT NULL CHECK (price > 0),
    currency    CHAR(3)     NOT NULL DEFAULT 'DZD',
    tags        TEXT[]      NOT NULL DEFAULT '{}',
    is_active   BOOLEAN     NOT NULL DEFAULT TRUE,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX product_seller_idx ON product (seller_id);

CREATE TABLE inventory (
    inventory_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id   BIGINT  NOT NULL REFERENCES product(product_id)
                         ON DELETE CASCADE ON UPDATE CASCADE,
    warehouse    TEXT    NOT NULL DEFAULT 'MAIN',
    qty          INTEGER NOT NULL CHECK (qty >= 0),
    updated_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (product_id, warehouse)
);

CREATE TABLE "order" (
    order_id      BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id       BIGINT      NOT NULL REFERENCES client(user_id)
                              ON DELETE RESTRICT ON UPDATE CASCADE,
    status        TEXT        NOT NULL DEFAULT 'pending'
                              CHECK (status IN (
                                  'pending','confirmed','shipped',
                                  'delivered','rto','cancelled'
                              )),
    shipping_address address_t NOT NULL,
    cod_amount    NUMERIC(10,2) NOT NULL CHECK (cod_amount > 0),
    currency      CHAR(3)     NOT NULL DEFAULT 'DZD',
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX order_user_created_idx ON "order" (user_id, created_at DESC);
CREATE INDEX order_status_idx       ON "order" (status);


CREATE TABLE order_item (
    order_item_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id      BIGINT NOT NULL REFERENCES "order"(order_id)
                          ON DELETE CASCADE ON UPDATE CASCADE,
    product_id    BIGINT NOT NULL REFERENCES product(product_id)
                          ON DELETE RESTRICT ON UPDATE CASCADE,
    qty           INTEGER NOT NULL CHECK (qty > 0),
    unit_price    NUMERIC(10,2) NOT NULL CHECK (unit_price > 0),
    UNIQUE (order_id, product_id)
);

CREATE INDEX order_item_product_idx ON order_item (product_id);


CREATE TABLE cod_collection (
    collection_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id      BIGINT      NOT NULL UNIQUE
                               REFERENCES "order"(order_id)
                               ON DELETE RESTRICT ON UPDATE CASCADE,
    amount        NUMERIC(10,2) NOT NULL CHECK (amount > 0),
    collected_by  TEXT        NOT NULL,
    collected_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);


CREATE TABLE rto_risk_score (
    risk_id     BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id    BIGINT      NOT NULL UNIQUE
                            REFERENCES "order"(order_id)
                            ON DELETE CASCADE ON UPDATE CASCADE,
    score       NUMERIC(4,3) NOT NULL CHECK (score >= 0 AND score <= 1),
    model_ver   TEXT        NOT NULL DEFAULT 'v1',
    scored_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);


CREATE TABLE audit_log (
    audit_id    BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    table_name  TEXT        NOT NULL,
    row_id      BIGINT      NOT NULL,
    action      TEXT        NOT NULL CHECK (action IN ('INSERT','UPDATE','DELETE')),
    payload     JSONB       NOT NULL,
    at          TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX audit_log_table_row_idx ON audit_log (table_name, row_id);
CREATE INDEX audit_log_at_idx        ON audit_log USING BRIN (at);