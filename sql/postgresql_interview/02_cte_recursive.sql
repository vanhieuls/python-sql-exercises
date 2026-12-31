SET search_path TO shop;

-- =====================================================================
-- Chủ đề 2 — CTE & Recursive CTE (bài 11–20)
-- =====================================================================

-- ### Bài 11 — CTE nhiều bước: phân khúc khách hàng (Medium)
-- Dùng chuỗi CTE: `order_totals` (giá trị mỗi đơn hợp lệ) → `customer_totals` (tổng chi tiêu, số đơn mỗi khách) → phân khúc: `VIP` nếu tổng chi tiêu thuộc top 10%, `Regular` nếu ≥ trung vị, còn lại `Low`. Đếm số khách và tổng chi tiêu mỗi phân khúc. Kết quả: `segment, customers, total_spent`.
-- > **Gợi ý:** Tính ngưỡng bằng CTE `thresholds` với `percentile_cont(0.9)` và `percentile_cont(0.5)` rồi `CROSS JOIN`. Mỗi CTE nên làm 1 việc — dễ đọc, dễ debug từng bước.

WITH order_totals AS (
    SELECT o.id AS order_id, o.customer_id,
           SUM(d.quantity*d.unit_price*(1-d.discount/100)) AS order_total
    FROM orders o
    JOIN order_details d ON d.order_id=o.id
    WHERE o.status IN ('paid', 'shipped')
    GROUP BY o.id
),
customer_totals AS (
    SELECT customer_id, COUNT(*) AS order_count, SUM(order_total) AS total_spent
    FROM order_totals
    GROUP BY customer_id
),
thresholds AS (
    SELECT percentile_cont(0.9) WITHIN GROUP (ORDER BY total_spent) AS p90,
           percentile_cont(0.5) WITHIN GROUP (ORDER BY total_spent) AS p50
    FROM customer_totals
),
segmented AS (
    SELECT c.customer_id, c.total_spent,
           CASE WHEN c.total_spent>=t.p90 THEN 'VIP'
                WHEN c.total_spent>=t.p50 THEN 'Regular'
                ELSE 'Low'
           END AS segment
    FROM customer_totals c
    CROSS JOIN thresholds t
)
SELECT segment,
       COUNT(*) AS customers,
       ROUND(SUM(total_spent), 2) AS total_spent
FROM segmented
GROUP BY segment
ORDER BY total_spent DESC;


-- ### Bài 12 — CTE dùng lại nhiều lần (Medium)
-- Tính doanh thu từng tháng trong 12 tháng gần nhất, so sánh với doanh thu trung bình tháng của chính 12 tháng đó; đánh dấu tháng `above_avg`. Kết quả: `month, revenue, avg_monthly_revenue, above_avg`.
-- > **Gợi ý:** CTE `monthly` được tham chiếu 2 lần (một lần để tính AVG). Từ PG12, CTE được tham chiếu ≥ 2 lần mặc định bị *materialize* (tính 1 lần). Có thể thay bằng `AVG(revenue) OVER ()`.

WITH monthly AS (
    SELECT date_trunc('month', o.order_date)::date AS month,
           SUM(d.quantity*d.unit_price*(1-d.discount/100)) AS revenue
    FROM orders o
    JOIN order_details d ON d.order_id=o.id
    WHERE o.status IN ('paid', 'shipped')
      AND o.order_date>=date_trunc('month', NOW())-INTERVAL '11 months'
    GROUP BY month
)
SELECT month,
       ROUND(revenue, 2) AS revenue,
       ROUND((SELECT AVG(revenue) FROM monthly), 2) AS avg_monthly_revenue,
       revenue>(SELECT AVG(revenue) FROM monthly) AS above_avg
FROM monthly
ORDER BY month;


-- ### Bài 13 — Recursive CTE sinh dãy ngày (Medium)
-- Không dùng `generate_series`, viết recursive CTE sinh 30 ngày gần nhất, sau đó `LEFT JOIN` doanh thu theo ngày để ngày không có đơn vẫn hiện doanh thu 0. Kết quả: `day, revenue`.
-- > **Gợi ý:** `WITH RECURSIVE days(d) AS (SELECT CURRENT_DATE - 29 UNION ALL SELECT d + 1 FROM days WHERE d < CURRENT_DATE)`. Luôn có điều kiện dừng trong phần đệ quy.

WITH RECURSIVE days(day) AS (
    SELECT CURRENT_DATE-29
    UNION ALL
    SELECT day+1
    FROM days
    WHERE day<CURRENT_DATE
),
daily_revenue AS (
    SELECT o.order_date::date AS day,
           SUM(d.quantity*d.unit_price*(1-d.discount/100)) AS revenue
    FROM orders o
    JOIN order_details d ON d.order_id=o.id
    WHERE o.status IN ('paid', 'shipped')
      AND o.order_date>=CURRENT_DATE-29
    GROUP BY 1
)
SELECT days.day,
       ROUND(COALESCE(r.revenue, 0), 2) AS revenue
FROM days
LEFT JOIN daily_revenue r ON r.day=days.day
ORDER BY days.day;


-- ### Bài 14 — Cây tổ chức từ CEO (Hard)
-- Từ `employees`, in toàn bộ cây tổ chức: cấp (`level`, CEO = 1), đường dẫn quản lý dạng `An > Binh > Giang > Hieu`, sắp xếp theo đường dẫn để in ra đúng thứ tự cây. Kết quả: `id, name, level, path`.
-- > **Gợi ý:** Anchor: `WHERE manager_id IS NULL`. Phần đệ quy join `employees e ON e.manager_id = t.id`, `path || ' > ' || e.name`, `level + 1`. Thụt lề cho đẹp: `repeat('  ', level - 1) || name`.

WITH RECURSIVE tree AS (
    SELECT id, name,
           1 AS level,
           name AS path,
           ARRAY[name] AS sort_path
    FROM employees
    WHERE manager_id IS NULL

    UNION ALL

    SELECT e.id, e.name,
           t.level+1,
           t.path||' > '||e.name,
           t.sort_path||e.name
    FROM tree t
    JOIN employees e ON e.manager_id=t.id
)
SELECT id,
       repeat('    ', level-1)||name AS name,
       level,
       path
FROM tree
ORDER BY sort_path;

-- Cách khác (PG14+)
WITH RECURSIVE tree AS (
    SELECT id, name, 1 AS level, name AS path
    FROM employees
    WHERE manager_id IS NULL
    UNION ALL
    SELECT e.id, e.name, t.level+1, t.path||' > '||e.name
    FROM tree t
    JOIN employees e ON e.manager_id=t.id
) SEARCH DEPTH FIRST BY name SET ord
SELECT id, repeat('    ', level-1)||name AS name, level, path
FROM tree
ORDER BY ord;


-- ### Bài 15 — Toàn bộ cấp dưới & tổng lương team (Hard)
-- Với **mỗi** quản lý (người có ít nhất 1 cấp dưới), đếm tổng số cấp dưới trực tiếp + gián tiếp và tổng lương của cả team (không tính bản thân quản lý). Kết quả: `manager_id, manager_name, team_size, team_salary`.
-- > **Gợi ý:** Recursive CTE sinh cặp `(root_manager_id, employee_id)`: anchor là mọi cặp (manager_id, id) trực tiếp, phần đệ quy nối tiếp xuống dưới với cùng `root_manager_id`. Sau đó `GROUP BY root_manager_id`.

WITH RECURSIVE subordinates AS (
    SELECT manager_id AS root_manager_id,
           id AS employee_id,
           salary
    FROM employees
    WHERE manager_id IS NOT NULL

    UNION ALL

    SELECT s.root_manager_id,
           e.id,
           e.salary
    FROM subordinates s
    JOIN employees e ON e.manager_id=s.employee_id
)
SELECT m.id AS manager_id,
       m.name AS manager_name,
       COUNT(*) AS team_size,
       SUM(s.salary) AS team_salary
FROM subordinates s
JOIN employees m ON m.id=s.root_manager_id
GROUP BY m.id
ORDER BY team_size DESC, m.id;


-- ### Bài 16 — Chuỗi quản lý từ dưới lên (Medium)
-- Với nhân viên `Xuan` (id 19), liệt kê toàn bộ chuỗi quản lý từ trực tiếp lên tới CEO. Kết quả: `step, id, name, salary` (step 1 = quản lý trực tiếp).
-- > **Gợi ý:** Đệ quy đi ngược: anchor là quản lý trực tiếp của nhân viên, phần đệ quy `JOIN employees m ON m.id = t.manager_id`. Dừng khi `manager_id IS NULL`.

WITH RECURSIVE chain AS (
    SELECT 1 AS step, m.id, m.name, m.salary, m.manager_id
    FROM employees e
    JOIN employees m ON m.id=e.manager_id
    WHERE e.id=19

    UNION ALL

    SELECT c.step+1, m.id, m.name, m.salary, m.manager_id
    FROM chain c
    JOIN employees m ON m.id=c.manager_id
)
SELECT step, id, name, salary
FROM chain
ORDER BY step;


-- ### Bài 17 — Phát hiện vòng lặp trong dữ liệu cây (Hard)
-- Tạo bảng tạm `emp_bad` bằng `CREATE TEMP TABLE emp_bad AS SELECT * FROM employees;` rồi cố tình tạo vòng lặp: `UPDATE emp_bad SET manager_id = 19 WHERE id = 7;` (7 → 19 → 7). Viết recursive CTE đi từ CEO mà **không bị lặp vô hạn**, và chỉ ra những nhân viên nằm trong vòng lặp. Kết quả: `id, name, path, is_cycle`.
-- > **Gợi ý:** Cách 1 (mọi phiên bản): mang theo mảng `path_ids BIGINT[]`, chỉ đệ quy khi `NOT e.id = ANY(path_ids)`. Cách 2 (PG14+): mệnh đề `CYCLE id SET is_cycle USING path`. Lưu ý: nhân viên trong vòng lặp có thể không đi tới được từ CEO — hãy anchor từ mọi nhân viên để tìm chúng.

DROP TABLE IF EXISTS emp_bad;
CREATE TEMP TABLE emp_bad AS SELECT * FROM employees;
UPDATE emp_bad SET manager_id=19 WHERE id=7;

-- (a) đi từ CEO, không bị lặp
WITH RECURSIVE tree AS (
    SELECT id, name, name AS path, ARRAY[id] AS path_ids
    FROM emp_bad
    WHERE manager_id IS NULL
    UNION ALL
    SELECT e.id, e.name, t.path||' > '||e.name, t.path_ids||e.id
    FROM tree t
    JOIN emp_bad e ON e.manager_id=t.id
    WHERE NOT e.id=ANY(t.path_ids)
)
SELECT id, name, path
FROM tree
ORDER BY path_ids;

-- (b) nhân viên nằm trong vòng lặp
WITH RECURSIVE walk AS (
    SELECT id AS start_id, id, name, name AS path
    FROM emp_bad
    UNION ALL
    SELECT w.start_id, e.id, e.name, w.path||' > '||e.name
    FROM walk w
    JOIN emp_bad e ON e.manager_id=w.id
) CYCLE id SET is_cycle USING path_ids
SELECT id, name, path, is_cycle
FROM walk
WHERE is_cycle AND id=start_id
ORDER BY id;


-- ### Bài 18 — MATERIALIZED vs NOT MATERIALIZED (Hard)
-- Viết CTE `big_orders` lấy mọi đơn và giá trị đơn, rồi query chính chỉ lọc `WHERE customer_id = 42`. Chạy `EXPLAIN ANALYZE` với `WITH big_orders AS MATERIALIZED (...)` và `AS NOT MATERIALIZED (...)`. So sánh số dòng được quét và thời gian; giải thích *predicate pushdown*.
-- > **Gợi ý:** Khi CTE bị materialize, điều kiện ở query ngoài **không** đẩy vào trong CTE được → phải tính toàn bộ CTE trước. Trước PG12 mọi CTE đều là "optimization fence".

-- (a) MATERIALIZED
EXPLAIN ANALYZE
WITH big_orders AS MATERIALIZED (
    SELECT o.id AS order_id, o.customer_id,
           SUM(d.quantity*d.unit_price*(1-d.discount/100)) AS order_total
    FROM orders o
    JOIN order_details d ON d.order_id=o.id
    GROUP BY o.id, o.customer_id
)
SELECT * FROM big_orders WHERE customer_id=42;

-- (b) NOT MATERIALIZED
EXPLAIN ANALYZE
WITH big_orders AS NOT MATERIALIZED (
    SELECT o.id AS order_id, o.customer_id,
           SUM(d.quantity*d.unit_price*(1-d.discount/100)) AS order_total
    FROM orders o
    JOIN order_details d ON d.order_id=o.id
    GROUP BY o.id, o.customer_id
)
SELECT * FROM big_orders WHERE customer_id=42;


-- ### Bài 19 — Data-modifying CTE: lưu trữ đơn cũ (Hard)
-- Trong một transaction (kết thúc bằng `ROLLBACK` để giữ dữ liệu), chuyển các đơn `cancelled` cũ hơn 1 năm sang bảng `orders_archive` (tạo bằng `CREATE TABLE orders_archive (LIKE orders INCLUDING ALL)`) bằng **một câu lệnh** duy nhất. Nhớ xử lý `order_details` trước vì có khoá ngoại. Kết quả: số dòng đã chuyển.
-- > **Gợi ý:** `WITH del_details AS (DELETE FROM order_details WHERE order_id IN (...) RETURNING order_id), moved AS (DELETE FROM orders WHERE ... RETURNING *) INSERT INTO orders_archive SELECT * FROM moved;`. Mọi CTE trong cùng câu lệnh nhìn thấy cùng một *snapshot* — các CTE không thấy thay đổi của nhau.

BEGIN;

CREATE TABLE orders_archive (LIKE orders INCLUDING ALL);

WITH old_orders AS (
    SELECT id
    FROM orders
    WHERE status='cancelled' AND order_date<NOW()-INTERVAL '1 year'
),
del_details AS (
    DELETE FROM order_details
    WHERE order_id IN (SELECT id FROM old_orders)
),
moved AS (
    DELETE FROM orders
    WHERE id IN (SELECT id FROM old_orders)
    RETURNING *
)
INSERT INTO orders_archive
SELECT * FROM moved;

SELECT COUNT(*) AS moved_rows FROM orders_archive;

ROLLBACK;


-- ### Bài 20 — Ngày giao dự kiến theo ngày làm việc (Hard)
-- Với mỗi đơn `paid` trong 7 ngày gần nhất, tính ngày giao dự kiến = ngày đặt + **3 ngày làm việc** (bỏ Thứ 7, Chủ nhật). Dùng recursive CTE đếm từng ngày. Kết quả: `order_id, order_day, expected_delivery_day`.
-- > **Gợi ý:** CTE đệ quy mang theo `(order_id, d, business_days_counted)`; mỗi bước `d + 1`, cộng 1 vào bộ đếm nếu `EXTRACT(ISODOW FROM d + 1) < 6`. Dừng khi bộ đếm = 3. Thử viết lại bằng `generate_series` + `row_number()` cho gọn.

WITH RECURSIVE walk AS (
    SELECT id AS order_id, order_date::date AS order_day, order_date::date AS d, 0 AS cnt
    FROM orders
    WHERE status='paid' AND order_date>=CURRENT_DATE-6
    UNION ALL
    SELECT order_id, order_day, d+1,
           CASE WHEN EXTRACT(ISODOW FROM d+1)<6 THEN cnt+1 ELSE cnt END
    FROM walk
    WHERE cnt<3
)
SELECT order_id, order_day, d AS expected_delivery_day
FROM walk
WHERE cnt=3
ORDER BY order_day, order_id;

