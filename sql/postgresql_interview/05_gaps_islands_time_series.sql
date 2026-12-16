SET search_path TO shop;

-- =====================================================================
-- Chủ đề 5 — Gaps & Islands, chuỗi thời gian (bài 43–50)
-- =====================================================================

-- ### Bài 43 — Chuỗi ngày đăng nhập liên tiếp dài nhất (Hard)
-- Với mỗi khách trong `customer_logins`, tìm chuỗi ngày đăng nhập liên tiếp dài nhất, kèm ngày bắt đầu và kết thúc. Kết quả: `customer_id, streak_start, streak_end, streak_days`.
-- > **Gợi ý:** Kỹ thuật kinh điển: `login_date - ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY login_date)::int` là hằng số trong cùng một chuỗi liên tiếp → `GROUP BY customer_id, grp`. Sau đó lấy chuỗi dài nhất mỗi khách (`DISTINCT ON` hoặc `ROW_NUMBER`).




-- ### Bài 44 — Khoảng trống không đăng nhập (Medium)
-- Tìm các khoảng nghỉ > 7 ngày giữa 2 lần đăng nhập liên tiếp của từng khách. Kết quả: `customer_id, gap_start, gap_end, gap_days`.
-- > **Gợi ý:** `LEAD(login_date) OVER (PARTITION BY customer_id ORDER BY login_date)`; khoảng trống từ `login_date + 1` tới `next_login - 1`.




-- ### Bài 45 — Ngày không có đơn hàng (Easy)
-- Liệt kê các ngày trong 180 ngày gần nhất **không có đơn `refunded` nào thanh toán bằng `ewallet`** (dữ liệu tổng thì ngày nào cũng có đơn, nên lọc tập con hiếm này để thấy khoảng trống). Thêm cột đếm số đơn như vậy cho mọi ngày để kiểm tra. Kết quả: `day, orders`.
-- > **Gợi ý:** `generate_series(CURRENT_DATE - 179, CURRENT_DATE, INTERVAL '1 day')::date` `LEFT JOIN` số đơn theo ngày.




-- ### Bài 46 — Gom đợt hoạt động (sessionization) (Hard)
-- Gom các lần đăng nhập của mỗi khách thành "đợt hoạt động": 2 lần đăng nhập cách nhau ≤ 2 ngày thuộc cùng một đợt. Thống kê số đợt, độ dài đợt trung bình mỗi khách. Kết quả: `customer_id, sessions, avg_session_days`.
-- > **Gợi ý:** Bước 1: `is_new = CASE WHEN login_date - LAG(login_date) OVER (...) > 2 OR LAG(...) IS NULL THEN 1 ELSE 0 END`. Bước 2: `session_id = SUM(is_new) OVER (PARTITION BY customer_id ORDER BY login_date)`. Bước 3: `GROUP BY customer_id, session_id`.




-- ### Bài 47 — Khách mua hàng 3 tháng liên tiếp (Hard)
-- Tìm khách có đơn hợp lệ trong ít nhất 3 tháng **liên tiếp** (bất kỳ đâu trong lịch sử). Kết quả: `customer_id, first_month, last_month, consecutive_months`.
-- > **Gợi ý:** Gaps & islands theo tháng: đổi tháng thành số nguyên `EXTRACT(YEAR FROM m) * 12 + EXTRACT(MONTH FROM m)` rồi trừ `ROW_NUMBER()`.




-- ### Bài 48 — Doanh thu theo tuần ISO và cùng kỳ năm trước (Medium)
-- Doanh thu theo tuần ISO (năm ISO + số tuần) và doanh thu của cùng tuần năm trước (nếu có dữ liệu). Kết quả: `iso_year, iso_week, revenue, revenue_last_year, yoy_pct`.
-- > **Gợi ý:** `EXTRACT(ISOYEAR FROM order_date)`, `EXTRACT(WEEK FROM order_date)`. Self join theo `iso_year = iso_year - 1 AND iso_week = iso_week`, hoặc `LAG(revenue) OVER (PARTITION BY iso_week ORDER BY iso_year)`. Chú ý: năm thường ≠ năm ISO ở các ngày đầu/cuối năm.




-- ### Bài 49 — Từ đăng ký đến đơn đầu tiên (Medium)
-- Tính số ngày từ `customers.created_at` tới đơn hợp lệ đầu tiên, phân thành bucket `0-7, 8-30, 31-90, 91-180, >180` ngày (bỏ những trường hợp âm do lỗi dữ liệu, đếm riêng). Kết quả: `bucket, customers, pct`.
-- > **Gợi ý:** `width_bucket()` hoặc `CASE`. Muốn bucket sắp xếp đúng thứ tự thì thêm cột `bucket_order`.




-- ### Bài 50 — Khách active tại mỗi cuối tháng (Hard)
-- Với mỗi tháng trong 12 tháng gần nhất, đếm số khách "active" tại ngày cuối tháng — tức có ít nhất 1 đơn hợp lệ trong 30 ngày tính tới ngày cuối tháng đó. Kết quả: `month_end, active_customers`.
-- > **Gợi ý:** Sinh danh sách ngày cuối tháng → `JOIN orders ON order_date > month_end - INTERVAL '30 days' AND order_date <= month_end` (non-equi join) → `COUNT(DISTINCT customer_id)`.
