SET search_path TO shop;

-- =====================================================================
-- Chủ đề 7 — DML, Index & Tối ưu (bài 59–66)
-- =====================================================================

-- ### Bài 59 — UPSERT với ON CONFLICT (Medium)
-- Tạo bảng staging `stock_updates(product_id BIGINT, stock INT)` gồm cả sản phẩm đã có và sản phẩm mới (id > 200). Viết 1 câu `INSERT ... ON CONFLICT (id) DO UPDATE` vào `products`: sản phẩm đã có thì cộng dồn stock, sản phẩm mới thì thêm với tên `'New product <id>'`, giá 0. Trả về dòng nào được insert, dòng nào được update.
-- > **Gợi ý:** `EXCLUDED.stock` là giá trị định insert. `RETURNING id, (xmax = 0) AS inserted` — mẹo phân biệt insert/update. `ON CONFLICT` cần một unique index/constraint trên cột conflict.




-- ### Bài 60 — UPDATE ... FROM (Medium)
-- Đặt `discontinued = TRUE` cho sản phẩm không xuất hiện trong đơn hợp lệ nào 120 ngày gần nhất; đồng thời giảm giá 10% cho sản phẩm bán chậm (tổng số lượng < 20 trong 120 ngày). Dùng `UPDATE ... FROM (subquery)` và `RETURNING`.
-- > **Gợi ý:** `UPDATE products p SET ... FROM (SELECT product_id, SUM(quantity) q ...) s WHERE s.product_id = p.id`. Sản phẩm không bán gì sẽ không có trong `s` → xử lý riêng bằng `NOT EXISTS`.




-- ### Bài 61 — Xoá bản ghi trùng (Medium)
-- Tạo `CREATE TEMP TABLE od_dup AS SELECT * FROM order_details UNION ALL SELECT * FROM order_details WHERE order_id % 10 = 0;` (bảng không có khoá chính). Xoá dòng trùng, giữ lại 1 dòng mỗi `(order_id, product_id)`. Làm 2 cách: `DELETE ... USING` với `ctid`, và `ROW_NUMBER()`.
-- > **Gợi ý:** `ctid` là vị trí vật lý của tuple — dùng làm định danh tạm khi bảng không có khoá. `DELETE FROM t a USING t b WHERE a.ctid < b.ctid AND a.order_id = b.order_id AND a.product_id = b.product_id`.




-- ### Bài 62 — EXPLAIN ANALYZE trước và sau khi có index (Medium)
-- Query: các đơn của `customer_id = 42` trong 90 ngày gần nhất, sắp xếp theo `order_date DESC`. Chạy `EXPLAIN (ANALYZE, BUFFERS)` → tạo index `orders(customer_id, order_date DESC)` → chạy lại. So sánh loại scan, số buffer đọc, thời gian. Thử thêm index chỉ trên `order_date` và giải thích vì sao planner không chọn nó.
-- > **Gợi ý:** Đọc: `Seq Scan` → `Index Scan`/`Bitmap Heap Scan`; `rows` ước lượng vs `actual rows`. Index nhiều cột: cột lọc bằng `=` đặt trước, cột lọc khoảng / sort đặt sau.




-- ### Bài 63 — Vì sao index không được dùng? (Hard)
-- Tạo `CREATE INDEX ON customers (email); CREATE INDEX ON orders (order_date);`. Với mỗi query sau, xem `EXPLAIN` và viết lại để dùng được index (hoặc tạo index phù hợp):
-- 1. `WHERE lower(email) = 'customer42@example.com'`
-- 2. `WHERE order_date::date = CURRENT_DATE - 1`
-- 3. `WHERE email LIKE '%42@example.com'`
-- 4. `WHERE EXTRACT(YEAR FROM order_date) = 2026`
-- 5. `WHERE status = 'paid'` (60% bảng) — có nên tạo index không?
-- > **Gợi ý:** Hàm/ép kiểu bọc lên cột làm điều kiện không *sargable*. Cách sửa: viết thành khoảng `order_date >= X AND order_date < X + 1 day`, *expression index* `ON customers (lower(email))`, `pg_trgm` + GIN cho `LIKE '%...'`. Index trên cột có độ chọn lọc thấp thường bị bỏ qua — Seq Scan rẻ hơn.




-- ### Bài 64 — Partial index & covering index (Hard)
-- (a) Đơn `pending` rất ít nhưng bị truy vấn liên tục: tạo **partial index** `ON orders (order_date) WHERE status = 'pending'` và so sánh kích thước với index thường (`pg_relation_size`).
-- (b) Tạo **covering index** `ON orders (customer_id) INCLUDE (order_date, status)` và viết query để đạt `Index Only Scan`. Vì sao có lúc vẫn phải đọc heap (`Heap Fetches`)?
-- > **Gợi ý:** Partial index chỉ được dùng khi `WHERE` của query suy ra được điều kiện của index. `Index Only Scan` cần visibility map được cập nhật → chạy `VACUUM orders` trước.




-- ### Bài 65 — Phân trang: OFFSET vs keyset (Medium)
-- Phân trang danh sách đơn theo `(order_date DESC, id DESC)`, 20 dòng/trang. Viết trang 1000 bằng `OFFSET` và bằng keyset (`WHERE (order_date, id) < (:last_date, :last_id)`). So sánh `EXPLAIN ANALYZE`.
-- > **Gợi ý:** `OFFSET 20000` vẫn phải đọc và bỏ 20 000 dòng. Keyset dùng row-value comparison + index `(order_date DESC, id DESC)` → mọi trang nhanh như nhau, nhưng không nhảy thẳng tới trang N được.




-- ### Bài 66 — Hàng đợi việc với FOR UPDATE SKIP LOCKED (Hard)
-- Tạo bảng `jobs(id SERIAL PRIMARY KEY, order_id BIGINT, status TEXT DEFAULT 'new', picked_at TIMESTAMPTZ)` chứa các đơn `pending`. Mở **2 phiên psql**, mỗi phiên chạy transaction lấy 5 job `new` và đánh dấu `processing`. Chứng minh 2 worker không lấy trùng job.
-- > **Gợi ý:** `WITH next AS (SELECT id FROM jobs WHERE status = 'new' ORDER BY id LIMIT 5 FOR UPDATE SKIP LOCKED) UPDATE jobs j SET status = 'processing', picked_at = NOW() FROM next WHERE j.id = next.id RETURNING j.*;`. Thử bỏ `SKIP LOCKED` để thấy phiên 2 bị block.
