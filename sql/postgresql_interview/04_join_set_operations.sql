SET search_path TO shop;

-- =====================================================================
-- Chủ đề 4 — JOIN nâng cao & phép toán tập hợp (bài 35–42)
-- =====================================================================

-- ### Bài 35 — Nhân viên lương cao hơn quản lý (Easy)
-- Self join `employees`. Kết quả: `employee, employee_salary, manager, manager_salary`.
-- > **Gợi ý:** `FROM employees e JOIN employees m ON m.id = e.manager_id WHERE e.salary > m.salary`.

SELECT e.name AS employee, e.salary AS employee_salary,
       m.name AS manager, m.salary AS manager_salary
FROM employees e
JOIN employees m ON m.id=e.manager_id
WHERE e.salary>m.salary
ORDER BY e.name;


-- ### Bài 36 — Điều kiện ở ON hay WHERE với LEFT JOIN (Medium)
-- Đếm số đơn `cancelled` của **mọi** khách hàng (khách không có đơn huỷ hiển thị 0). Viết bản sai (đặt `o.status = 'cancelled'` ở `WHERE`) và bản đúng, giải thích khác biệt. Kết quả: `customer_id, cancelled_orders`.
-- > **Gợi ý:** Điều kiện trên bảng bên phải đặt ở `WHERE` loại bỏ các dòng `NULL` do LEFT JOIN sinh ra → LEFT JOIN biến thành INNER JOIN. Đặt điều kiện ở `ON`, hoặc dùng `COUNT(*) FILTER (WHERE ...)`.

-- Bản sai: điều kiện ở WHERE
SELECT c.id AS customer_id, COUNT(o.id) AS cancelled_orders
FROM customers c
LEFT JOIN orders o ON o.customer_id=c.id
WHERE o.status='cancelled'
GROUP BY c.id
ORDER BY c.id;

-- Bản đúng: điều kiện ở ON
SELECT c.id AS customer_id, COUNT(o.id) AS cancelled_orders
FROM customers c
LEFT JOIN orders o ON o.customer_id=c.id AND o.status='cancelled'
GROUP BY c.id
ORDER BY c.id;


-- ### Bài 37 — FULL OUTER JOIN đối chiếu 2 kỳ (Medium)
-- So sánh doanh thu theo sản phẩm giữa tháng hiện tại và tháng trước. Sản phẩm chỉ bán ở 1 trong 2 tháng vẫn phải xuất hiện (bên thiếu = 0), thêm cột `change_type`: `new`, `lost`, `up`, `down`, `flat`. Kết quả: `product_id, this_month, last_month, change_type`.
-- > **Gợi ý:** 2 CTE doanh thu theo tháng → `FULL OUTER JOIN ... USING (product_id)` → `COALESCE(..., 0)`. `USING` gộp cột khoá thành 1, tiện cho FULL JOIN.

WITH this_m AS (
    SELECT d.product_id,
           SUM(d.quantity*d.unit_price*(1-d.discount/100)) AS revenue
    FROM orders o
    JOIN order_details d ON d.order_id=o.id
    WHERE o.status IN ('paid', 'shipped')
      AND o.order_date>=date_trunc('month', NOW())
    GROUP BY d.product_id
),
last_m AS (
    SELECT d.product_id,
           SUM(d.quantity*d.unit_price*(1-d.discount/100)) AS revenue
    FROM orders o
    JOIN order_details d ON d.order_id=o.id
    WHERE o.status IN ('paid', 'shipped')
      AND o.order_date>=date_trunc('month', NOW())-INTERVAL '1 month'
      AND o.order_date<date_trunc('month', NOW())
    GROUP BY d.product_id
)
SELECT product_id,
       ROUND(COALESCE(t.revenue, 0), 2) AS this_month,
       ROUND(COALESCE(l.revenue, 0), 2) AS last_month,
       CASE WHEN l.revenue IS NULL THEN 'new'
            WHEN t.revenue IS NULL THEN 'lost'
            WHEN t.revenue>l.revenue THEN 'up'
            WHEN t.revenue<l.revenue THEN 'down'
            ELSE 'flat' END AS change_type
FROM this_m t
FULL OUTER JOIN last_m l USING (product_id)
ORDER BY product_id;


-- ### Bài 38 — CROSS JOIN dựng khung đầy đủ (Medium)
-- Báo cáo doanh thu theo `category × tháng` cho 6 tháng gần nhất, ô nào không có doanh thu phải hiện 0 (không được thiếu dòng). Kết quả: `month, category, revenue`.
-- > **Gợi ý:** `CROSS JOIN` danh sách danh mục với `generate_series(date_trunc('month', NOW()) - INTERVAL '5 months', date_trunc('month', NOW()), INTERVAL '1 month')` rồi `LEFT JOIN` dữ liệu thực.



-- ### Bài 39 — UNION / INTERSECT / EXCEPT (Medium)
-- (a) Khách đã từng thanh toán bằng **cả** `card` và `cod` (dùng `INTERSECT`).
-- (b) Khách có đơn trong khoảng 180→90 ngày trước nhưng **không** có đơn nào trong 90 ngày gần nhất (dùng `EXCEPT`) — tập khách có nguy cơ rời bỏ.
-- (c) Danh sách "liên hệ" gồm email khách tier 1 và tên nhân viên phòng Sales, giải thích vì sao nên dùng `UNION ALL` thay vì `UNION` khi biết chắc không trùng.
-- > **Gợi ý:** Các phép tập hợp yêu cầu số cột và kiểu tương thích. `UNION`/`INTERSECT`/`EXCEPT` mặc định khử trùng (tốn sort/hash), bản `ALL` thì giữ nguyên.

-- (a)
SELECT customer_id FROM orders WHERE payment_method='card'
INTERSECT
SELECT customer_id FROM orders WHERE payment_method='cod'
ORDER BY customer_id;

-- (b)
SELECT customer_id FROM orders
WHERE order_date>=NOW()-INTERVAL '180 days'
  AND order_date<NOW()-INTERVAL '90 days'
EXCEPT
SELECT customer_id FROM orders
WHERE order_date>=NOW()-INTERVAL '90 days'
ORDER BY customer_id;

-- (c)
SELECT 'customer' AS contact_type, email AS contact
FROM customers
WHERE tier=1
UNION ALL
SELECT 'employee', name
FROM employees
WHERE department='Sales'
ORDER BY contact_type, contact;


-- ### Bài 40 — Bẫy fan-out khi JOIN rồi SUM (Hard)
-- Một bạn junior viết:
-- ```sql
-- SELECT o.customer_id, SUM(o.shipping_fee) AS ship_total,
--        SUM(d.quantity * d.unit_price) AS gross
-- FROM orders o JOIN order_details d ON d.order_id = o.id
-- GROUP BY o.customer_id;
-- ```
-- Chỉ ra vì sao `ship_total` bị sai, đo mức chênh lệch so với giá trị đúng, và viết lại cho đúng. Kết quả: `customer_id, ship_total, gross`.
-- > **Gợi ý:** Đơn có 3 dòng chi tiết → `shipping_fee` bị cộng 3 lần. Tổng hợp `order_details` về mức đơn hàng trước (CTE/subquery) rồi mới join, hoặc tính 2 aggregate ở 2 subquery riêng.

-- Bản đúng: đưa order_details về mức đơn hàng rồi mới join
WITH order_gross AS (
    SELECT order_id, SUM(quantity*unit_price) AS gross
    FROM order_details
    GROUP BY order_id
)
SELECT o.customer_id,
       SUM(o.shipping_fee) AS ship_total,
       SUM(g.gross) AS gross
FROM orders o
JOIN order_gross g ON g.order_id=o.id
GROUP BY o.customer_id
ORDER BY o.customer_id;

-- Đo mức chênh lệch
WITH wrong AS (
    SELECT o.customer_id, SUM(o.shipping_fee) AS ship_total
    FROM orders o
    JOIN order_details d ON d.order_id=o.id
    GROUP BY o.customer_id
),
correct AS (
    SELECT customer_id, SUM(shipping_fee) AS ship_total
    FROM orders
    GROUP BY customer_id
)
SELECT SUM(w.ship_total) AS wrong_total,
       SUM(c.ship_total) AS correct_total,
       SUM(w.ship_total-c.ship_total) AS diff,
       ROUND(SUM(w.ship_total)/SUM(c.ship_total), 2) AS ratio,
       COUNT(*) FILTER (WHERE w.ship_total<>c.ship_total) AS affected_customers
FROM wrong w
JOIN correct c USING (customer_id);


-- ### Bài 41 — Non-equi join: gán bậc giá (Medium)
-- Dùng bảng hằng `(VALUES ('budget', 0, 100), ('mid', 100, 300), ('premium', 300, 100000)) AS bands(band, lo, hi)` để gán bậc giá cho sản phẩm (`lo <= unit_price < hi`), rồi tính doanh thu 90 ngày theo bậc. Kết quả: `band, products, revenue`.
-- > **Gợi ý:** `JOIN bands b ON p.unit_price >= b.lo AND p.unit_price < b.hi`. Điều kiện join không phải `=` nên planner không dùng hash join được — để ý thuật toán join trong `EXPLAIN`.

WITH bands(band, lo, hi) AS (
    VALUES ('budget', 0, 100), ('mid', 100, 300), ('premium', 300, 100000)
),
product_sales AS (
    SELECT d.product_id,
           SUM(d.quantity*d.unit_price*(1-d.discount/100)) AS revenue
    FROM orders o
    JOIN order_details d ON d.order_id=o.id
    WHERE o.status IN ('paid', 'shipped')
      AND o.order_date>=NOW()-INTERVAL '90 days'
    GROUP BY d.product_id
)
SELECT b.band,
       COUNT(p.id) AS products,
       ROUND(COALESCE(SUM(s.revenue), 0), 2) AS revenue
FROM bands b
LEFT JOIN products p ON p.unit_price>=b.lo AND p.unit_price<b.hi
LEFT JOIN product_sales s ON s.product_id=p.id
GROUP BY b.band, b.lo
ORDER BY b.lo;


-- ### Bài 42 — Kiểm tra chất lượng dữ liệu bằng JOIN (Medium)
-- Tìm: (a) đơn có `order_date` trước ngày khách tạo tài khoản; (b) dòng chi tiết có giá bán lệch > 5% so với `products.unit_price`; (c) đơn `shipped` nhưng `shipped_date IS NULL` hoặc `shipped_date < order_date`. Mỗi loại trả về số lượng và 5 ví dụ.
-- > **Gợi ý:** Đây là việc thực tế của Data Engineer — viết dưới dạng 1 query `UNION ALL` các check với cột `check_name, bad_rows`.
