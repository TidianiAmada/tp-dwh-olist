DROP TABLE IF EXISTS products;

CREATE TABLE products (
    product_id                 VARCHAR(32) PRIMARY KEY,
    product_category_name      TEXT,
    product_name_lenght        NUMERIC,   -- orthographe du fichier source conservée
    product_description_lenght NUMERIC,
    product_photos_qty         NUMERIC,
    product_weight_g           NUMERIC,
    product_length_cm          NUMERIC,
    product_height_cm          NUMERIC,
    product_width_cm           NUMERIC);

COPY products       FROM '/data/olist_products_dataset.csv'       WITH (FORMAT csv, HEADER true);
