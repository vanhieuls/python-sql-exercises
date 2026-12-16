SET search_path TO shop;

-- =====================================================================
-- Chủ đề 8 — Bài phỏng vấn kinh điển (bài 67–80)
-- =====================================================================

-- ### Bài 67 — Lương cao thứ N (Medium)
-- Viết hàm/truy vấn trả về mức lương cao thứ N (N = 2, 3, 5) — lương trùng tính là 1 mức; nếu không có thì trả `NULL`. Làm 3 cách: `DISTINCT ... OFFSET N-1 LIMIT 1`, `DENSE_RANK()`, và correlated subquery `COUNT(DISTINCT)`. Kết quả: `nth_salary`.
-- > **Gợi ý:** Bọc trong `SELECT (subquery) AS nth_salary` để trả `NULL` thay vì 0 dòng. Có thể đóng gói thành `CREATE FUNCTION nth_salary(n INT) RETURNS NUMERIC`.




-- ### Bài 68 — Phòng ban lương trung bình cao nhất (Easy)
-- Tìm phòng ban có lương trung bình cao nhất (nếu đồng hạng thì lấy hết). Kết quả: `department, avg_salary`.
-- > **Gợi ý:** `HAVING AVG(salary) = (SELECT MAX(avg) FROM (...))` hoặc `RANK()`. Tránh `ORDER BY ... LIMIT 1` vì bỏ mất đồng hạng.




-- ### Bài 69 — Top 3 mức lương mỗi phòng ban (Medium)
-- Liệt kê nhân viên có lương nằm trong **3 mức lương cao nhất** của phòng (mức trùng được tính 1). Kết quả: `department, name, salary`.
-- > **Gợi ý:** `DENSE_RANK() ... <= 3`. Hỏi thêm khi phỏng vấn: nếu đề nói "3 người" thì dùng hàm nào?




-- ### Bài 70 — Ba đơn liên tiếp tăng giá trị (Hard)
-- Tìm khách có ít nhất 3 đơn hợp lệ **liên tiếp** mà giá trị đơn sau luôn lớn hơn đơn trước. Kết quả: `customer_id, order_id_1, order_id_2, order_id_3`.
-- > **Gợi ý:** `LAG(order_total, 1)` và `LAG(order_total, 2)` cùng `LAG(order_id, ...)` theo thứ tự `order_date`; lọc `t > lag1 AND lag1 > lag2`.




-- ### Bài 71 — Tỷ lệ huỷ theo ngày của khách không phải nội bộ (Medium)
-- Coi email kết thúc bằng `'0@example.com'` là tài khoản test. Tính tỷ lệ đơn `cancelled` theo ngày trong 14 ngày gần nhất, loại bỏ đơn của tài khoản test, làm tròn 2 chữ số. Kết quả: `day, orders, cancelled, cancellation_rate`.
-- > **Gợi ý:** Dạng bài "Trips and Users" (LeetCode 262). `ROUND(AVG((status = 'cancelled')::int), 2)` — ép boolean sang int rồi lấy trung bình là ra tỷ lệ.




-- ### Bài 72 — Email trùng không phân biệt hoa thường (Easy)
-- Tạo `CREATE TEMP TABLE signups AS SELECT email FROM customers UNION ALL SELECT upper(email) FROM customers WHERE id % 50 = 0 UNION ALL SELECT ' ' || email FROM customers WHERE id % 75 = 0;`. Tìm các email bị đăng ký nhiều lần sau khi chuẩn hoá (bỏ khoảng trắng, chữ thường). Kết quả: `normalized_email, cnt`.
-- > **Gợi ý:** `GROUP BY lower(trim(email)) HAVING COUNT(*) > 1`. Muốn chặn từ gốc: unique index trên `lower(email)` hoặc kiểu `citext`.




-- ### Bài 73 — Retention ngày 1/7/30 (Hard)
-- Với mỗi tháng có đơn đầu tiên (`cohort_month`), tính % khách có đơn tiếp theo trong vòng 7 ngày, 30 ngày, 90 ngày kể từ đơn đầu tiên. Kết quả: `cohort_month, customers, ret_7d_pct, ret_30d_pct, ret_90d_pct`.
-- > **Gợi ý:** CTE `first_order` (MIN order_date), CTE `next_order` = đơn sớm nhất **sau** đơn đầu tiên (LEAD hoặc MIN có điều kiện). Rồi `AVG((next_order - first_order <= INTERVAL '7 days')::int)`; khách không có đơn tiếp theo → `COALESCE(..., FALSE)`.




-- ### Bài 74 — Ngày đầu tiên vượt mốc chi tiêu (Medium)
-- Với mỗi khách, tìm ngày đầu tiên mà tổng chi tiêu lũy kế (đơn hợp lệ) vượt 10 000, và đó là đơn thứ mấy. Khách chưa bao giờ vượt mốc thì không hiện. Kết quả: `customer_id, crossed_at, nth_order, cum_spent`.
-- > **Gợi ý:** Running sum → lọc `cum_spent >= 10000` → lấy dòng nhỏ nhất mỗi khách (`DISTINCT ON` hoặc `MIN`).




-- ### Bài 75 — Sản phẩm tăng trưởng 3 tháng liên tục (Hard)
-- Tìm sản phẩm có doanh thu tháng tăng liên tục trong 3 tháng gần nhất đã kết thúc (T-3 < T-2 < T-1). Tháng không có doanh thu tính là 0. Kết quả: `product_id, m3, m2, m1`.
-- > **Gợi ý:** Dựng khung `product × month` (CROSS JOIN) để có tháng 0 doanh thu, rồi `LAG` hoặc pivot bằng `FILTER`.




-- ### Bài 76 — Cặp khách hàng cùng thành phố đăng ký gần nhau (Medium)
-- Tìm các cặp khách cùng `city` (khác `NULL`) đăng ký cách nhau dưới 1 giờ; mỗi cặp chỉ xuất hiện 1 lần. Kết quả: `city, customer_a, customer_b, minutes_apart`.
-- > **Gợi ý:** Self join với `a.id < b.id` để không lặp cặp (a,b)/(b,a) và không ghép với chính nó. Điều kiện `ABS(EXTRACT(EPOCH FROM a.created_at - b.created_at)) < 3600`. Self join là O(n²) — để ý thời gian chạy.




-- ### Bài 77 — Đơn giá trị cao thứ 2 của mỗi khách (Medium)
-- Với **mọi** khách hàng tier 2, lấy giá trị đơn hợp lệ cao thứ 2 (theo giá trị riêng biệt); không có thì `NULL`. Kết quả: `customer_id, second_highest_order`.
-- > **Gợi ý:** `DENSE_RANK()` trong CTE, rồi `LEFT JOIN` từ `customers` với điều kiện `rnk = 2` đặt trong `ON` (nhớ bài 36).




-- ### Bài 78 — Xếp hạng theo nhiều tiêu chí và phá hoà (Medium)
-- Xếp hạng khách trong từng `city` theo: tổng chi tiêu giảm dần → số đơn giảm dần → ngày đăng ký sớm hơn. Lấy top 5 mỗi city. Kết quả: `city, customer_id, total_spent, orders, created_at, rank_in_city`.
-- > **Gợi ý:** `ROW_NUMBER() OVER (PARTITION BY city ORDER BY total_spent DESC, orders DESC, created_at ASC)`. Luôn có tiêu chí phá hoà cuối cùng duy nhất (vd `id`) để kết quả *deterministic*.




-- ### Bài 79 — Doanh thu cùng kỳ: tháng này đến hôm nay vs cùng kỳ tháng trước (Medium)
-- So sánh doanh thu từ ngày 1 tới hôm nay của tháng này với cùng số ngày của tháng trước (MTD vs prior MTD). Kết quả: `mtd_revenue, prior_mtd_revenue, change_pct`.
-- > **Gợi ý:** `SUM(...) FILTER (WHERE order_date >= date_trunc('month', NOW()))` và `FILTER (WHERE order_date >= date_trunc('month', NOW()) - INTERVAL '1 month' AND order_date < NOW() - INTERVAL '1 month')`. Một lần quét bảng.




-- ### Bài 80 — Báo cáo tổng hợp một query (Hard)
-- Viết **một** query trả về dashboard cho 30 ngày gần nhất, 1 dòng duy nhất: tổng doanh thu, số đơn hợp lệ, AOV, số khách mua, % khách mới (đơn đầu tiên nằm trong 30 ngày), tỷ lệ huỷ, danh mục doanh thu cao nhất, sản phẩm bán chạy nhất (theo số lượng), doanh thu so với 30 ngày trước đó (%).
-- > **Gợi ý:** Nhiều CTE nhỏ, mỗi CTE trả 1 dòng, cuối cùng `CROSS JOIN` lại. Kiểm tra từng CTE riêng trước khi ghép.
