SET search_path TO shop;

-- =====================================================================
-- Chủ đề 2 — CTE & Recursive CTE (bài 11–20)
-- =====================================================================

-- ### Bài 11 — CTE nhiều bước: phân khúc khách hàng (Medium)
-- Dùng chuỗi CTE: `order_totals` (giá trị mỗi đơn hợp lệ) → `customer_totals` (tổng chi tiêu, số đơn mỗi khách) → phân khúc: `VIP` nếu tổng chi tiêu thuộc top 10%, `Regular` nếu ≥ trung vị, còn lại `Low`. Đếm số khách và tổng chi tiêu mỗi phân khúc. Kết quả: `segment, customers, total_spent`.
-- > **Gợi ý:** Tính ngưỡng bằng CTE `thresholds` với `percentile_cont(0.9)` và `percentile_cont(0.5)` rồi `CROSS JOIN`. Mỗi CTE nên làm 1 việc — dễ đọc, dễ debug từng bước.




-- ### Bài 12 — CTE dùng lại nhiều lần (Medium)
-- Tính doanh thu từng tháng trong 12 tháng gần nhất, so sánh với doanh thu trung bình tháng của chính 12 tháng đó; đánh dấu tháng `above_avg`. Kết quả: `month, revenue, avg_monthly_revenue, above_avg`.
-- > **Gợi ý:** CTE `monthly` được tham chiếu 2 lần (một lần để tính AVG). Từ PG12, CTE được tham chiếu ≥ 2 lần mặc định bị *materialize* (tính 1 lần). Có thể thay bằng `AVG(revenue) OVER ()`.




-- ### Bài 13 — Recursive CTE sinh dãy ngày (Medium)
-- Không dùng `generate_series`, viết recursive CTE sinh 30 ngày gần nhất, sau đó `LEFT JOIN` doanh thu theo ngày để ngày không có đơn vẫn hiện doanh thu 0. Kết quả: `day, revenue`.
-- > **Gợi ý:** `WITH RECURSIVE days(d) AS (SELECT CURRENT_DATE - 29 UNION ALL SELECT d + 1 FROM days WHERE d < CURRENT_DATE)`. Luôn có điều kiện dừng trong phần đệ quy.




-- ### Bài 14 — Cây tổ chức từ CEO (Hard)
-- Từ `employees`, in toàn bộ cây tổ chức: cấp (`level`, CEO = 1), đường dẫn quản lý dạng `An > Binh > Giang > Hieu`, sắp xếp theo đường dẫn để in ra đúng thứ tự cây. Kết quả: `id, name, level, path`.
-- > **Gợi ý:** Anchor: `WHERE manager_id IS NULL`. Phần đệ quy join `employees e ON e.manager_id = t.id`, `path || ' > ' || e.name`, `level + 1`. Thụt lề cho đẹp: `repeat('  ', level - 1) || name`.




-- ### Bài 15 — Toàn bộ cấp dưới & tổng lương team (Hard)
-- Với **mỗi** quản lý (người có ít nhất 1 cấp dưới), đếm tổng số cấp dưới trực tiếp + gián tiếp và tổng lương của cả team (không tính bản thân quản lý). Kết quả: `manager_id, manager_name, team_size, team_salary`.
-- > **Gợi ý:** Recursive CTE sinh cặp `(root_manager_id, employee_id)`: anchor là mọi cặp (manager_id, id) trực tiếp, phần đệ quy nối tiếp xuống dưới với cùng `root_manager_id`. Sau đó `GROUP BY root_manager_id`.




-- ### Bài 16 — Chuỗi quản lý từ dưới lên (Medium)
-- Với nhân viên `Xuan` (id 19), liệt kê toàn bộ chuỗi quản lý từ trực tiếp lên tới CEO. Kết quả: `step, id, name, salary` (step 1 = quản lý trực tiếp).
-- > **Gợi ý:** Đệ quy đi ngược: anchor là quản lý trực tiếp của nhân viên, phần đệ quy `JOIN employees m ON m.id = t.manager_id`. Dừng khi `manager_id IS NULL`.




-- ### Bài 17 — Phát hiện vòng lặp trong dữ liệu cây (Hard)
-- Tạo bảng tạm `emp_bad` bằng `CREATE TEMP TABLE emp_bad AS SELECT * FROM employees;` rồi cố tình tạo vòng lặp: `UPDATE emp_bad SET manager_id = 19 WHERE id = 7;` (7 → 19 → 7). Viết recursive CTE đi từ CEO mà **không bị lặp vô hạn**, và chỉ ra những nhân viên nằm trong vòng lặp. Kết quả: `id, name, path, is_cycle`.
-- > **Gợi ý:** Cách 1 (mọi phiên bản): mang theo mảng `path_ids BIGINT[]`, chỉ đệ quy khi `NOT e.id = ANY(path_ids)`. Cách 2 (PG14+): mệnh đề `CYCLE id SET is_cycle USING path`. Lưu ý: nhân viên trong vòng lặp có thể không đi tới được từ CEO — hãy anchor từ mọi nhân viên để tìm chúng.




-- ### Bài 18 — MATERIALIZED vs NOT MATERIALIZED (Hard)
-- Viết CTE `big_orders` lấy mọi đơn và giá trị đơn, rồi query chính chỉ lọc `WHERE customer_id = 42`. Chạy `EXPLAIN ANALYZE` với `WITH big_orders AS MATERIALIZED (...)` và `AS NOT MATERIALIZED (...)`. So sánh số dòng được quét và thời gian; giải thích *predicate pushdown*.
-- > **Gợi ý:** Khi CTE bị materialize, điều kiện ở query ngoài **không** đẩy vào trong CTE được → phải tính toàn bộ CTE trước. Trước PG12 mọi CTE đều là "optimization fence".




-- ### Bài 19 — Data-modifying CTE: lưu trữ đơn cũ (Hard)
-- Trong một transaction (kết thúc bằng `ROLLBACK` để giữ dữ liệu), chuyển các đơn `cancelled` cũ hơn 1 năm sang bảng `orders_archive` (tạo bằng `CREATE TABLE orders_archive (LIKE orders INCLUDING ALL)`) bằng **một câu lệnh** duy nhất. Nhớ xử lý `order_details` trước vì có khoá ngoại. Kết quả: số dòng đã chuyển.
-- > **Gợi ý:** `WITH del_details AS (DELETE FROM order_details WHERE order_id IN (...) RETURNING order_id), moved AS (DELETE FROM orders WHERE ... RETURNING *) INSERT INTO orders_archive SELECT * FROM moved;`. Mọi CTE trong cùng câu lệnh nhìn thấy cùng một *snapshot* — các CTE không thấy thay đổi của nhau.




-- ### Bài 20 — Ngày giao dự kiến theo ngày làm việc (Hard)
-- Với mỗi đơn `paid` trong 7 ngày gần nhất, tính ngày giao dự kiến = ngày đặt + **3 ngày làm việc** (bỏ Thứ 7, Chủ nhật). Dùng recursive CTE đếm từng ngày. Kết quả: `order_id, order_day, expected_delivery_day`.
-- > **Gợi ý:** CTE đệ quy mang theo `(order_id, d, business_days_counted)`; mỗi bước `d + 1`, cộng 1 vào bộ đếm nếu `EXTRACT(ISODOW FROM d + 1) < 6`. Dừng khi bộ đếm = 3. Thử viết lại bằng `generate_series` + `row_number()` cho gọn.
