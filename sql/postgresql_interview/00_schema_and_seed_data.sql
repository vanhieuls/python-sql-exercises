-- =====================================================================
-- PostgreSQL — schema + dữ liệu mẫu cho bộ bài luyện phỏng vấn
-- Dùng lại schema của sql/postgresql/questions.md (customers, products,
-- orders, order_details) và bổ sung 2 bảng nhỏ:
--   employees        : cây tổ chức (recursive CTE, bài lương kinh điển)
--   customer_logins  : ngày đăng nhập (gaps & islands)
-- Chạy file này 1 lần (psql -f 00_schema_and_seed_data.sql) — PostgreSQL 14+.
-- Toàn bộ bảng nằm trong schema `shop`.
-- =====================================================================

DROP SCHEMA IF EXISTS shop CASCADE;
CREATE SCHEMA shop;
SET search_path TO shop;

SELECT setseed(0.42);   -- để random() ra cùng dữ liệu mỗi lần chạy

-- ---------------------------------------------------------------------
-- Bảng (giống bộ bài cũ)
-- ---------------------------------------------------------------------
CREATE TABLE customers (
  id                BIGINT PRIMARY KEY,
  name              TEXT NOT NULL,
  email             TEXT UNIQUE NOT NULL,
  city              TEXT,
  tier              SMALLINT,            -- 1,2,3
  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE products (
  id                BIGINT PRIMARY KEY,
  name              TEXT NOT NULL,
  category          TEXT,
  unit_price        NUMERIC(12,2) NOT NULL,
  cost              NUMERIC(12,2) NOT NULL,
  discontinued      BOOLEAN NOT NULL DEFAULT FALSE,
  stock             INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE orders (
  id                BIGINT PRIMARY KEY,
  customer_id       BIGINT NOT NULL REFERENCES customers(id),
  order_date        TIMESTAMPTZ NOT NULL,
  status            TEXT NOT NULL,       -- 'pending','paid','shipped','cancelled','refunded'
  shipped_date      TIMESTAMPTZ,
  shipping_fee      NUMERIC(12,2) DEFAULT 0,
  payment_method    TEXT                 -- 'card','bank','cod','ewallet'
);

CREATE TABLE order_details (
  order_id          BIGINT NOT NULL REFERENCES orders(id),
  product_id        BIGINT NOT NULL REFERENCES products(id),
  quantity          INTEGER NOT NULL CHECK (quantity > 0),
  unit_price        NUMERIC(12,2) NOT NULL,     -- chốt tại thời điểm bán
  discount          NUMERIC(5,2) DEFAULT 0,     -- % giảm giá: 0..100
  PRIMARY KEY (order_id, product_id)
);

-- ---------------------------------------------------------------------
-- Bảng bổ sung
-- ---------------------------------------------------------------------
CREATE TABLE employees (
  id                BIGINT PRIMARY KEY,
  name              TEXT NOT NULL,
  department        TEXT NOT NULL,
  manager_id        BIGINT REFERENCES employees(id),   -- NULL = CEO
  salary            NUMERIC(12,2) NOT NULL,
  hire_date         DATE NOT NULL
);

CREATE TABLE customer_logins (
  customer_id       BIGINT NOT NULL REFERENCES customers(id),
  login_date        DATE NOT NULL,
  PRIMARY KEY (customer_id, login_date)
);

-- ---------------------------------------------------------------------
-- Dữ liệu
-- ---------------------------------------------------------------------

-- 2 000 khách hàng; city và tier có NULL (để luyện bẫy NULL); 1801..2000 sẽ không có đơn
INSERT INTO customers (id, name, email, city, tier, created_at)
SELECT g,
       'Customer ' || g,
       'customer' || g || '@example.com',
       (ARRAY['Hanoi','HCMC','Danang','Haiphong','Cantho', NULL])[1 + g % 6],
       CASE WHEN g % 25 = 0 THEN NULL ELSE (1 + g % 3)::smallint END,
       NOW() - random() * INTERVAL '730 days'
FROM generate_series(1, 2000) AS g;

-- 200 sản phẩm; một vài category NULL, mỗi 17 sản phẩm có 1 sản phẩm ngừng bán
INSERT INTO products (id, name, category, unit_price, cost, discontinued, stock)
SELECT g,
       'Product ' || g,
       CASE WHEN g % 50 = 0 THEN NULL
            ELSE (ARRAY['electronics','fashion','home','books','toys','sports'])[1 + g % 6] END,
       price,
       round(price * (0.5 + random() * 0.4)::numeric, 2),
       (g % 17 = 0),
       floor(random() * 500)::int
FROM (
  SELECT g, round((20 + random() * 480)::numeric, 2) AS price
  FROM generate_series(1, 200) AS g
) s;

-- 30 000 đơn hàng trong ~18 tháng gần nhất
INSERT INTO orders (id, customer_id, order_date, status, shipped_date, shipping_fee, payment_method)
SELECT g,
       1 + floor(random() * 1800)::int,
       od,
       st,
       CASE WHEN st IN ('shipped','refunded')
            THEN od + (1 + floor(random() * 7)) * INTERVAL '1 day' END,
       (ARRAY[0, 2, 5, 10]::numeric[])[1 + floor(random() * 4)::int],
       (ARRAY['card','bank','cod','ewallet'])[1 + floor(random() * 4)::int]
FROM (
  SELECT g,
         NOW() - random() * INTERVAL '540 days' AS od,
         CASE WHEN r < 0.05 THEN 'pending'
              WHEN r < 0.55 THEN 'paid'
              WHEN r < 0.85 THEN 'shipped'
              WHEN r < 0.95 THEN 'cancelled'
              ELSE 'refunded' END AS st
  FROM (SELECT g, random() AS r FROM generate_series(1, 30000) AS g) x
) s;

-- 1..4 dòng / đơn, sản phẩm khác nhau trong cùng đơn (k*37 mod 200 không trùng với k < 4)
INSERT INTO order_details (order_id, product_id, quantity, unit_price, discount)
SELECT o.id,
       p.id,
       1 + floor(random() * 5)::int,
       round(p.unit_price * (1 + ((o.id % 5) - 2) * 0.05), 2),     -- giá lúc bán lệch ±10%
       (ARRAY[0,0,0,5,10,15,20,50]::numeric[])[1 + floor(random() * 8)::int]
FROM orders o
CROSS JOIN LATERAL generate_series(0, (o.id % 4)::int) AS k
JOIN products p
  ON p.id = 1 + ((o.id * 7919 + o.customer_id * 31 + k * 37) % 200);

-- Nhân viên: cây 4 cấp, có lương trùng nhau, có người lương > quản lý
INSERT INTO employees (id, name, department, manager_id, salary, hire_date) VALUES
  (1,  'An',    'Board',       NULL, 9000, '2015-01-05'),
  (2,  'Binh',  'Engineering', 1,    7000, '2016-03-10'),
  (3,  'Chi',   'Sales',       1,    6500, '2016-07-01'),
  (4,  'Dung',  'Finance',     1,    6000, '2017-02-15'),
  (5,  'Giang', 'Engineering', 2,    5000, '2018-05-20'),
  (6,  'Ha',    'Engineering', 2,    5000, '2018-09-01'),
  (7,  'Hieu',  'Engineering', 5,    7200, '2019-01-12'),   -- lương > quản lý (Giang)
  (8,  'Khanh', 'Engineering', 5,    4000, '2020-04-04'),
  (9,  'Lan',   'Engineering', 6,    4000, '2020-06-18'),
  (10, 'Minh',  'Engineering', 6,    3500, '2021-08-30'),
  (11, 'Nam',   'Sales',       3,    4500, '2017-11-11'),
  (12, 'Oanh',  'Sales',       3,    4500, '2018-12-01'),
  (13, 'Phuc',  'Sales',       11,   3000, '2021-02-02'),
  (14, 'Quang', 'Sales',       11,   4800, '2021-03-03'),   -- lương > quản lý (Nam)
  (15, 'Son',   'Sales',       12,   2800, '2022-07-07'),
  (16, 'Thao',  'Finance',     4,    3900, '2019-09-09'),
  (17, 'Uyen',  'Finance',     4,    3900, '2020-10-10'),
  (18, 'Viet',  'Finance',     16,   3100, '2023-01-15'),
  (19, 'Xuan',  'Engineering', 7,    3500, '2023-05-05'),
  (20, 'Yen',   'Marketing',   1,    5200, '2019-04-01'),
  (21, 'Bao',   'Marketing',   20,   3300, '2022-01-20'),
  (22, 'Cuong', 'Marketing',   20,   3300, '2024-02-29');

-- Đăng nhập: 300 khách, mỗi khách ~60 lần bốc ngày trong 120 ngày gần nhất
INSERT INTO customer_logins (customer_id, login_date)
SELECT DISTINCT c, CURRENT_DATE - floor(random() * 120)::int
FROM generate_series(1, 300) AS c
CROSS JOIN generate_series(1, 60) AS n;

-- Chỉ có PRIMARY KEY / UNIQUE — các index khác sẽ tự tạo trong chủ đề 7.
ANALYZE;

SELECT 'customers' AS tbl, count(*) AS rows FROM customers
UNION ALL SELECT 'products',        count(*) FROM products
UNION ALL SELECT 'orders',          count(*) FROM orders
UNION ALL SELECT 'order_details',   count(*) FROM order_details
UNION ALL SELECT 'employees',       count(*) FROM employees
UNION ALL SELECT 'customer_logins', count(*) FROM customer_logins;
