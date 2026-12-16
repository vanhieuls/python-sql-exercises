SET search_path TO shop;

-- =====================================================================
-- Chủ đề 1 — Subquery (bài 1–10)
-- =====================================================================

-- ### Bài 1 — Sản phẩm đắt hơn giá trung bình (Easy)
-- Liệt kê các sản phẩm có `unit_price` lớn hơn giá trung bình của toàn bộ sản phẩm, kèm cột giá trung bình để đối chiếu. Kết quả: `id, name, unit_price, avg_price`.
-- > **Gợi ý:** Scalar subquery `(SELECT AVG(unit_price) FROM products)` dùng được cả trong `SELECT` lẫn `WHERE`. Một scalar subquery phải trả về đúng 1 dòng 1 cột, nếu nhiều hơn sẽ lỗi.




-- ### Bài 2 — Sản phẩm đắt nhất trong từng danh mục (Medium)
-- Với mỗi `category`, lấy (các) sản phẩm có giá cao nhất. Dùng **correlated subquery**. Kết quả: `category, id, name, unit_price`.
-- > **Gợi ý:** `WHERE p.unit_price = (SELECT MAX(p2.unit_price) FROM products p2 WHERE p2.category = p.category)`. Những sản phẩm có `category IS NULL` có xuất hiện không? Vì sao? (`NULL = NULL` không phải TRUE). Sửa bằng `IS NOT DISTINCT FROM`.




-- ### Bài 3 — Khách hàng từng có đơn bị hoàn tiền (Easy)
-- Tìm khách hàng có ít nhất 1 đơn `refunded`. Viết 2 cách: `IN (subquery)` và `EXISTS`. Kết quả: `id, name, email`.
-- > **Gợi ý:** `EXISTS (SELECT 1 FROM orders o WHERE o.customer_id = c.id AND o.status = 'refunded')`. Chạy `EXPLAIN` cả 2 cách — planner thường biến cả hai thành *semi join* nên hiệu năng gần như nhau.




-- ### Bài 4 — Bẫy NOT IN với NULL (Medium)
-- (a) Tìm sản phẩm chưa từng được bán bằng 3 cách: `NOT IN`, `NOT EXISTS`, `LEFT JOIN ... IS NULL`.
-- (b) Chạy câu sau và giải thích vì sao kết quả rỗng:
-- ```sql
-- SELECT id, name, city FROM customers
-- WHERE city NOT IN (SELECT city FROM customers WHERE tier = 3);
-- ```
-- (c) Sửa lại để ra đúng kết quả mong muốn.
-- > **Gợi ý:** `x NOT IN (a, b, NULL)` ⇔ `x <> a AND x <> b AND x <> NULL` → luôn `NULL`/FALSE. Dùng `NOT EXISTS` hoặc lọc `WHERE city IS NOT NULL` trong subquery. Đây là câu hỏi phỏng vấn rất hay gặp.




-- ### Bài 5 — ANY / ALL (Medium)
-- (a) Liệt kê sản phẩm `electronics` đắt hơn **tất cả** sản phẩm `books`.
-- (b) Liệt kê sản phẩm `electronics` đắt hơn **ít nhất một** sản phẩm `books`.
-- Kết quả: `id, name, unit_price`.
-- > **Gợi ý:** `> ALL (subquery)` ⇔ `> MAX(...)`; `> ANY (subquery)` ⇔ `> MIN(...)`. Cẩn thận: `> ALL` với subquery rỗng trả TRUE cho mọi dòng.




-- ### Bài 6 — Derived table: số đơn trung bình mỗi khách theo thành phố (Medium)
-- Tính trung bình số đơn hợp lệ trên mỗi khách hàng, nhóm theo `city` (gộp `NULL` thành `'Unknown'`). Chỉ tính những khách có ít nhất 1 đơn. Kết quả: `city, customers, avg_orders_per_customer`.
-- > **Gợi ý:** Subquery trong `FROM` đếm số đơn theo `customer_id`, sau đó join `customers` và `GROUP BY city`. Derived table trong Postgres bắt buộc có alias.




-- ### Bài 7 — Đơn lớn hơn trung bình của chính khách đó (Medium)
-- Tìm các đơn hợp lệ có giá trị (tổng doanh thu dòng) lớn hơn giá trị trung bình các đơn hợp lệ **của cùng khách hàng**. Viết bằng correlated subquery, sau đó viết lại bằng window function và so sánh `EXPLAIN ANALYZE`. Kết quả: `order_id, customer_id, order_total, customer_avg`.
-- > **Gợi ý:** Tạo CTE `order_totals(order_id, customer_id, order_total)` trước. Cách window: `AVG(order_total) OVER (PARTITION BY customer_id)`. Correlated subquery chạy lại cho từng dòng → thường chậm hơn nhiều.




-- ### Bài 8 — Scalar subquery trong SELECT vs JOIN (Medium)
-- Với mỗi khách hàng tier 1, hiển thị ngày đặt đơn gần nhất và tổng số đơn bằng **2 scalar subquery** trong `SELECT`. Sau đó viết lại bằng `LEFT JOIN` + `GROUP BY`. Kết quả: `id, name, last_order_date, order_count`.
-- > **Gợi ý:** Khách không có đơn: scalar subquery `COUNT(*)` trả 0, còn `MAX(...)` trả `NULL`. Ở cách JOIN cần `COUNT(o.id)` chứ không phải `COUNT(*)` — tại sao?




-- ### Bài 9 — LATERAL: 3 đơn gần nhất của mỗi khách (Hard)
-- Với mỗi khách hàng tier 1, lấy 3 đơn gần nhất (mọi trạng thái). Khách chưa có đơn vẫn phải xuất hiện. Kết quả: `customer_id, order_id, order_date, status`.
-- > **Gợi ý:** `FROM customers c LEFT JOIN LATERAL (SELECT ... FROM orders o WHERE o.customer_id = c.id ORDER BY order_date DESC LIMIT 3) x ON TRUE`. LATERAL cho phép subquery trong `FROM` tham chiếu bảng đứng trước nó. Nếu có index `(customer_id, order_date DESC)` thì đây là cách top-N-per-group nhanh nhất.




-- ### Bài 10 — Relational division: khách mua đủ mọi danh mục (Hard)
-- Tìm khách hàng đã mua (đơn hợp lệ) sản phẩm thuộc **tất cả** các danh mục (bỏ qua category `NULL`). Viết 2 cách: `GROUP BY ... HAVING COUNT(DISTINCT category) = (SELECT COUNT(DISTINCT category) ...)` và `NOT EXISTS` lồng nhau ("không tồn tại danh mục nào mà khách chưa mua"). Kết quả: `customer_id, name`.
-- > **Gợi ý:** Cách double `NOT EXISTS`: `WHERE NOT EXISTS (SELECT 1 FROM (SELECT DISTINCT category ...) cat WHERE NOT EXISTS (SELECT 1 FROM orders o JOIN order_details d ... WHERE o.customer_id = c.id AND p.category = cat.category))`.
