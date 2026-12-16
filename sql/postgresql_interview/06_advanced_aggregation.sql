SET search_path TO shop;

-- =====================================================================
-- Chủ đề 6 — Aggregation nâng cao (bài 51–58)
-- =====================================================================

-- ### Bài 51 — Pivot trạng thái bằng FILTER (Easy)
-- Theo từng tháng: tổng số đơn, số đơn mỗi trạng thái (mỗi trạng thái 1 cột), và tỷ lệ huỷ. Kết quả: `month, total, pending, paid, shipped, cancelled, refunded, cancel_rate`.
-- > **Gợi ý:** `COUNT(*) FILTER (WHERE status = 'paid')` — gọn hơn `SUM(CASE WHEN ... THEN 1 ELSE 0 END)`.




-- ### Bài 52 — GROUPING SETS / ROLLUP / CUBE (Medium)
-- Doanh thu theo `(city, payment_method)` kèm tổng phụ theo city và tổng chung. Viết bằng `ROLLUP`, sau đó viết lại bằng `GROUPING SETS`. Dùng `GROUPING()` để gán nhãn `'ALL'` thay cho `NULL` — phân biệt được với city `NULL` thật. Kết quả: `city, payment_method, revenue`.
-- > **Gợi ý:** `ROLLUP(a, b)` = `GROUPING SETS ((a, b), (a), ())`. `CUBE(a, b)` thêm `(b)`. `GROUPING(city) = 1` nghĩa là dòng này đang gộp qua city.




-- ### Bài 53 — string_agg / array_agg (Easy)
-- Với mỗi đơn hàng của khách `id = 1`, liệt kê tên sản phẩm trong đơn thành 1 chuỗi, sắp xếp theo tên, phân cách bởi `', '`; và mảng `product_id`. Kết quả: `order_id, products, product_ids`.
-- > **Gợi ý:** `string_agg(p.name, ', ' ORDER BY p.name)`, `array_agg(p.id ORDER BY p.id)`.




-- ### Bài 54 — percentile_cont vs percentile_disc vs mode (Medium)
-- Theo `payment_method`, tính trung vị giá trị đơn bằng `percentile_cont(0.5)` và `percentile_disc(0.5)`, p90, và phí ship hay gặp nhất (`mode()`). Kết quả: `payment_method, median_cont, median_disc, p90, most_common_fee`.
-- > **Gợi ý:** Ordered-set aggregate: `percentile_cont(0.5) WITHIN GROUP (ORDER BY order_total)`. `cont` nội suy (có thể ra giá trị không có thật), `disc` trả về giá trị có thật trong tập.




-- ### Bài 55 — Trung vị không dùng hàm percentile (Hard)
-- Tính trung vị lương theo phòng ban **không** dùng `percentile_*` (câu hỏi phỏng vấn kinh điển). Phải đúng cho cả phòng có số nhân viên chẵn và lẻ. Kết quả: `department, median_salary`.
-- > **Gợi ý:** `ROW_NUMBER() OVER (PARTITION BY department ORDER BY salary)` và `COUNT(*) OVER (PARTITION BY department)`; lấy các dòng `rn IN ((cnt + 1) / 2, (cnt + 2) / 2)` (chia nguyên) rồi `AVG`. Đối chiếu với `percentile_cont`.




-- ### Bài 56 — HAVING với điều kiện tỷ lệ (Medium)
-- Liệt kê danh mục có tỷ lệ đơn bị `cancelled`/`refunded` trong 6 tháng gần nhất **cao hơn tỷ lệ chung của toàn cửa hàng** cùng kỳ, và có ít nhất 100 đơn. Kết quả: `category, orders, bad_orders, bad_rate, overall_rate`.
-- > **Gợi ý:** Một đơn có nhiều sản phẩm cùng danh mục → `COUNT(DISTINCT o.id)` và `COUNT(DISTINCT o.id) FILTER (WHERE ...)`. Tỷ lệ chung là scalar subquery đặt trong `HAVING`. `HAVING` chạy sau `GROUP BY`, có thể dùng aggregate; `WHERE` thì không.




-- ### Bài 57 — COUNT và NULL (Easy)
-- Trong 1 query trên `customers`: `COUNT(*)`, `COUNT(city)`, `COUNT(DISTINCT city)`, số khách `city IS NULL`, và `AVG(tier)` so với `AVG(COALESCE(tier, 0))`. Giải thích từng con số.
-- > **Gợi ý:** Aggregate (trừ `COUNT(*)`) bỏ qua `NULL`. `COUNT(DISTINCT)` cũng bỏ qua `NULL`.




-- ### Bài 58 — Pivot động (Hard)
-- Pivot doanh thu: mỗi dòng là `category`, mỗi cột là 1 `payment_method`. Làm theo 2 cách: (a) `crosstab()` từ extension `tablefunc`; (b) `jsonb_object_agg(payment_method, revenue)` để số cột không cố định. Kết quả: `category, card, bank, cod, ewallet` (cách a) / `category, revenue_by_method JSONB` (cách b).
-- > **Gợi ý:** `CREATE EXTENSION IF NOT EXISTS tablefunc;` `crosstab('source sql có ORDER BY 1,2', 'SELECT DISTINCT payment_method ... ORDER BY 1') AS ct(category text, bank numeric, card numeric, cod numeric, ewallet numeric)` — thứ tự cột phải khớp query thứ 2. SQL thuần không có pivot động thực sự: số cột phải biết trước.
