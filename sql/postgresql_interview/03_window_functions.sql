SET search_path TO shop;

-- =====================================================================
-- Chủ đề 3 — Window Functions (bài 21–34)
-- =====================================================================

-- ### Bài 21 — ROW_NUMBER vs RANK vs DENSE_RANK (Easy)
-- Xếp hạng nhân viên theo lương giảm dần **trong từng phòng ban**, hiển thị cả 3 hàm để thấy khác biệt khi đồng lương. Kết quả: `department, name, salary, row_num, rnk, dense_rnk`.
-- > **Gợi ý:** `OVER (PARTITION BY department ORDER BY salary DESC)`. Phòng Engineering và Finance có lương trùng — xem `RANK` nhảy số còn `DENSE_RANK` thì không.




-- ### Bài 22 — Top 3 sản phẩm theo doanh thu mỗi danh mục (Medium)
-- Trong 90 ngày gần nhất, lấy top 3 sản phẩm theo doanh thu mỗi danh mục. Nếu đồng hạng ở vị trí thứ 3 thì lấy hết. Kết quả: `category, product_id, name, revenue, rnk`.
-- > **Gợi ý:** Tính doanh thu theo sản phẩm trong CTE → `DENSE_RANK()` hoặc `RANK()` (đề yêu cầu lấy hết đồng hạng nên không dùng `ROW_NUMBER`) → lọc ở query ngoài (không lọc window function trong `WHERE` được).




-- ### Bài 23 — Running total, reset theo tháng (Medium)
-- Tính doanh thu từng ngày trong 3 tháng gần nhất kèm doanh thu lũy kế **từ đầu tháng** (month-to-date). Kết quả: `day, revenue, mtd_revenue`.
-- > **Gợi ý:** `SUM(revenue) OVER (PARTITION BY date_trunc('month', day) ORDER BY day)`. Mặc định khi có `ORDER BY`, frame là `RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW`.




-- ### Bài 24 — Tăng trưởng MoM với LAG (Medium)
-- Doanh thu theo tháng, doanh thu tháng trước và % tăng trưởng. Tháng đầu tiên hiển thị `NULL`, tránh lỗi chia cho 0. Kết quả: `month, revenue, prev_revenue, mom_pct`.
-- > **Gợi ý:** `LAG(revenue) OVER (ORDER BY month)`; `ROUND(100.0 * (revenue - prev) / NULLIF(prev, 0), 2)`.




-- ### Bài 25 — Khoảng cách giữa các lần mua (Medium)
-- Với mỗi khách, tính số ngày giữa 2 đơn hợp lệ liên tiếp, sau đó tính trung bình khoảng cách mua lại của mỗi khách (chỉ khách có ≥ 3 đơn). Kết quả: `customer_id, orders, avg_days_between_orders`.
-- > **Gợi ý:** `order_date - LAG(order_date) OVER (PARTITION BY customer_id ORDER BY order_date)` ra `interval`; dùng `EXTRACT(EPOCH FROM ...) / 86400` để ra số ngày.




-- ### Bài 26 — Moving average 7 ngày: ROWS vs RANGE (Hard)
-- Tính trung bình doanh thu 7 ngày trượt theo 2 cách: `ROWS BETWEEN 6 PRECEDING AND CURRENT ROW` và `RANGE BETWEEN INTERVAL '6 days' PRECEDING AND CURRENT ROW`. Xoá bớt dữ liệu (lọc bỏ ngày Chủ nhật trước khi tính) để thấy 2 cách cho kết quả khác nhau. Kết quả: `day, revenue, ma7_rows, ma7_range`.
-- > **Gợi ý:** `ROWS` đếm theo **số dòng** — thiếu ngày thì cửa sổ kéo dài quá 7 ngày lịch. `RANGE` với offset dựa trên **giá trị** cột `ORDER BY` nên đúng 7 ngày lịch (cột order phải là kiểu date/timestamp/số). Cách chuẩn khác: dựng đủ ngày bằng `generate_series` rồi dùng `ROWS`.




-- ### Bài 27 — Bẫy LAST_VALUE và frame mặc định (Medium)
-- Với mỗi khách, hiển thị trên mọi dòng đơn: ngày đơn đầu tiên (`FIRST_VALUE`) và ngày đơn cuối cùng (`LAST_VALUE`). Viết bản "ngây thơ" trước và giải thích vì sao `LAST_VALUE` ra sai, sau đó sửa. Kết quả: `customer_id, order_id, order_date, first_order, last_order`.
-- > **Gợi ý:** Frame mặc định chỉ tới `CURRENT ROW` → `LAST_VALUE` = chính dòng hiện tại. Sửa bằng `ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING`, hoặc dùng `MAX(order_date) OVER (PARTITION BY customer_id)`.




-- ### Bài 28 — NTILE chia nhóm khách hàng (Medium)
-- Chia khách hàng (có đơn hợp lệ) thành 4 nhóm theo tổng chi tiêu bằng `NTILE(4)`. Với mỗi nhóm tính số khách, chi tiêu min/max/trung bình và % tổng doanh thu. Kết quả: `quartile, customers, min_spent, max_spent, avg_spent, revenue_share_pct`.
-- > **Gợi ý:** `NTILE(4) OVER (ORDER BY total_spent DESC)`; % share dùng `SUM(SUM(total_spent)) OVER ()` sau `GROUP BY quartile` (window bọc ngoài aggregate).




-- ### Bài 29 — PERCENT_RANK và CUME_DIST (Medium)
-- Với mỗi nhân viên, tính `PERCENT_RANK()` và `CUME_DIST()` theo lương toàn công ty, và hiển thị câu dạng "lương cao hơn X% nhân viên". Kết quả: `name, salary, pct_rank, cume_dist`.
-- > **Gợi ý:** `PERCENT_RANK = (rank - 1) / (n - 1)`, `CUME_DIST = (số dòng ≤ giá trị hiện tại) / n`. So sánh 2 cột ở các dòng đồng lương.




-- ### Bài 30 — Pareto 80/20 sản phẩm (Hard)
-- Xếp sản phẩm theo doanh thu 180 ngày gần nhất giảm dần, tính % doanh thu lũy kế. Liệt kê nhóm sản phẩm tạo ra 80% doanh thu đầu tiên và cho biết nhóm này chiếm bao nhiêu % số sản phẩm. Kết quả: `product_id, revenue, cum_pct` + 1 dòng tổng kết (truy vấn riêng).
-- > **Gợi ý:** `SUM(revenue) OVER (ORDER BY revenue DESC, product_id ROWS UNBOUNDED PRECEDING) / SUM(revenue) OVER ()`. Thêm `product_id` vào `ORDER BY` + dùng `ROWS` để đồng hạng không bị cộng gộp (khác biệt `ROWS` vs `RANGE` khi trùng giá trị).




-- ### Bài 31 — Nhân viên lương cao hơn trung bình phòng ban (Easy)
-- Không dùng `GROUP BY`, liệt kê nhân viên có lương > lương trung bình phòng mình, kèm chênh lệch. Kết quả: `department, name, salary, dept_avg, diff`.
-- > **Gợi ý:** `AVG(salary) OVER (PARTITION BY department)` trong subquery/CTE, lọc ở ngoài.




-- ### Bài 32 — NTH_VALUE: đơn thứ hai (Medium)
-- Với mỗi khách có ≥ 2 đơn hợp lệ, lấy ngày đơn thứ nhất, ngày đơn thứ hai và số ngày từ đơn 1 đến đơn 2. Tính trung bình số ngày này trên toàn bộ khách. Kết quả: `customer_id, first_order, second_order, days_to_second`.
-- > **Gợi ý:** `NTH_VALUE(order_date, 2) OVER (PARTITION BY customer_id ORDER BY order_date ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING)`. Hoặc `ROW_NUMBER()` rồi pivot bằng `MAX(...) FILTER (WHERE rn = 2)`.




-- ### Bài 33 — WINDOW clause đặt tên & nhiều chỉ số (Medium)
-- Trong 1 query, theo từng khách và theo thứ tự đơn: số thứ tự đơn, tổng chi tiêu lũy kế, giá trị đơn lớn nhất tính tới hiện tại, giá trị đơn trước đó. Dùng mệnh đề `WINDOW w AS (...)` để không lặp lại định nghĩa. Kết quả: `customer_id, order_id, order_total, nth_order, cum_spent, max_so_far, prev_total`.
-- > **Gợi ý:** `... OVER w ... FROM ... WINDOW w AS (PARTITION BY customer_id ORDER BY order_date)`. Window aggregate cũng nhận được `FILTER (WHERE ...)`, ví dụ `COUNT(*) FILTER (WHERE status = 'cancelled') OVER w`.




-- ### Bài 34 — Dedup giữ bản ghi mới nhất (Medium)
-- Tạo bảng tạm có dòng trùng:
-- ```sql
-- CREATE TEMP TABLE customer_updates AS
-- SELECT id AS customer_id, city, NOW() - (random() * 30) * INTERVAL '1 day' AS updated_at
-- FROM customers, generate_series(1, 3);
-- ```
-- Lấy bản cập nhật mới nhất cho mỗi `customer_id` bằng 2 cách: `ROW_NUMBER()` và `DISTINCT ON`. Kết quả: `customer_id, city, updated_at`.
-- > **Gợi ý:** `SELECT DISTINCT ON (customer_id) * FROM customer_updates ORDER BY customer_id, updated_at DESC` — đặc sản của Postgres, `ORDER BY` phải bắt đầu bằng các cột trong `DISTINCT ON`.
