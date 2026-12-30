SET search_path TO shop;

-- =====================================================================
-- Chủ đề 1 — Subquery (bài 1–10)
-- =====================================================================

-- ### Bài 1 — Sản phẩm đắt hơn giá trung bình (Easy)
-- Liệt kê các sản phẩm có `unit_price` lớn hơn giá trung bình của toàn bộ sản phẩm, kèm cột giá trung bình để đối chiếu. Kết quả: `id, name, unit_price, avg_price`.
-- > **Gợi ý:** Scalar subquery `(SELECT AVG(unit_price) FROM products)` dùng được cả trong `SELECT` lẫn `WHERE`. Một scalar subquery phải trả về đúng 1 dòng 1 cột, nếu nhiều hơn sẽ lỗi.

SELECT id, name, unit_price, (SELECT ROUND(AVG(unit_price),2) FROM products) AS avg_price
FROM products
WHERE unit_price > (SELECT AVG(unit_price) FROM products)
ORDER BY unit_price DESC;

-- ### Bài 2 — Sản phẩm đắt nhất trong từng danh mục (Medium)
-- Với mỗi `category`, lấy (các) sản phẩm có giá cao nhất. Dùng **correlated subquery**. Kết quả: `category, id, name, unit_price`.
-- > **Gợi ý:** `WHERE p.unit_price = (SELECT MAX(p2.unit_price) FROM products p2 WHERE p2.category = p.category)`. Những sản phẩm có `category IS NULL` có xuất hiện không? Vì sao? (`NULL = NULL` không phải TRUE). Sửa bằng `IS NOT DISTINCT FROM`.

SELECT p.category, p.id, p.name, p.unit_price
FROM products p
WHERE p.unit_price = (
    SELECT MAX(p2.unit_price)
    FROM products p2
    WHERE p2.category IS NOT DISTINCT FROM p.category
)
ORDER BY p.category;

-- ### Bài 3 — Khách hàng từng có đơn bị hoàn tiền (Easy)
-- Tìm khách hàng có ít nhất 1 đơn `refunded`. Viết 2 cách: `IN (subquery)` và `EXISTS`. Kết quả: `id, name, email`.
-- > **Gợi ý:** `EXISTS (SELECT 1 FROM orders o WHERE o.customer_id = c.id AND o.status = 'refunded')`. Chạy `EXPLAIN` cả 2 cách — planner thường biến cả hai thành *semi join* nên hiệu năng gần như nhau.

-- IN
SELECT id, name, email
FROM customers
WHERE id IN (SELECT customer_id FROM orders WHERE status = 'refunded');

-- EXISTS
SELECT c.id, c.name, c.email
FROM customers c
WHERE EXISTS (
    SELECT 1 FROM orders o
    WHERE o.customer_id = c.id AND o.status = 'refunded'
);


-- ### Bài 4 — Bẫy NOT IN với NULL (Medium)
-- (a) Tìm sản phẩm chưa từng được bán bằng 3 cách: `NOT IN`, `NOT EXISTS`, `LEFT JOIN ... IS NULL`.
-- (b) Chạy câu sau và giải thích vì sao kết quả rỗng:
-- ```sql
-- SELECT id, name, city FROM customers
-- WHERE city NOT IN (SELECT city FROM customers WHERE tier = 3);
-- ```
-- (c) Sửa lại để ra đúng kết quả mong muốn.
-- > **Gợi ý:** `x NOT IN (a, b, NULL)` ⇔ `x <> a AND x <> b AND x <> NULL` → luôn `NULL`/FALSE. Dùng `NOT EXISTS` hoặc lọc `WHERE city IS NOT NULL` trong subquery. Đây là câu hỏi phỏng vấn rất hay gặp.

--a
SELECT id, name FROM products
WHERE id NOT IN (SELECT product_id FROM order_details);

SELECT p.id, p.name FROM products p
WHERE NOT EXISTS (SELECT 1 FROM order_details d WHERE d.product_id = p.id);

SELECT p.id, p.name
FROM products p
LEFT JOIN order_details d ON d.product_id = p.id
WHERE d.product_id IS NULL;
--b
SELECT id, name, city FROM customers
WHERE city NOT IN (SELECT city FROM customers WHERE tier = 3);

--vì subquery trả về danang và NULL nên điều kiện trở thành FALSE haowjc NULL => không bao giờ TRUE

--c
SELECT id, name, city FROM customers
WHERE city NOT IN (SELECT city FROM customers
                   WHERE tier = 3 AND city IS NOT NULL);

-- ### Bài 5 — ANY / ALL (Medium)
-- (a) Liệt kê sản phẩm `electronics` đắt hơn **tất cả** sản phẩm `books`.
-- (b) Liệt kê sản phẩm `electronics` đắt hơn **ít nhất một** sản phẩm `books`.
-- Kết quả: `id, name, unit_price`.
-- > **Gợi ý:** `> ALL (subquery)` ⇔ `> MAX(...)`; `> ANY (subquery)` ⇔ `> MIN(...)`. Cẩn thận: `> ALL` với subquery rỗng trả TRUE cho mọi dòng.

-- (a) 5 dòng
SELECT id, name, unit_price FROM products
WHERE category='electronics'
  AND unit_price>ALL (SELECT unit_price FROM products WHERE category='books');

-- (b) 28 dòng
SELECT id, name, unit_price FROM products
WHERE category='electronics'
  AND unit_price>ANY (SELECT unit_price FROM products WHERE category='books');


-- ### Bài 6 — Derived table: số đơn trung bình mỗi khách theo thành phố (Medium)
-- Tính trung bình số đơn hợp lệ trên mỗi khách hàng, nhóm theo `city` (gộp `NULL` thành `'Unknown'`). Chỉ tính những khách có ít nhất 1 đơn. Kết quả: `city, customers, avg_orders_per_customer`.
-- > **Gợi ý:** Subquery trong `FROM` đếm số đơn theo `customer_id`, sau đó join `customers` và `GROUP BY city`. Derived table trong Postgres bắt buộc có alias.

SELECT COALESCE(c.city, 'Unknown') AS city, COUNT(*) AS customers, ROUND(AVG(t.order_count),2) AS avg_orders_per_customer
FROM (
    SELECT customer_id, COUNT(*) AS order_count
    FROM orders
    WHERE status IN ('paid', 'shipped')
    GROUP BY customer_id
) t
JOIN customers c ON c.id=t.customer_id
GROUP BY COALESCE(c.city, 'Unknown')
ORDER BY avg_orders_per_customer DESC;


-- ### Bài 7 — Đơn lớn hơn trung bình của chính khách đó (Medium)
-- Tìm các đơn hợp lệ có giá trị (tổng doanh thu dòng) lớn hơn giá trị trung bình các đơn hợp lệ **của cùng khách hàng**. Viết bằng correlated subquery, sau đó viết lại bằng window function và so sánh `EXPLAIN ANALYZE`. Kết quả: `order_id, customer_id, order_total, customer_avg`.
-- > **Gợi ý:** Tạo CTE `order_totals(order_id, customer_id, order_total)` trước. Cách window: `AVG(order_total) OVER (PARTITION BY customer_id)`. Correlated subquery chạy lại cho từng dòng → thường chậm hơn nhiều.

WITH order_totals AS (
    SELECT o.id AS order_id, o.customer_id,
           SUM(d.quantity*d.unit_price*(1-d.discount/100)) AS order_total
    FROM orders o
    JOIN order_details d ON d.order_id=o.id
    WHERE o.status IN ('paid', 'shipped')
    GROUP BY o.id, o.customer_id
)
SELECT order_id, customer_id,
       ROUND(order_total, 2)  AS order_total,
       ROUND(customer_avg, 2) AS customer_avg
FROM (
    SELECT t.*, AVG(order_total) OVER (PARTITION BY customer_id) AS customer_avg
    FROM order_totals t
) s
WHERE order_total>customer_avg;


-- ### Bài 8 — Scalar subquery trong SELECT vs JOIN (Medium)
-- Với mỗi khách hàng tier 1, hiển thị ngày đặt đơn gần nhất và tổng số đơn bằng **2 scalar subquery** trong `SELECT`. Sau đó viết lại bằng `LEFT JOIN` + `GROUP BY`. Kết quả: `id, name, last_order_date, order_count`.
-- > **Gợi ý:** Khách không có đơn: scalar subquery `COUNT(*)` trả 0, còn `MAX(...)` trả `NULL`. Ở cách JOIN cần `COUNT(o.id)` chứ không phải `COUNT(*)` — tại sao?

-- Cách 1: scalar subquery
SELECT c.id, c.name,
       (SELECT MAX(o.order_date) FROM orders o WHERE o.customer_id=c.id) AS last_order_date,
       (SELECT COUNT(*) FROM orders o WHERE o.customer_id=c.id) AS order_count
FROM customers c
WHERE c.tier=1;

-- Cách 2: LEFT JOIN
SELECT c.id, c.name, MAX(o.order_date) AS last_order_date, COUNT(o.id) AS order_count
FROM customers c
LEFT JOIN orders o ON o.customer_id=c.id
WHERE c.tier=1
GROUP BY c.id, c.name;


-- ### Bài 9 — LATERAL: 3 đơn gần nhất của mỗi khách (Hard)
-- Với mỗi khách hàng tier 1, lấy 3 đơn gần nhất (mọi trạng thái). Khách chưa có đơn vẫn phải xuất hiện. Kết quả: `customer_id, order_id, order_date, status`.
-- > **Gợi ý:** `FROM customers c LEFT JOIN LATERAL (SELECT ... FROM orders o WHERE o.customer_id = c.id ORDER BY order_date DESC LIMIT 3) x ON TRUE`. LATERAL cho phép subquery trong `FROM` tham chiếu bảng đứng trước nó. Nếu có index `(customer_id, order_date DESC)` thì đây là cách top-N-per-group nhanh nhất.




-- ### Bài 10 — Relational division: khách mua đủ mọi danh mục (Hard)
-- Tìm khách hàng đã mua (đơn hợp lệ) sản phẩm thuộc **tất cả** các danh mục (bỏ qua category `NULL`). Viết 2 cách: `GROUP BY ... HAVING COUNT(DISTINCT category) = (SELECT COUNT(DISTINCT category) ...)` và `NOT EXISTS` lồng nhau ("không tồn tại danh mục nào mà khách chưa mua"). Kết quả: `customer_id, name`.
-- > **Gợi ý:** Cách double `NOT EXISTS`: `WHERE NOT EXISTS (SELECT 1 FROM (SELECT DISTINCT category ...) cat WHERE NOT EXISTS (SELECT 1 FROM orders o JOIN order_details d ... WHERE o.customer_id = c.id AND p.category = cat.category))`.

SELECT c.id AS customer_id, c.name
FROM customers c
JOIN orders o  ON o.customer_id=c.id AND o.status IN ('paid', 'shipped')
JOIN order_details d ON d.order_id=o.id
JOIN products p ON p.id=d.product_id
GROUP BY c.id, c.name
HAVING COUNT(DISTINCT p.category)=(SELECT COUNT(DISTINCT category) FROM products);