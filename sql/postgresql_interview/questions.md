# 80 Bài Tập PostgreSQL — Luyện Phỏng Vấn

> Bộ bài thực hành tiếp nối `sql/postgresql/` (dùng lại schema `customers`, `products`, `orders`, `order_details`) và bổ sung 2 bảng nhỏ `employees`, `customer_logins`. Mỗi bài gồm **Đề bài**, **Độ khó** (Easy / Medium / Hard), **Kết quả** mong đợi và **Gợi ý**.
>
> Chạy `00_schema_and_seed_data.sql` trước (tạo schema `shop` + dữ liệu mẫu), rồi `SET search_path TO shop;`. Viết lời giải vào file theo chủ đề (`01_subquery.sql`, ...). Lý thuyết phỏng vấn nằm ở `theory.md`.
>
> Quy ước dùng chung:
> - **Doanh thu dòng** = `quantity * unit_price * (1 - discount/100)` (trên `order_details`).
> - **Đơn hợp lệ** = `status IN ('paid','shipped')`, trừ khi đề nói khác.
> - Các mốc "N ngày gần nhất" tính theo `NOW()` / `CURRENT_DATE`. Dữ liệu mẫu được sinh lùi từ `NOW()` lúc chạy seed — nếu để lâu mới làm tiếp, chạy lại file `00_...` để dữ liệu "trẻ" lại.

---

## Schema

```sql
customers (id, name, email, city /* có NULL */, tier /* 1..3, có NULL */, created_at TIMESTAMPTZ)
products  (id, name, category /* có NULL */, unit_price, cost, discontinued BOOLEAN, stock INT)
orders    (id, customer_id, order_date TIMESTAMPTZ, status, shipped_date, shipping_fee, payment_method)
order_details (order_id, product_id, quantity, unit_price, discount)   -- PK (order_id, product_id)

-- bổ sung
employees (id, name, department, manager_id /* NULL = CEO */, salary, hire_date DATE)
customer_logins (customer_id, login_date DATE)                          -- PK (customer_id, login_date)
```

---

## Chủ đề 1 — Subquery (bài 1–10)

### Bài 1 — Sản phẩm đắt hơn giá trung bình (Easy)
Liệt kê các sản phẩm có `unit_price` lớn hơn giá trung bình của toàn bộ sản phẩm, kèm cột giá trung bình để đối chiếu. Kết quả: `id, name, unit_price, avg_price`.
> **Gợi ý:** Scalar subquery `(SELECT AVG(unit_price) FROM products)` dùng được cả trong `SELECT` lẫn `WHERE`. Một scalar subquery phải trả về đúng 1 dòng 1 cột, nếu nhiều hơn sẽ lỗi.

### Bài 2 — Sản phẩm đắt nhất trong từng danh mục (Medium)
Với mỗi `category`, lấy (các) sản phẩm có giá cao nhất. Dùng **correlated subquery**. Kết quả: `category, id, name, unit_price`.
> **Gợi ý:** `WHERE p.unit_price = (SELECT MAX(p2.unit_price) FROM products p2 WHERE p2.category = p.category)`. Những sản phẩm có `category IS NULL` có xuất hiện không? Vì sao? (`NULL = NULL` không phải TRUE). Sửa bằng `IS NOT DISTINCT FROM`.

### Bài 3 — Khách hàng từng có đơn bị hoàn tiền (Easy)
Tìm khách hàng có ít nhất 1 đơn `refunded`. Viết 2 cách: `IN (subquery)` và `EXISTS`. Kết quả: `id, name, email`.
> **Gợi ý:** `EXISTS (SELECT 1 FROM orders o WHERE o.customer_id = c.id AND o.status = 'refunded')`. Chạy `EXPLAIN` cả 2 cách — planner thường biến cả hai thành *semi join* nên hiệu năng gần như nhau.

### Bài 4 — Bẫy NOT IN với NULL (Medium)
(a) Tìm sản phẩm chưa từng được bán bằng 3 cách: `NOT IN`, `NOT EXISTS`, `LEFT JOIN ... IS NULL`.
(b) Chạy câu sau và giải thích vì sao kết quả rỗng:
```sql
SELECT id, name, city FROM customers
WHERE city NOT IN (SELECT city FROM customers WHERE tier = 3);
```
(c) Sửa lại để ra đúng kết quả mong muốn.
> **Gợi ý:** `x NOT IN (a, b, NULL)` ⇔ `x <> a AND x <> b AND x <> NULL` → luôn `NULL`/FALSE. Dùng `NOT EXISTS` hoặc lọc `WHERE city IS NOT NULL` trong subquery. Đây là câu hỏi phỏng vấn rất hay gặp.

### Bài 5 — ANY / ALL (Medium)
(a) Liệt kê sản phẩm `electronics` đắt hơn **tất cả** sản phẩm `books`.
(b) Liệt kê sản phẩm `electronics` đắt hơn **ít nhất một** sản phẩm `books`.
Kết quả: `id, name, unit_price`.
> **Gợi ý:** `> ALL (subquery)` ⇔ `> MAX(...)`; `> ANY (subquery)` ⇔ `> MIN(...)`. Cẩn thận: `> ALL` với subquery rỗng trả TRUE cho mọi dòng.

### Bài 6 — Derived table: số đơn trung bình mỗi khách theo thành phố (Medium)
Tính trung bình số đơn hợp lệ trên mỗi khách hàng, nhóm theo `city` (gộp `NULL` thành `'Unknown'`). Chỉ tính những khách có ít nhất 1 đơn. Kết quả: `city, customers, avg_orders_per_customer`.
> **Gợi ý:** Subquery trong `FROM` đếm số đơn theo `customer_id`, sau đó join `customers` và `GROUP BY city`. Derived table trong Postgres bắt buộc có alias.

### Bài 7 — Đơn lớn hơn trung bình của chính khách đó (Medium)
Tìm các đơn hợp lệ có giá trị (tổng doanh thu dòng) lớn hơn giá trị trung bình các đơn hợp lệ **của cùng khách hàng**. Viết bằng correlated subquery, sau đó viết lại bằng window function và so sánh `EXPLAIN ANALYZE`. Kết quả: `order_id, customer_id, order_total, customer_avg`.
> **Gợi ý:** Tạo CTE `order_totals(order_id, customer_id, order_total)` trước. Cách window: `AVG(order_total) OVER (PARTITION BY customer_id)`. Correlated subquery chạy lại cho từng dòng → thường chậm hơn nhiều.

### Bài 8 — Scalar subquery trong SELECT vs JOIN (Medium)
Với mỗi khách hàng tier 1, hiển thị ngày đặt đơn gần nhất và tổng số đơn bằng **2 scalar subquery** trong `SELECT`. Sau đó viết lại bằng `LEFT JOIN` + `GROUP BY`. Kết quả: `id, name, last_order_date, order_count`.
> **Gợi ý:** Khách không có đơn: scalar subquery `COUNT(*)` trả 0, còn `MAX(...)` trả `NULL`. Ở cách JOIN cần `COUNT(o.id)` chứ không phải `COUNT(*)` — tại sao?

### Bài 9 — LATERAL: 3 đơn gần nhất của mỗi khách (Hard)
Với mỗi khách hàng tier 1, lấy 3 đơn gần nhất (mọi trạng thái). Khách chưa có đơn vẫn phải xuất hiện. Kết quả: `customer_id, order_id, order_date, status`.
> **Gợi ý:** `FROM customers c LEFT JOIN LATERAL (SELECT ... FROM orders o WHERE o.customer_id = c.id ORDER BY order_date DESC LIMIT 3) x ON TRUE`. LATERAL cho phép subquery trong `FROM` tham chiếu bảng đứng trước nó. Nếu có index `(customer_id, order_date DESC)` thì đây là cách top-N-per-group nhanh nhất.

### Bài 10 — Relational division: khách mua đủ mọi danh mục (Hard)
Tìm khách hàng đã mua (đơn hợp lệ) sản phẩm thuộc **tất cả** các danh mục (bỏ qua category `NULL`). Viết 2 cách: `GROUP BY ... HAVING COUNT(DISTINCT category) = (SELECT COUNT(DISTINCT category) ...)` và `NOT EXISTS` lồng nhau ("không tồn tại danh mục nào mà khách chưa mua"). Kết quả: `customer_id, name`.
> **Gợi ý:** Cách double `NOT EXISTS`: `WHERE NOT EXISTS (SELECT 1 FROM (SELECT DISTINCT category ...) cat WHERE NOT EXISTS (SELECT 1 FROM orders o JOIN order_details d ... WHERE o.customer_id = c.id AND p.category = cat.category))`.

---

## Chủ đề 2 — CTE & Recursive CTE (bài 11–20)

### Bài 11 — CTE nhiều bước: phân khúc khách hàng (Medium)
Dùng chuỗi CTE: `order_totals` (giá trị mỗi đơn hợp lệ) → `customer_totals` (tổng chi tiêu, số đơn mỗi khách) → phân khúc: `VIP` nếu tổng chi tiêu thuộc top 10%, `Regular` nếu ≥ trung vị, còn lại `Low`. Đếm số khách và tổng chi tiêu mỗi phân khúc. Kết quả: `segment, customers, total_spent`.
> **Gợi ý:** Tính ngưỡng bằng CTE `thresholds` với `percentile_cont(0.9)` và `percentile_cont(0.5)` rồi `CROSS JOIN`. Mỗi CTE nên làm 1 việc — dễ đọc, dễ debug từng bước.

### Bài 12 — CTE dùng lại nhiều lần (Medium)
Tính doanh thu từng tháng trong 12 tháng gần nhất, so sánh với doanh thu trung bình tháng của chính 12 tháng đó; đánh dấu tháng `above_avg`. Kết quả: `month, revenue, avg_monthly_revenue, above_avg`.
> **Gợi ý:** CTE `monthly` được tham chiếu 2 lần (một lần để tính AVG). Từ PG12, CTE được tham chiếu ≥ 2 lần mặc định bị *materialize* (tính 1 lần). Có thể thay bằng `AVG(revenue) OVER ()`.

### Bài 13 — Recursive CTE sinh dãy ngày (Medium)
Không dùng `generate_series`, viết recursive CTE sinh 30 ngày gần nhất, sau đó `LEFT JOIN` doanh thu theo ngày để ngày không có đơn vẫn hiện doanh thu 0. Kết quả: `day, revenue`.
> **Gợi ý:** `WITH RECURSIVE days(d) AS (SELECT CURRENT_DATE - 29 UNION ALL SELECT d + 1 FROM days WHERE d < CURRENT_DATE)`. Luôn có điều kiện dừng trong phần đệ quy.

### Bài 14 — Cây tổ chức từ CEO (Hard)
Từ `employees`, in toàn bộ cây tổ chức: cấp (`level`, CEO = 1), đường dẫn quản lý dạng `An > Binh > Giang > Hieu`, sắp xếp theo đường dẫn để in ra đúng thứ tự cây. Kết quả: `id, name, level, path`.
> **Gợi ý:** Anchor: `WHERE manager_id IS NULL`. Phần đệ quy join `employees e ON e.manager_id = t.id`, `path || ' > ' || e.name`, `level + 1`. Thụt lề cho đẹp: `repeat('  ', level - 1) || name`.

### Bài 15 — Toàn bộ cấp dưới & tổng lương team (Hard)
Với **mỗi** quản lý (người có ít nhất 1 cấp dưới), đếm tổng số cấp dưới trực tiếp + gián tiếp và tổng lương của cả team (không tính bản thân quản lý). Kết quả: `manager_id, manager_name, team_size, team_salary`.
> **Gợi ý:** Recursive CTE sinh cặp `(root_manager_id, employee_id)`: anchor là mọi cặp (manager_id, id) trực tiếp, phần đệ quy nối tiếp xuống dưới với cùng `root_manager_id`. Sau đó `GROUP BY root_manager_id`.

### Bài 16 — Chuỗi quản lý từ dưới lên (Medium)
Với nhân viên `Xuan` (id 19), liệt kê toàn bộ chuỗi quản lý từ trực tiếp lên tới CEO. Kết quả: `step, id, name, salary` (step 1 = quản lý trực tiếp).
> **Gợi ý:** Đệ quy đi ngược: anchor là quản lý trực tiếp của nhân viên, phần đệ quy `JOIN employees m ON m.id = t.manager_id`. Dừng khi `manager_id IS NULL`.

### Bài 17 — Phát hiện vòng lặp trong dữ liệu cây (Hard)
Tạo bảng tạm `emp_bad` bằng `CREATE TEMP TABLE emp_bad AS SELECT * FROM employees;` rồi cố tình tạo vòng lặp: `UPDATE emp_bad SET manager_id = 19 WHERE id = 7;` (7 → 19 → 7). Viết recursive CTE đi từ CEO mà **không bị lặp vô hạn**, và chỉ ra những nhân viên nằm trong vòng lặp. Kết quả: `id, name, path, is_cycle`.
> **Gợi ý:** Cách 1 (mọi phiên bản): mang theo mảng `path_ids BIGINT[]`, chỉ đệ quy khi `NOT e.id = ANY(path_ids)`. Cách 2 (PG14+): mệnh đề `CYCLE id SET is_cycle USING path`. Lưu ý: nhân viên trong vòng lặp có thể không đi tới được từ CEO — hãy anchor từ mọi nhân viên để tìm chúng.

### Bài 18 — MATERIALIZED vs NOT MATERIALIZED (Hard)
Viết CTE `big_orders` lấy mọi đơn và giá trị đơn, rồi query chính chỉ lọc `WHERE customer_id = 42`. Chạy `EXPLAIN ANALYZE` với `WITH big_orders AS MATERIALIZED (...)` và `AS NOT MATERIALIZED (...)`. So sánh số dòng được quét và thời gian; giải thích *predicate pushdown*.
> **Gợi ý:** Khi CTE bị materialize, điều kiện ở query ngoài **không** đẩy vào trong CTE được → phải tính toàn bộ CTE trước. Trước PG12 mọi CTE đều là "optimization fence".

### Bài 19 — Data-modifying CTE: lưu trữ đơn cũ (Hard)
Trong một transaction (kết thúc bằng `ROLLBACK` để giữ dữ liệu), chuyển các đơn `cancelled` cũ hơn 1 năm sang bảng `orders_archive` (tạo bằng `CREATE TABLE orders_archive (LIKE orders INCLUDING ALL)`) bằng **một câu lệnh** duy nhất. Nhớ xử lý `order_details` trước vì có khoá ngoại. Kết quả: số dòng đã chuyển.
> **Gợi ý:** `WITH del_details AS (DELETE FROM order_details WHERE order_id IN (...) RETURNING order_id), moved AS (DELETE FROM orders WHERE ... RETURNING *) INSERT INTO orders_archive SELECT * FROM moved;`. Mọi CTE trong cùng câu lệnh nhìn thấy cùng một *snapshot* — các CTE không thấy thay đổi của nhau.

### Bài 20 — Ngày giao dự kiến theo ngày làm việc (Hard)
Với mỗi đơn `paid` trong 7 ngày gần nhất, tính ngày giao dự kiến = ngày đặt + **3 ngày làm việc** (bỏ Thứ 7, Chủ nhật). Dùng recursive CTE đếm từng ngày. Kết quả: `order_id, order_day, expected_delivery_day`.
> **Gợi ý:** CTE đệ quy mang theo `(order_id, d, business_days_counted)`; mỗi bước `d + 1`, cộng 1 vào bộ đếm nếu `EXTRACT(ISODOW FROM d + 1) < 6`. Dừng khi bộ đếm = 3. Thử viết lại bằng `generate_series` + `row_number()` cho gọn.

---

## Chủ đề 3 — Window Functions (bài 21–34)

### Bài 21 — ROW_NUMBER vs RANK vs DENSE_RANK (Easy)
Xếp hạng nhân viên theo lương giảm dần **trong từng phòng ban**, hiển thị cả 3 hàm để thấy khác biệt khi đồng lương. Kết quả: `department, name, salary, row_num, rnk, dense_rnk`.
> **Gợi ý:** `OVER (PARTITION BY department ORDER BY salary DESC)`. Phòng Engineering và Finance có lương trùng — xem `RANK` nhảy số còn `DENSE_RANK` thì không.

### Bài 22 — Top 3 sản phẩm theo doanh thu mỗi danh mục (Medium)
Trong 90 ngày gần nhất, lấy top 3 sản phẩm theo doanh thu mỗi danh mục. Nếu đồng hạng ở vị trí thứ 3 thì lấy hết. Kết quả: `category, product_id, name, revenue, rnk`.
> **Gợi ý:** Tính doanh thu theo sản phẩm trong CTE → `DENSE_RANK()` hoặc `RANK()` (đề yêu cầu lấy hết đồng hạng nên không dùng `ROW_NUMBER`) → lọc ở query ngoài (không lọc window function trong `WHERE` được).

### Bài 23 — Running total, reset theo tháng (Medium)
Tính doanh thu từng ngày trong 3 tháng gần nhất kèm doanh thu lũy kế **từ đầu tháng** (month-to-date). Kết quả: `day, revenue, mtd_revenue`.
> **Gợi ý:** `SUM(revenue) OVER (PARTITION BY date_trunc('month', day) ORDER BY day)`. Mặc định khi có `ORDER BY`, frame là `RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW`.

### Bài 24 — Tăng trưởng MoM với LAG (Medium)
Doanh thu theo tháng, doanh thu tháng trước và % tăng trưởng. Tháng đầu tiên hiển thị `NULL`, tránh lỗi chia cho 0. Kết quả: `month, revenue, prev_revenue, mom_pct`.
> **Gợi ý:** `LAG(revenue) OVER (ORDER BY month)`; `ROUND(100.0 * (revenue - prev) / NULLIF(prev, 0), 2)`.

### Bài 25 — Khoảng cách giữa các lần mua (Medium)
Với mỗi khách, tính số ngày giữa 2 đơn hợp lệ liên tiếp, sau đó tính trung bình khoảng cách mua lại của mỗi khách (chỉ khách có ≥ 3 đơn). Kết quả: `customer_id, orders, avg_days_between_orders`.
> **Gợi ý:** `order_date - LAG(order_date) OVER (PARTITION BY customer_id ORDER BY order_date)` ra `interval`; dùng `EXTRACT(EPOCH FROM ...) / 86400` để ra số ngày.

### Bài 26 — Moving average 7 ngày: ROWS vs RANGE (Hard)
Tính trung bình doanh thu 7 ngày trượt theo 2 cách: `ROWS BETWEEN 6 PRECEDING AND CURRENT ROW` và `RANGE BETWEEN INTERVAL '6 days' PRECEDING AND CURRENT ROW`. Xoá bớt dữ liệu (lọc bỏ ngày Chủ nhật trước khi tính) để thấy 2 cách cho kết quả khác nhau. Kết quả: `day, revenue, ma7_rows, ma7_range`.
> **Gợi ý:** `ROWS` đếm theo **số dòng** — thiếu ngày thì cửa sổ kéo dài quá 7 ngày lịch. `RANGE` với offset dựa trên **giá trị** cột `ORDER BY` nên đúng 7 ngày lịch (cột order phải là kiểu date/timestamp/số). Cách chuẩn khác: dựng đủ ngày bằng `generate_series` rồi dùng `ROWS`.

### Bài 27 — Bẫy LAST_VALUE và frame mặc định (Medium)
Với mỗi khách, hiển thị trên mọi dòng đơn: ngày đơn đầu tiên (`FIRST_VALUE`) và ngày đơn cuối cùng (`LAST_VALUE`). Viết bản "ngây thơ" trước và giải thích vì sao `LAST_VALUE` ra sai, sau đó sửa. Kết quả: `customer_id, order_id, order_date, first_order, last_order`.
> **Gợi ý:** Frame mặc định chỉ tới `CURRENT ROW` → `LAST_VALUE` = chính dòng hiện tại. Sửa bằng `ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING`, hoặc dùng `MAX(order_date) OVER (PARTITION BY customer_id)`.

### Bài 28 — NTILE chia nhóm khách hàng (Medium)
Chia khách hàng (có đơn hợp lệ) thành 4 nhóm theo tổng chi tiêu bằng `NTILE(4)`. Với mỗi nhóm tính số khách, chi tiêu min/max/trung bình và % tổng doanh thu. Kết quả: `quartile, customers, min_spent, max_spent, avg_spent, revenue_share_pct`.
> **Gợi ý:** `NTILE(4) OVER (ORDER BY total_spent DESC)`; % share dùng `SUM(SUM(total_spent)) OVER ()` sau `GROUP BY quartile` (window bọc ngoài aggregate).

### Bài 29 — PERCENT_RANK và CUME_DIST (Medium)
Với mỗi nhân viên, tính `PERCENT_RANK()` và `CUME_DIST()` theo lương toàn công ty, và hiển thị câu dạng "lương cao hơn X% nhân viên". Kết quả: `name, salary, pct_rank, cume_dist`.
> **Gợi ý:** `PERCENT_RANK = (rank - 1) / (n - 1)`, `CUME_DIST = (số dòng ≤ giá trị hiện tại) / n`. So sánh 2 cột ở các dòng đồng lương.

### Bài 30 — Pareto 80/20 sản phẩm (Hard)
Xếp sản phẩm theo doanh thu 180 ngày gần nhất giảm dần, tính % doanh thu lũy kế. Liệt kê nhóm sản phẩm tạo ra 80% doanh thu đầu tiên và cho biết nhóm này chiếm bao nhiêu % số sản phẩm. Kết quả: `product_id, revenue, cum_pct` + 1 dòng tổng kết (truy vấn riêng).
> **Gợi ý:** `SUM(revenue) OVER (ORDER BY revenue DESC, product_id ROWS UNBOUNDED PRECEDING) / SUM(revenue) OVER ()`. Thêm `product_id` vào `ORDER BY` + dùng `ROWS` để đồng hạng không bị cộng gộp (khác biệt `ROWS` vs `RANGE` khi trùng giá trị).

### Bài 31 — Nhân viên lương cao hơn trung bình phòng ban (Easy)
Không dùng `GROUP BY`, liệt kê nhân viên có lương > lương trung bình phòng mình, kèm chênh lệch. Kết quả: `department, name, salary, dept_avg, diff`.
> **Gợi ý:** `AVG(salary) OVER (PARTITION BY department)` trong subquery/CTE, lọc ở ngoài.

### Bài 32 — NTH_VALUE: đơn thứ hai (Medium)
Với mỗi khách có ≥ 2 đơn hợp lệ, lấy ngày đơn thứ nhất, ngày đơn thứ hai và số ngày từ đơn 1 đến đơn 2. Tính trung bình số ngày này trên toàn bộ khách. Kết quả: `customer_id, first_order, second_order, days_to_second`.
> **Gợi ý:** `NTH_VALUE(order_date, 2) OVER (PARTITION BY customer_id ORDER BY order_date ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING)`. Hoặc `ROW_NUMBER()` rồi pivot bằng `MAX(...) FILTER (WHERE rn = 2)`.

### Bài 33 — WINDOW clause đặt tên & nhiều chỉ số (Medium)
Trong 1 query, theo từng khách và theo thứ tự đơn: số thứ tự đơn, tổng chi tiêu lũy kế, giá trị đơn lớn nhất tính tới hiện tại, giá trị đơn trước đó. Dùng mệnh đề `WINDOW w AS (...)` để không lặp lại định nghĩa. Kết quả: `customer_id, order_id, order_total, nth_order, cum_spent, max_so_far, prev_total`.
> **Gợi ý:** `... OVER w ... FROM ... WINDOW w AS (PARTITION BY customer_id ORDER BY order_date)`. Window aggregate cũng nhận được `FILTER (WHERE ...)`, ví dụ `COUNT(*) FILTER (WHERE status = 'cancelled') OVER w`.

### Bài 34 — Dedup giữ bản ghi mới nhất (Medium)
Tạo bảng tạm có dòng trùng:
```sql
CREATE TEMP TABLE customer_updates AS
SELECT id AS customer_id, city, NOW() - (random() * 30) * INTERVAL '1 day' AS updated_at
FROM customers, generate_series(1, 3);
```
Lấy bản cập nhật mới nhất cho mỗi `customer_id` bằng 2 cách: `ROW_NUMBER()` và `DISTINCT ON`. Kết quả: `customer_id, city, updated_at`.
> **Gợi ý:** `SELECT DISTINCT ON (customer_id) * FROM customer_updates ORDER BY customer_id, updated_at DESC` — đặc sản của Postgres, `ORDER BY` phải bắt đầu bằng các cột trong `DISTINCT ON`.

---

## Chủ đề 4 — JOIN nâng cao & phép toán tập hợp (bài 35–42)

### Bài 35 — Nhân viên lương cao hơn quản lý (Easy)
Self join `employees`. Kết quả: `employee, employee_salary, manager, manager_salary`.
> **Gợi ý:** `FROM employees e JOIN employees m ON m.id = e.manager_id WHERE e.salary > m.salary`.

### Bài 36 — Điều kiện ở ON hay WHERE với LEFT JOIN (Medium)
Đếm số đơn `cancelled` của **mọi** khách hàng (khách không có đơn huỷ hiển thị 0). Viết bản sai (đặt `o.status = 'cancelled'` ở `WHERE`) và bản đúng, giải thích khác biệt. Kết quả: `customer_id, cancelled_orders`.
> **Gợi ý:** Điều kiện trên bảng bên phải đặt ở `WHERE` loại bỏ các dòng `NULL` do LEFT JOIN sinh ra → LEFT JOIN biến thành INNER JOIN. Đặt điều kiện ở `ON`, hoặc dùng `COUNT(*) FILTER (WHERE ...)`.

### Bài 37 — FULL OUTER JOIN đối chiếu 2 kỳ (Medium)
So sánh doanh thu theo sản phẩm giữa tháng hiện tại và tháng trước. Sản phẩm chỉ bán ở 1 trong 2 tháng vẫn phải xuất hiện (bên thiếu = 0), thêm cột `change_type`: `new`, `lost`, `up`, `down`, `flat`. Kết quả: `product_id, this_month, last_month, change_type`.
> **Gợi ý:** 2 CTE doanh thu theo tháng → `FULL OUTER JOIN ... USING (product_id)` → `COALESCE(..., 0)`. `USING` gộp cột khoá thành 1, tiện cho FULL JOIN.

### Bài 38 — CROSS JOIN dựng khung đầy đủ (Medium)
Báo cáo doanh thu theo `category × tháng` cho 6 tháng gần nhất, ô nào không có doanh thu phải hiện 0 (không được thiếu dòng). Kết quả: `month, category, revenue`.
> **Gợi ý:** `CROSS JOIN` danh sách danh mục với `generate_series(date_trunc('month', NOW()) - INTERVAL '5 months', date_trunc('month', NOW()), INTERVAL '1 month')` rồi `LEFT JOIN` dữ liệu thực.

### Bài 39 — UNION / INTERSECT / EXCEPT (Medium)
(a) Khách đã từng thanh toán bằng **cả** `card` và `cod` (dùng `INTERSECT`).
(b) Khách có đơn trong khoảng 180→90 ngày trước nhưng **không** có đơn nào trong 90 ngày gần nhất (dùng `EXCEPT`) — tập khách có nguy cơ rời bỏ.
(c) Danh sách "liên hệ" gồm email khách tier 1 và tên nhân viên phòng Sales, giải thích vì sao nên dùng `UNION ALL` thay vì `UNION` khi biết chắc không trùng.
> **Gợi ý:** Các phép tập hợp yêu cầu số cột và kiểu tương thích. `UNION`/`INTERSECT`/`EXCEPT` mặc định khử trùng (tốn sort/hash), bản `ALL` thì giữ nguyên.

### Bài 40 — Bẫy fan-out khi JOIN rồi SUM (Hard)
Một bạn junior viết:
```sql
SELECT o.customer_id, SUM(o.shipping_fee) AS ship_total,
       SUM(d.quantity * d.unit_price) AS gross
FROM orders o JOIN order_details d ON d.order_id = o.id
GROUP BY o.customer_id;
```
Chỉ ra vì sao `ship_total` bị sai, đo mức chênh lệch so với giá trị đúng, và viết lại cho đúng. Kết quả: `customer_id, ship_total, gross`.
> **Gợi ý:** Đơn có 3 dòng chi tiết → `shipping_fee` bị cộng 3 lần. Tổng hợp `order_details` về mức đơn hàng trước (CTE/subquery) rồi mới join, hoặc tính 2 aggregate ở 2 subquery riêng.

### Bài 41 — Non-equi join: gán bậc giá (Medium)
Dùng bảng hằng `(VALUES ('budget', 0, 100), ('mid', 100, 300), ('premium', 300, 100000)) AS bands(band, lo, hi)` để gán bậc giá cho sản phẩm (`lo <= unit_price < hi`), rồi tính doanh thu 90 ngày theo bậc. Kết quả: `band, products, revenue`.
> **Gợi ý:** `JOIN bands b ON p.unit_price >= b.lo AND p.unit_price < b.hi`. Điều kiện join không phải `=` nên planner không dùng hash join được — để ý thuật toán join trong `EXPLAIN`.

### Bài 42 — Kiểm tra chất lượng dữ liệu bằng JOIN (Medium)
Tìm: (a) đơn có `order_date` trước ngày khách tạo tài khoản; (b) dòng chi tiết có giá bán lệch > 5% so với `products.unit_price`; (c) đơn `shipped` nhưng `shipped_date IS NULL` hoặc `shipped_date < order_date`. Mỗi loại trả về số lượng và 5 ví dụ.
> **Gợi ý:** Đây là việc thực tế của Data Engineer — viết dưới dạng 1 query `UNION ALL` các check với cột `check_name, bad_rows`.

---

## Chủ đề 5 — Gaps & Islands, chuỗi thời gian (bài 43–50)

### Bài 43 — Chuỗi ngày đăng nhập liên tiếp dài nhất (Hard)
Với mỗi khách trong `customer_logins`, tìm chuỗi ngày đăng nhập liên tiếp dài nhất, kèm ngày bắt đầu và kết thúc. Kết quả: `customer_id, streak_start, streak_end, streak_days`.
> **Gợi ý:** Kỹ thuật kinh điển: `login_date - ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY login_date)::int` là hằng số trong cùng một chuỗi liên tiếp → `GROUP BY customer_id, grp`. Sau đó lấy chuỗi dài nhất mỗi khách (`DISTINCT ON` hoặc `ROW_NUMBER`).

### Bài 44 — Khoảng trống không đăng nhập (Medium)
Tìm các khoảng nghỉ > 7 ngày giữa 2 lần đăng nhập liên tiếp của từng khách. Kết quả: `customer_id, gap_start, gap_end, gap_days`.
> **Gợi ý:** `LEAD(login_date) OVER (PARTITION BY customer_id ORDER BY login_date)`; khoảng trống từ `login_date + 1` tới `next_login - 1`.

### Bài 45 — Ngày không có đơn hàng (Easy)
Liệt kê các ngày trong 180 ngày gần nhất **không có đơn `refunded` nào thanh toán bằng `ewallet`** (dữ liệu tổng thì ngày nào cũng có đơn, nên lọc tập con hiếm này để thấy khoảng trống). Thêm cột đếm số đơn như vậy cho mọi ngày để kiểm tra. Kết quả: `day, orders`.
> **Gợi ý:** `generate_series(CURRENT_DATE - 179, CURRENT_DATE, INTERVAL '1 day')::date` `LEFT JOIN` số đơn theo ngày.

### Bài 46 — Gom đợt hoạt động (sessionization) (Hard)
Gom các lần đăng nhập của mỗi khách thành "đợt hoạt động": 2 lần đăng nhập cách nhau ≤ 2 ngày thuộc cùng một đợt. Thống kê số đợt, độ dài đợt trung bình mỗi khách. Kết quả: `customer_id, sessions, avg_session_days`.
> **Gợi ý:** Bước 1: `is_new = CASE WHEN login_date - LAG(login_date) OVER (...) > 2 OR LAG(...) IS NULL THEN 1 ELSE 0 END`. Bước 2: `session_id = SUM(is_new) OVER (PARTITION BY customer_id ORDER BY login_date)`. Bước 3: `GROUP BY customer_id, session_id`.

### Bài 47 — Khách mua hàng 3 tháng liên tiếp (Hard)
Tìm khách có đơn hợp lệ trong ít nhất 3 tháng **liên tiếp** (bất kỳ đâu trong lịch sử). Kết quả: `customer_id, first_month, last_month, consecutive_months`.
> **Gợi ý:** Gaps & islands theo tháng: đổi tháng thành số nguyên `EXTRACT(YEAR FROM m) * 12 + EXTRACT(MONTH FROM m)` rồi trừ `ROW_NUMBER()`.

### Bài 48 — Doanh thu theo tuần ISO và cùng kỳ năm trước (Medium)
Doanh thu theo tuần ISO (năm ISO + số tuần) và doanh thu của cùng tuần năm trước (nếu có dữ liệu). Kết quả: `iso_year, iso_week, revenue, revenue_last_year, yoy_pct`.
> **Gợi ý:** `EXTRACT(ISOYEAR FROM order_date)`, `EXTRACT(WEEK FROM order_date)`. Self join theo `iso_year = iso_year - 1 AND iso_week = iso_week`, hoặc `LAG(revenue) OVER (PARTITION BY iso_week ORDER BY iso_year)`. Chú ý: năm thường ≠ năm ISO ở các ngày đầu/cuối năm.

### Bài 49 — Từ đăng ký đến đơn đầu tiên (Medium)
Tính số ngày từ `customers.created_at` tới đơn hợp lệ đầu tiên, phân thành bucket `0-7, 8-30, 31-90, 91-180, >180` ngày (bỏ những trường hợp âm do lỗi dữ liệu, đếm riêng). Kết quả: `bucket, customers, pct`.
> **Gợi ý:** `width_bucket()` hoặc `CASE`. Muốn bucket sắp xếp đúng thứ tự thì thêm cột `bucket_order`.

### Bài 50 — Khách active tại mỗi cuối tháng (Hard)
Với mỗi tháng trong 12 tháng gần nhất, đếm số khách "active" tại ngày cuối tháng — tức có ít nhất 1 đơn hợp lệ trong 30 ngày tính tới ngày cuối tháng đó. Kết quả: `month_end, active_customers`.
> **Gợi ý:** Sinh danh sách ngày cuối tháng → `JOIN orders ON order_date > month_end - INTERVAL '30 days' AND order_date <= month_end` (non-equi join) → `COUNT(DISTINCT customer_id)`.

---

## Chủ đề 6 — Aggregation nâng cao (bài 51–58)

### Bài 51 — Pivot trạng thái bằng FILTER (Easy)
Theo từng tháng: tổng số đơn, số đơn mỗi trạng thái (mỗi trạng thái 1 cột), và tỷ lệ huỷ. Kết quả: `month, total, pending, paid, shipped, cancelled, refunded, cancel_rate`.
> **Gợi ý:** `COUNT(*) FILTER (WHERE status = 'paid')` — gọn hơn `SUM(CASE WHEN ... THEN 1 ELSE 0 END)`.

### Bài 52 — GROUPING SETS / ROLLUP / CUBE (Medium)
Doanh thu theo `(city, payment_method)` kèm tổng phụ theo city và tổng chung. Viết bằng `ROLLUP`, sau đó viết lại bằng `GROUPING SETS`. Dùng `GROUPING()` để gán nhãn `'ALL'` thay cho `NULL` — phân biệt được với city `NULL` thật. Kết quả: `city, payment_method, revenue`.
> **Gợi ý:** `ROLLUP(a, b)` = `GROUPING SETS ((a, b), (a), ())`. `CUBE(a, b)` thêm `(b)`. `GROUPING(city) = 1` nghĩa là dòng này đang gộp qua city.

### Bài 53 — string_agg / array_agg (Easy)
Với mỗi đơn hàng của khách `id = 1`, liệt kê tên sản phẩm trong đơn thành 1 chuỗi, sắp xếp theo tên, phân cách bởi `', '`; và mảng `product_id`. Kết quả: `order_id, products, product_ids`.
> **Gợi ý:** `string_agg(p.name, ', ' ORDER BY p.name)`, `array_agg(p.id ORDER BY p.id)`.

### Bài 54 — percentile_cont vs percentile_disc vs mode (Medium)
Theo `payment_method`, tính trung vị giá trị đơn bằng `percentile_cont(0.5)` và `percentile_disc(0.5)`, p90, và phí ship hay gặp nhất (`mode()`). Kết quả: `payment_method, median_cont, median_disc, p90, most_common_fee`.
> **Gợi ý:** Ordered-set aggregate: `percentile_cont(0.5) WITHIN GROUP (ORDER BY order_total)`. `cont` nội suy (có thể ra giá trị không có thật), `disc` trả về giá trị có thật trong tập.

### Bài 55 — Trung vị không dùng hàm percentile (Hard)
Tính trung vị lương theo phòng ban **không** dùng `percentile_*` (câu hỏi phỏng vấn kinh điển). Phải đúng cho cả phòng có số nhân viên chẵn và lẻ. Kết quả: `department, median_salary`.
> **Gợi ý:** `ROW_NUMBER() OVER (PARTITION BY department ORDER BY salary)` và `COUNT(*) OVER (PARTITION BY department)`; lấy các dòng `rn IN ((cnt + 1) / 2, (cnt + 2) / 2)` (chia nguyên) rồi `AVG`. Đối chiếu với `percentile_cont`.

### Bài 56 — HAVING với điều kiện tỷ lệ (Medium)
Liệt kê danh mục có tỷ lệ đơn bị `cancelled`/`refunded` trong 6 tháng gần nhất **cao hơn tỷ lệ chung của toàn cửa hàng** cùng kỳ, và có ít nhất 100 đơn. Kết quả: `category, orders, bad_orders, bad_rate, overall_rate`.
> **Gợi ý:** Một đơn có nhiều sản phẩm cùng danh mục → `COUNT(DISTINCT o.id)` và `COUNT(DISTINCT o.id) FILTER (WHERE ...)`. Tỷ lệ chung là scalar subquery đặt trong `HAVING`. `HAVING` chạy sau `GROUP BY`, có thể dùng aggregate; `WHERE` thì không.

### Bài 57 — COUNT và NULL (Easy)
Trong 1 query trên `customers`: `COUNT(*)`, `COUNT(city)`, `COUNT(DISTINCT city)`, số khách `city IS NULL`, và `AVG(tier)` so với `AVG(COALESCE(tier, 0))`. Giải thích từng con số.
> **Gợi ý:** Aggregate (trừ `COUNT(*)`) bỏ qua `NULL`. `COUNT(DISTINCT)` cũng bỏ qua `NULL`.

### Bài 58 — Pivot động (Hard)
Pivot doanh thu: mỗi dòng là `category`, mỗi cột là 1 `payment_method`. Làm theo 2 cách: (a) `crosstab()` từ extension `tablefunc`; (b) `jsonb_object_agg(payment_method, revenue)` để số cột không cố định. Kết quả: `category, card, bank, cod, ewallet` (cách a) / `category, revenue_by_method JSONB` (cách b).
> **Gợi ý:** `CREATE EXTENSION IF NOT EXISTS tablefunc;` `crosstab('source sql có ORDER BY 1,2', 'SELECT DISTINCT payment_method ... ORDER BY 1') AS ct(category text, bank numeric, card numeric, cod numeric, ewallet numeric)` — thứ tự cột phải khớp query thứ 2. SQL thuần không có pivot động thực sự: số cột phải biết trước.

---

## Chủ đề 7 — DML, Index & Tối ưu (bài 59–66)

> Các bài có thay đổi dữ liệu: bọc trong `BEGIN; ... ROLLBACK;` để giữ nguyên dữ liệu mẫu.

### Bài 59 — UPSERT với ON CONFLICT (Medium)
Tạo bảng staging `stock_updates(product_id BIGINT, stock INT)` gồm cả sản phẩm đã có và sản phẩm mới (id > 200). Viết 1 câu `INSERT ... ON CONFLICT (id) DO UPDATE` vào `products`: sản phẩm đã có thì cộng dồn stock, sản phẩm mới thì thêm với tên `'New product <id>'`, giá 0. Trả về dòng nào được insert, dòng nào được update.
> **Gợi ý:** `EXCLUDED.stock` là giá trị định insert. `RETURNING id, (xmax = 0) AS inserted` — mẹo phân biệt insert/update. `ON CONFLICT` cần một unique index/constraint trên cột conflict.

### Bài 60 — UPDATE ... FROM (Medium)
Đặt `discontinued = TRUE` cho sản phẩm không xuất hiện trong đơn hợp lệ nào 120 ngày gần nhất; đồng thời giảm giá 10% cho sản phẩm bán chậm (tổng số lượng < 20 trong 120 ngày). Dùng `UPDATE ... FROM (subquery)` và `RETURNING`.
> **Gợi ý:** `UPDATE products p SET ... FROM (SELECT product_id, SUM(quantity) q ...) s WHERE s.product_id = p.id`. Sản phẩm không bán gì sẽ không có trong `s` → xử lý riêng bằng `NOT EXISTS`.

### Bài 61 — Xoá bản ghi trùng (Medium)
Tạo `CREATE TEMP TABLE od_dup AS SELECT * FROM order_details UNION ALL SELECT * FROM order_details WHERE order_id % 10 = 0;` (bảng không có khoá chính). Xoá dòng trùng, giữ lại 1 dòng mỗi `(order_id, product_id)`. Làm 2 cách: `DELETE ... USING` với `ctid`, và `ROW_NUMBER()`.
> **Gợi ý:** `ctid` là vị trí vật lý của tuple — dùng làm định danh tạm khi bảng không có khoá. `DELETE FROM t a USING t b WHERE a.ctid < b.ctid AND a.order_id = b.order_id AND a.product_id = b.product_id`.

### Bài 62 — EXPLAIN ANALYZE trước và sau khi có index (Medium)
Query: các đơn của `customer_id = 42` trong 90 ngày gần nhất, sắp xếp theo `order_date DESC`. Chạy `EXPLAIN (ANALYZE, BUFFERS)` → tạo index `orders(customer_id, order_date DESC)` → chạy lại. So sánh loại scan, số buffer đọc, thời gian. Thử thêm index chỉ trên `order_date` và giải thích vì sao planner không chọn nó.
> **Gợi ý:** Đọc: `Seq Scan` → `Index Scan`/`Bitmap Heap Scan`; `rows` ước lượng vs `actual rows`. Index nhiều cột: cột lọc bằng `=` đặt trước, cột lọc khoảng / sort đặt sau.

### Bài 63 — Vì sao index không được dùng? (Hard)
Tạo `CREATE INDEX ON customers (email); CREATE INDEX ON orders (order_date);`. Với mỗi query sau, xem `EXPLAIN` và viết lại để dùng được index (hoặc tạo index phù hợp):
1. `WHERE lower(email) = 'customer42@example.com'`
2. `WHERE order_date::date = CURRENT_DATE - 1`
3. `WHERE email LIKE '%42@example.com'`
4. `WHERE EXTRACT(YEAR FROM order_date) = 2026`
5. `WHERE status = 'paid'` (60% bảng) — có nên tạo index không?
> **Gợi ý:** Hàm/ép kiểu bọc lên cột làm điều kiện không *sargable*. Cách sửa: viết thành khoảng `order_date >= X AND order_date < X + 1 day`, *expression index* `ON customers (lower(email))`, `pg_trgm` + GIN cho `LIKE '%...'`. Index trên cột có độ chọn lọc thấp thường bị bỏ qua — Seq Scan rẻ hơn.

### Bài 64 — Partial index & covering index (Hard)
(a) Đơn `pending` rất ít nhưng bị truy vấn liên tục: tạo **partial index** `ON orders (order_date) WHERE status = 'pending'` và so sánh kích thước với index thường (`pg_relation_size`).
(b) Tạo **covering index** `ON orders (customer_id) INCLUDE (order_date, status)` và viết query để đạt `Index Only Scan`. Vì sao có lúc vẫn phải đọc heap (`Heap Fetches`)?
> **Gợi ý:** Partial index chỉ được dùng khi `WHERE` của query suy ra được điều kiện của index. `Index Only Scan` cần visibility map được cập nhật → chạy `VACUUM orders` trước.

### Bài 65 — Phân trang: OFFSET vs keyset (Medium)
Phân trang danh sách đơn theo `(order_date DESC, id DESC)`, 20 dòng/trang. Viết trang 1000 bằng `OFFSET` và bằng keyset (`WHERE (order_date, id) < (:last_date, :last_id)`). So sánh `EXPLAIN ANALYZE`.
> **Gợi ý:** `OFFSET 20000` vẫn phải đọc và bỏ 20 000 dòng. Keyset dùng row-value comparison + index `(order_date DESC, id DESC)` → mọi trang nhanh như nhau, nhưng không nhảy thẳng tới trang N được.

### Bài 66 — Hàng đợi việc với FOR UPDATE SKIP LOCKED (Hard)
Tạo bảng `jobs(id SERIAL PRIMARY KEY, order_id BIGINT, status TEXT DEFAULT 'new', picked_at TIMESTAMPTZ)` chứa các đơn `pending`. Mở **2 phiên psql**, mỗi phiên chạy transaction lấy 5 job `new` và đánh dấu `processing`. Chứng minh 2 worker không lấy trùng job.
> **Gợi ý:** `WITH next AS (SELECT id FROM jobs WHERE status = 'new' ORDER BY id LIMIT 5 FOR UPDATE SKIP LOCKED) UPDATE jobs j SET status = 'processing', picked_at = NOW() FROM next WHERE j.id = next.id RETURNING j.*;`. Thử bỏ `SKIP LOCKED` để thấy phiên 2 bị block.

---

## Chủ đề 8 — Bài phỏng vấn kinh điển (bài 67–80)

### Bài 67 — Lương cao thứ N (Medium)
Viết hàm/truy vấn trả về mức lương cao thứ N (N = 2, 3, 5) — lương trùng tính là 1 mức; nếu không có thì trả `NULL`. Làm 3 cách: `DISTINCT ... OFFSET N-1 LIMIT 1`, `DENSE_RANK()`, và correlated subquery `COUNT(DISTINCT)`. Kết quả: `nth_salary`.
> **Gợi ý:** Bọc trong `SELECT (subquery) AS nth_salary` để trả `NULL` thay vì 0 dòng. Có thể đóng gói thành `CREATE FUNCTION nth_salary(n INT) RETURNS NUMERIC`.

### Bài 68 — Phòng ban lương trung bình cao nhất (Easy)
Tìm phòng ban có lương trung bình cao nhất (nếu đồng hạng thì lấy hết). Kết quả: `department, avg_salary`.
> **Gợi ý:** `HAVING AVG(salary) = (SELECT MAX(avg) FROM (...))` hoặc `RANK()`. Tránh `ORDER BY ... LIMIT 1` vì bỏ mất đồng hạng.

### Bài 69 — Top 3 mức lương mỗi phòng ban (Medium)
Liệt kê nhân viên có lương nằm trong **3 mức lương cao nhất** của phòng (mức trùng được tính 1). Kết quả: `department, name, salary`.
> **Gợi ý:** `DENSE_RANK() ... <= 3`. Hỏi thêm khi phỏng vấn: nếu đề nói "3 người" thì dùng hàm nào?

### Bài 70 — Ba đơn liên tiếp tăng giá trị (Hard)
Tìm khách có ít nhất 3 đơn hợp lệ **liên tiếp** mà giá trị đơn sau luôn lớn hơn đơn trước. Kết quả: `customer_id, order_id_1, order_id_2, order_id_3`.
> **Gợi ý:** `LAG(order_total, 1)` và `LAG(order_total, 2)` cùng `LAG(order_id, ...)` theo thứ tự `order_date`; lọc `t > lag1 AND lag1 > lag2`.

### Bài 71 — Tỷ lệ huỷ theo ngày của khách không phải nội bộ (Medium)
Coi email kết thúc bằng `'0@example.com'` là tài khoản test. Tính tỷ lệ đơn `cancelled` theo ngày trong 14 ngày gần nhất, loại bỏ đơn của tài khoản test, làm tròn 2 chữ số. Kết quả: `day, orders, cancelled, cancellation_rate`.
> **Gợi ý:** Dạng bài "Trips and Users" (LeetCode 262). `ROUND(AVG((status = 'cancelled')::int), 2)` — ép boolean sang int rồi lấy trung bình là ra tỷ lệ.

### Bài 72 — Email trùng không phân biệt hoa thường (Easy)
Tạo `CREATE TEMP TABLE signups AS SELECT email FROM customers UNION ALL SELECT upper(email) FROM customers WHERE id % 50 = 0 UNION ALL SELECT ' ' || email FROM customers WHERE id % 75 = 0;`. Tìm các email bị đăng ký nhiều lần sau khi chuẩn hoá (bỏ khoảng trắng, chữ thường). Kết quả: `normalized_email, cnt`.
> **Gợi ý:** `GROUP BY lower(trim(email)) HAVING COUNT(*) > 1`. Muốn chặn từ gốc: unique index trên `lower(email)` hoặc kiểu `citext`.

### Bài 73 — Retention ngày 1/7/30 (Hard)
Với mỗi tháng có đơn đầu tiên (`cohort_month`), tính % khách có đơn tiếp theo trong vòng 7 ngày, 30 ngày, 90 ngày kể từ đơn đầu tiên. Kết quả: `cohort_month, customers, ret_7d_pct, ret_30d_pct, ret_90d_pct`.
> **Gợi ý:** CTE `first_order` (MIN order_date), CTE `next_order` = đơn sớm nhất **sau** đơn đầu tiên (LEAD hoặc MIN có điều kiện). Rồi `AVG((next_order - first_order <= INTERVAL '7 days')::int)`; khách không có đơn tiếp theo → `COALESCE(..., FALSE)`.

### Bài 74 — Ngày đầu tiên vượt mốc chi tiêu (Medium)
Với mỗi khách, tìm ngày đầu tiên mà tổng chi tiêu lũy kế (đơn hợp lệ) vượt 10 000, và đó là đơn thứ mấy. Khách chưa bao giờ vượt mốc thì không hiện. Kết quả: `customer_id, crossed_at, nth_order, cum_spent`.
> **Gợi ý:** Running sum → lọc `cum_spent >= 10000` → lấy dòng nhỏ nhất mỗi khách (`DISTINCT ON` hoặc `MIN`).

### Bài 75 — Sản phẩm tăng trưởng 3 tháng liên tục (Hard)
Tìm sản phẩm có doanh thu tháng tăng liên tục trong 3 tháng gần nhất đã kết thúc (T-3 < T-2 < T-1). Tháng không có doanh thu tính là 0. Kết quả: `product_id, m3, m2, m1`.
> **Gợi ý:** Dựng khung `product × month` (CROSS JOIN) để có tháng 0 doanh thu, rồi `LAG` hoặc pivot bằng `FILTER`.

### Bài 76 — Cặp khách hàng cùng thành phố đăng ký gần nhau (Medium)
Tìm các cặp khách cùng `city` (khác `NULL`) đăng ký cách nhau dưới 1 giờ; mỗi cặp chỉ xuất hiện 1 lần. Kết quả: `city, customer_a, customer_b, minutes_apart`.
> **Gợi ý:** Self join với `a.id < b.id` để không lặp cặp (a,b)/(b,a) và không ghép với chính nó. Điều kiện `ABS(EXTRACT(EPOCH FROM a.created_at - b.created_at)) < 3600`. Self join là O(n²) — để ý thời gian chạy.

### Bài 77 — Đơn giá trị cao thứ 2 của mỗi khách (Medium)
Với **mọi** khách hàng tier 2, lấy giá trị đơn hợp lệ cao thứ 2 (theo giá trị riêng biệt); không có thì `NULL`. Kết quả: `customer_id, second_highest_order`.
> **Gợi ý:** `DENSE_RANK()` trong CTE, rồi `LEFT JOIN` từ `customers` với điều kiện `rnk = 2` đặt trong `ON` (nhớ bài 36).

### Bài 78 — Xếp hạng theo nhiều tiêu chí và phá hoà (Medium)
Xếp hạng khách trong từng `city` theo: tổng chi tiêu giảm dần → số đơn giảm dần → ngày đăng ký sớm hơn. Lấy top 5 mỗi city. Kết quả: `city, customer_id, total_spent, orders, created_at, rank_in_city`.
> **Gợi ý:** `ROW_NUMBER() OVER (PARTITION BY city ORDER BY total_spent DESC, orders DESC, created_at ASC)`. Luôn có tiêu chí phá hoà cuối cùng duy nhất (vd `id`) để kết quả *deterministic*.

### Bài 79 — Doanh thu cùng kỳ: tháng này đến hôm nay vs cùng kỳ tháng trước (Medium)
So sánh doanh thu từ ngày 1 tới hôm nay của tháng này với cùng số ngày của tháng trước (MTD vs prior MTD). Kết quả: `mtd_revenue, prior_mtd_revenue, change_pct`.
> **Gợi ý:** `SUM(...) FILTER (WHERE order_date >= date_trunc('month', NOW()))` và `FILTER (WHERE order_date >= date_trunc('month', NOW()) - INTERVAL '1 month' AND order_date < NOW() - INTERVAL '1 month')`. Một lần quét bảng.

### Bài 80 — Báo cáo tổng hợp một query (Hard)
Viết **một** query trả về dashboard cho 30 ngày gần nhất, 1 dòng duy nhất: tổng doanh thu, số đơn hợp lệ, AOV, số khách mua, % khách mới (đơn đầu tiên nằm trong 30 ngày), tỷ lệ huỷ, danh mục doanh thu cao nhất, sản phẩm bán chạy nhất (theo số lượng), doanh thu so với 30 ngày trước đó (%).
> **Gợi ý:** Nhiều CTE nhỏ, mỗi CTE trả 1 dòng, cuối cùng `CROSS JOIN` lại. Kiểm tra từng CTE riêng trước khi ghép.
