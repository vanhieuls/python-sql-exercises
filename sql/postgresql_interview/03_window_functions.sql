SET search_path TO shop;

-- =====================================================================
-- Chủ đề 3 — Window Functions (bài 21–34)
-- =====================================================================

-- ### Bài 21 — ROW_NUMBER vs RANK vs DENSE_RANK (Easy)
-- Xếp hạng nhân viên theo lương giảm dần **trong từng phòng ban**, hiển thị cả 3 hàm để thấy khác biệt khi đồng lương. Kết quả: `department, name, salary, row_num, rnk, dense_rnk`.
-- > **Gợi ý:** `OVER (PARTITION BY department ORDER BY salary DESC)`. Phòng Engineering và Finance có lương trùng — xem `RANK` nhảy số còn `DENSE_RANK` thì không.

SELECT department, name, salary,
       ROW_NUMBER() OVER w AS row_num,
       RANK()       OVER w AS rnk,
       DENSE_RANK() OVER w AS dense_rnk
FROM employees
WINDOW w AS (PARTITION BY department ORDER BY salary DESC)
ORDER BY department, row_num;


-- ### Bài 22 — Top 3 sản phẩm theo doanh thu mỗi danh mục (Medium)
-- Trong 90 ngày gần nhất, lấy top 3 sản phẩm theo doanh thu mỗi danh mục. Nếu đồng hạng ở vị trí thứ 3 thì lấy hết. Kết quả: `category, product_id, name, revenue, rnk`.
-- > **Gợi ý:** Tính doanh thu theo sản phẩm trong CTE → `DENSE_RANK()` hoặc `RANK()` (đề yêu cầu lấy hết đồng hạng nên không dùng `ROW_NUMBER`) → lọc ở query ngoài (không lọc window function trong `WHERE` được).

WITH product_revenue AS (
    SELECT p.category, p.id AS product_id, p.name,
           SUM(d.quantity*d.unit_price*(1-d.discount/100)) AS revenue
    FROM orders o
    JOIN order_details d ON d.order_id=o.id
    JOIN products p ON p.id=d.product_id
    WHERE o.status IN ('paid', 'shipped')
      AND o.order_date>=NOW()-INTERVAL '90 days'
    GROUP BY p.id
),
ranked AS (
    SELECT category, product_id, name, revenue,
           RANK() OVER (PARTITION BY category ORDER BY revenue DESC) AS rnk
    FROM product_revenue
)
SELECT category, product_id, name,
       ROUND(revenue, 2) AS revenue,
       rnk
FROM ranked
WHERE rnk<=3
ORDER BY category, rnk, product_id;


-- ### Bài 23 — Running total, reset theo tháng (Medium)
-- Tính doanh thu từng ngày trong 3 tháng gần nhất kèm doanh thu lũy kế **từ đầu tháng** (month-to-date). Kết quả: `day, revenue, mtd_revenue`.
-- > **Gợi ý:** `SUM(revenue) OVER (PARTITION BY date_trunc('month', day) ORDER BY day)`. Mặc định khi có `ORDER BY`, frame là `RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW`.

WITH daily AS (
    SELECT o.order_date::date AS day,
           SUM(d.quantity*d.unit_price*(1-d.discount/100)) AS revenue
    FROM orders o
    JOIN order_details d ON d.order_id=o.id
    WHERE o.status IN ('paid', 'shipped')
      AND o.order_date>=date_trunc('month', NOW())-INTERVAL '2 months'
    GROUP BY day
)
SELECT day,
       ROUND(revenue, 2) AS revenue,
       ROUND(SUM(revenue) OVER (PARTITION BY date_trunc('month', day) ORDER BY day), 2) AS mtd_revenue
FROM daily
ORDER BY day;


-- ### Bài 24 — Tăng trưởng MoM với LAG (Medium)
-- Doanh thu theo tháng, doanh thu tháng trước và % tăng trưởng. Tháng đầu tiên hiển thị `NULL`, tránh lỗi chia cho 0. Kết quả: `month, revenue, prev_revenue, mom_pct`.
-- > **Gợi ý:** `LAG(revenue) OVER (ORDER BY month)`; `ROUND(100.0 * (revenue - prev) / NULLIF(prev, 0), 2)`.

WITH monthly AS (
    SELECT date_trunc('month', o.order_date)::date AS month,
           SUM(d.quantity*d.unit_price*(1-d.discount/100)) AS revenue
    FROM orders o
    JOIN order_details d ON d.order_id=o.id
    WHERE o.status IN ('paid', 'shipped')
    GROUP BY month
),
with_prev AS (
    SELECT month, revenue,
           LAG(revenue) OVER (ORDER BY month) AS prev_revenue
    FROM monthly
)
SELECT month,
       ROUND(revenue, 2) AS revenue,
       ROUND(prev_revenue, 2) AS prev_revenue,
       ROUND(100.0*(revenue-prev_revenue)/NULLIF(prev_revenue, 0), 2) AS mom_pct
FROM with_prev
ORDER BY month;


-- ### Bài 25 — Khoảng cách giữa các lần mua (Medium)
-- Với mỗi khách, tính số ngày giữa 2 đơn hợp lệ liên tiếp, sau đó tính trung bình khoảng cách mua lại của mỗi khách (chỉ khách có ≥ 3 đơn). Kết quả: `customer_id, orders, avg_days_between_orders`.
-- > **Gợi ý:** `order_date - LAG(order_date) OVER (PARTITION BY customer_id ORDER BY order_date)` ra `interval`; dùng `EXTRACT(EPOCH FROM ...) / 86400` để ra số ngày.

WITH gaps AS (
    SELECT customer_id,
           order_date-LAG(order_date) OVER (PARTITION BY customer_id ORDER BY order_date) AS gap
    FROM orders
    WHERE status IN ('paid', 'shipped')
)
SELECT customer_id,
       COUNT(*) AS orders,
       ROUND(AVG(EXTRACT(EPOCH FROM gap)/86400), 2) AS avg_days_between_orders
FROM gaps
GROUP BY customer_id
HAVING COUNT(*)>=3
ORDER BY avg_days_between_orders, customer_id;


-- ### Bài 26 — Moving average 7 ngày: ROWS vs RANGE (Hard)
-- Tính trung bình doanh thu 7 ngày trượt theo 2 cách: `ROWS BETWEEN 6 PRECEDING AND CURRENT ROW` và `RANGE BETWEEN INTERVAL '6 days' PRECEDING AND CURRENT ROW`. Xoá bớt dữ liệu (lọc bỏ ngày Chủ nhật trước khi tính) để thấy 2 cách cho kết quả khác nhau. Kết quả: `day, revenue, ma7_rows, ma7_range`.
-- > **Gợi ý:** `ROWS` đếm theo **số dòng** — thiếu ngày thì cửa sổ kéo dài quá 7 ngày lịch. `RANGE` với offset dựa trên **giá trị** cột `ORDER BY` nên đúng 7 ngày lịch (cột order phải là kiểu date/timestamp/số). Cách chuẩn khác: dựng đủ ngày bằng `generate_series` rồi dùng `ROWS`.

WITH daily AS (
    SELECT o.order_date::date AS day,
           SUM(d.quantity*d.unit_price*(1-d.discount/100)) AS revenue
    FROM orders o
    JOIN order_details d ON d.order_id=o.id
    WHERE o.status IN ('paid', 'shipped')
    GROUP BY day
)
SELECT day,
       ROUND(revenue, 2) AS revenue,
       ROUND(AVG(revenue) OVER (ORDER BY day ROWS BETWEEN 6 PRECEDING AND CURRENT ROW), 2) AS ma7_rows,
       ROUND(AVG(revenue) OVER (ORDER BY day RANGE BETWEEN INTERVAL '6 days' PRECEDING AND CURRENT ROW), 2) AS ma7_range
FROM daily
WHERE EXTRACT(ISODOW FROM day)<>7
ORDER BY day;


-- ### Bài 27 — Bẫy LAST_VALUE và frame mặc định (Medium)
-- Với mỗi khách, hiển thị trên mọi dòng đơn: ngày đơn đầu tiên (`FIRST_VALUE`) và ngày đơn cuối cùng (`LAST_VALUE`). Viết bản "ngây thơ" trước và giải thích vì sao `LAST_VALUE` ra sai, sau đó sửa. Kết quả: `customer_id, order_id, order_date, first_order, last_order`.
-- > **Gợi ý:** Frame mặc định chỉ tới `CURRENT ROW` → `LAST_VALUE` = chính dòng hiện tại. Sửa bằng `ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING`, hoặc dùng `MAX(order_date) OVER (PARTITION BY customer_id)`.

-- Bản ngây thơ 
SELECT customer_id, id AS order_id, order_date,
       FIRST_VALUE(order_date) OVER w AS first_order,
       LAST_VALUE(order_date)  OVER w AS last_order
FROM orders
WINDOW w AS (PARTITION BY customer_id ORDER BY order_date)
ORDER BY customer_id, order_date;

-- Bản sửa
SELECT customer_id, id AS order_id, order_date,
       FIRST_VALUE(order_date) OVER w AS first_order,
       LAST_VALUE(order_date)  OVER w AS last_order
FROM orders
WINDOW w AS (
    PARTITION BY customer_id ORDER BY order_date
    ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
)
ORDER BY customer_id, order_date;


-- ### Bài 28 — NTILE chia nhóm khách hàng (Medium)
-- Chia khách hàng (có đơn hợp lệ) thành 4 nhóm theo tổng chi tiêu bằng `NTILE(4)`. Với mỗi nhóm tính số khách, chi tiêu min/max/trung bình và % tổng doanh thu. Kết quả: `quartile, customers, min_spent, max_spent, avg_spent, revenue_share_pct`.
-- > **Gợi ý:** `NTILE(4) OVER (ORDER BY total_spent DESC)`; % share dùng `SUM(SUM(total_spent)) OVER ()` sau `GROUP BY quartile` (window bọc ngoài aggregate).

WITH customer_totals AS (
    SELECT o.customer_id,
           SUM(d.quantity*d.unit_price*(1-d.discount/100)) AS total_spent
    FROM orders o
    JOIN order_details d ON d.order_id=o.id
    WHERE o.status IN ('paid', 'shipped')
    GROUP BY o.customer_id
),
bucketed AS (
    SELECT customer_id, total_spent,
           NTILE(4) OVER (ORDER BY total_spent DESC, customer_id) AS quartile
    FROM customer_totals
)
SELECT quartile,
       COUNT(*) AS customers,
       ROUND(MIN(total_spent), 2) AS min_spent,
       ROUND(MAX(total_spent), 2) AS max_spent,
       ROUND(AVG(total_spent), 2) AS avg_spent,
       ROUND(100.0*SUM(total_spent)/SUM(SUM(total_spent)) OVER (), 2) AS revenue_share_pct
FROM bucketed
GROUP BY quartile
ORDER BY quartile;


-- ### Bài 29 — PERCENT_RANK và CUME_DIST (Medium)
-- Với mỗi nhân viên, tính `PERCENT_RANK()` và `CUME_DIST()` theo lương toàn công ty, và hiển thị câu dạng "lương cao hơn X% nhân viên". Kết quả: `name, salary, pct_rank, cume_dist`.
-- > **Gợi ý:** `PERCENT_RANK = (rank - 1) / (n - 1)`, `CUME_DIST = (số dòng ≤ giá trị hiện tại) / n`. So sánh 2 cột ở các dòng đồng lương.

WITH ranked AS (
    SELECT name, salary,
           PERCENT_RANK() OVER (ORDER BY salary) AS pct_rank,
           CUME_DIST()    OVER (ORDER BY salary) AS cume_dist
    FROM employees
)
SELECT name, salary,
       ROUND(pct_rank::numeric, 4) AS pct_rank,
       ROUND(cume_dist::numeric, 4) AS cume_dist,
       'Lương cao hơn ' || ROUND((100*pct_rank)::numeric, 1) || '% nhân viên' AS description
FROM ranked
ORDER BY salary DESC, name;


-- ### Bài 30 — Pareto 80/20 sản phẩm (Hard)
-- Xếp sản phẩm theo doanh thu 180 ngày gần nhất giảm dần, tính % doanh thu lũy kế. Liệt kê nhóm sản phẩm tạo ra 80% doanh thu đầu tiên và cho biết nhóm này chiếm bao nhiêu % số sản phẩm. Kết quả: `product_id, revenue, cum_pct` + 1 dòng tổng kết (truy vấn riêng).
-- > **Gợi ý:** `SUM(revenue) OVER (ORDER BY revenue DESC, product_id ROWS UNBOUNDED PRECEDING) / SUM(revenue) OVER ()`. Thêm `product_id` vào `ORDER BY` + dùng `ROWS` để đồng hạng không bị cộng gộp (khác biệt `ROWS` vs `RANGE` khi trùng giá trị).


-- ### Bài 31 — Nhân viên lương cao hơn trung bình phòng ban (Easy)
-- Không dùng `GROUP BY`, liệt kê nhân viên có lương > lương trung bình phòng mình, kèm chênh lệch. Kết quả: `department, name, salary, dept_avg, diff`.
-- > **Gợi ý:** `AVG(salary) OVER (PARTITION BY department)` trong subquery/CTE, lọc ở ngoài.

WITH with_avg AS (
    SELECT department, name, salary,
           AVG(salary) OVER (PARTITION BY department) AS dept_avg
    FROM employees
)
SELECT department, name, salary,
       ROUND(dept_avg, 2) AS dept_avg,
       ROUND(salary-dept_avg, 2) AS diff
FROM with_avg
WHERE salary>dept_avg
ORDER BY department, diff DESC;


-- ### Bài 32 — NTH_VALUE: đơn thứ hai (Medium)
-- Với mỗi khách có ≥ 2 đơn hợp lệ, lấy ngày đơn thứ nhất, ngày đơn thứ hai và số ngày từ đơn 1 đến đơn 2. Tính trung bình số ngày này trên toàn bộ khách. Kết quả: `customer_id, first_order, second_order, days_to_second`.
-- > **Gợi ý:** `NTH_VALUE(order_date, 2) OVER (PARTITION BY customer_id ORDER BY order_date ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING)`. Hoặc `ROW_NUMBER()` rồi pivot bằng `MAX(...) FILTER (WHERE rn = 2)`.



-- ### Bài 33 — WINDOW clause đặt tên & nhiều chỉ số (Medium)
-- Trong 1 query, theo từng khách và theo thứ tự đơn: số thứ tự đơn, tổng chi tiêu lũy kế, giá trị đơn lớn nhất tính tới hiện tại, giá trị đơn trước đó. Dùng mệnh đề `WINDOW w AS (...)` để không lặp lại định nghĩa. Kết quả: `customer_id, order_id, order_total, nth_order, cum_spent, max_so_far, prev_total`.
-- > **Gợi ý:** `... OVER w ... FROM ... WINDOW w AS (PARTITION BY customer_id ORDER BY order_date)`. Window aggregate cũng nhận được `FILTER (WHERE ...)`, ví dụ `COUNT(*) FILTER (WHERE status = 'cancelled') OVER w`.

WITH order_totals AS (
    SELECT o.customer_id, o.id AS order_id, o.order_date,
           SUM(d.quantity*d.unit_price*(1-d.discount/100)) AS order_total
    FROM orders o
    JOIN order_details d ON d.order_id=o.id
    WHERE o.status IN ('paid', 'shipped')
    GROUP BY o.id
)
SELECT customer_id, order_id,
       ROUND(order_total, 2) AS order_total,
       ROW_NUMBER() OVER w AS nth_order,
       ROUND(SUM(order_total) OVER w, 2) AS cum_spent,
       ROUND(MAX(order_total) OVER w, 2) AS max_so_far,
       ROUND(LAG(order_total) OVER w, 2) AS prev_total
FROM order_totals
WINDOW w AS (PARTITION BY customer_id ORDER BY order_date, order_id)
ORDER BY customer_id, nth_order;


-- ### Bài 34 — Dedup giữ bản ghi mới nhất (Medium)
-- Tạo bảng tạm có dòng trùng:
-- ```sql
-- CREATE TEMP TABLE customer_updates AS
-- SELECT id AS customer_id, city, NOW() - (random() * 30) * INTERVAL '1 day' AS updated_at
-- FROM customers, generate_series(1, 3);
-- ```
-- Lấy bản cập nhật mới nhất cho mỗi `customer_id` bằng 2 cách: `ROW_NUMBER()` và `DISTINCT ON`. Kết quả: `customer_id, city, updated_at`.
-- > **Gợi ý:** `SELECT DISTINCT ON (customer_id) * FROM customer_updates ORDER BY customer_id, updated_at DESC` — đặc sản của Postgres, `ORDER BY` phải bắt đầu bằng các cột trong `DISTINCT ON`.

CREATE TEMP TABLE customer_updates AS
SELECT id AS customer_id, city, NOW()-(random()*30)*INTERVAL '1 day' AS updated_at
FROM customers, generate_series(1, 3);

-- Cách 1: ROW_NUMBER
WITH ranked AS (
    SELECT customer_id, city, updated_at,
           ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY updated_at DESC) AS rn
    FROM customer_updates
)
SELECT customer_id, city, updated_at
FROM ranked
WHERE rn=1
ORDER BY customer_id;

-- Cách 2: DISTINCT ON
SELECT DISTINCT ON (customer_id) customer_id, city, updated_at
FROM customer_updates
ORDER BY customer_id, updated_at DESC;
