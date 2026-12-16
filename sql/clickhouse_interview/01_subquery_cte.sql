USE shop;

-- =====================================================================
-- Chủ đề 1 — Subquery & CTE trong ClickHouse (bài 1–10)
-- =====================================================================

-- ### Bài 1 — WITH biểu thức vs WITH subquery (Easy)
-- Liệt kê các đơn (`FINAL`, trạng thái `paid`) có `total_amount` lớn hơn giá trị trung bình của các đơn `paid`. Viết 2 cách: (a) `WITH (SELECT avg(...) ...) AS avg_amt SELECT ...` (scalar), (b) `WITH paid AS (SELECT ...) SELECT ...` (CTE kiểu chuẩn SQL). Kết quả: `order_id, total_amount, avg_amt`.
-- > **Gợi ý:** ClickHouse có 2 dạng `WITH`: `WITH <biểu thức> AS <tên>` (đặt tên cho một biểu thức/hằng — kể cả scalar subquery) và `WITH <tên> AS (<subquery>)`. Scalar subquery được tính **một lần** rồi thay vào như hằng số.




-- ### Bài 2 — IN subquery (Medium)
-- Tìm user vừa có sự kiện `purchase` trong `events` (30 ngày gần nhất tính theo mốc `today`) vừa có ít nhất 1 đơn `refunded`. Đếm số user và liệt kê 20 user bất kỳ. Kết quả: `user_id`.
-- > **Gợi ý:** `WHERE user_id IN (SELECT user_id FROM shop.orders FINAL WHERE order_status = 'refunded')`. Vế phải của `IN` được dựng thành một **set trong RAM** — set càng nhỏ càng tốt; lọc sớm trong subquery. Có thể dùng `INTERSECT` để so sánh.




-- ### Bài 3 — Anti join: NOT IN vs LEFT ANTI JOIN vs LEFT JOIN (Medium)
-- Tìm user `is_active = 1` không có sự kiện nào trong 30 ngày gần nhất. Viết 3 cách: `NOT IN`, `LEFT ANTI JOIN`, và `LEFT JOIN ... WHERE e.user_id = 0`. Giải thích vì sao cách thứ 3 dùng `= 0` chứ không phải `IS NULL`. Kết quả: `count()`.
-- > **Gợi ý:** Mặc định `join_use_nulls = 0`: cột của bảng phải khi không khớp được điền **giá trị mặc định của kiểu** (0, '', 1970-01-01) thay vì `NULL`. Bật `SETTINGS join_use_nulls = 1` để có hành vi giống chuẩn SQL (cột thành `Nullable`). Bẫy: nếu khoá thật sự có giá trị 0 thì cách `= 0` sai.




-- ### Bài 4 — Scalar subquery tính tỷ trọng (Easy)
-- Tính doanh thu (events purchase) theo `country` và % đóng góp trên tổng, dùng scalar subquery cho mẫu số (không dùng window). Kết quả: `country, revenue, share_pct`.
-- > **Gợi ý:** `WITH (SELECT sum(price * quantity) FROM shop.events WHERE event_type = 'purchase') AS total`. So sánh với cách `sum(revenue) OVER ()` ở chủ đề 2 — cách nào quét bảng ít lần hơn?




-- ### Bài 5 — Correlated subquery và cách viết lại (Medium)
-- Viết theo kiểu Postgres: "sản phẩm có `list_price` lớn hơn giá trung bình của **chính category đó**" bằng correlated subquery. Chạy thử — ClickHouse bản cũ báo lỗi, bản mới chỉ hỗ trợ thử nghiệm. Viết lại bằng (a) JOIN với subquery tổng hợp, (b) window function `avg(...) OVER (PARTITION BY category)`. Kết quả: `product_id, category, list_price, category_avg`.
-- > **Gợi ý:** Trong ClickHouse, cách nghĩ chuẩn là **tổng hợp trước rồi JOIN**, hoặc dùng window — không dựa vào correlated subquery.




-- ### Bài 6 — CTE được tham chiếu 2 lần có bị tính 2 lần? (Hard)
-- Viết CTE `daily AS (SELECT event_date, sum(price*quantity) AS rev FROM shop.events WHERE event_type='purchase' GROUP BY event_date)` và query chính tham chiếu `daily` **2 lần** (vd JOIN `daily` với chính nó để lấy doanh thu ngày hôm trước). Kiểm tra `read_rows` trong `system.query_log`. Viết lại chỉ quét bảng 1 lần.
-- > **Gợi ý:** CTE dạng `WITH name AS (subquery)` của ClickHouse mặc định được **inline** — mỗi lần tham chiếu là một lần chạy lại subquery (khác Postgres materialize CTE dùng nhiều lần). Viết lại bằng `lagInFrame` hoặc tính 1 lần vào bảng tạm (`CREATE TEMPORARY TABLE ... AS SELECT` / engine `Memory`).




-- ### Bài 7 — Subquery nhiều tầng (Medium)
-- Tìm top 100 user theo doanh thu (events purchase) → trong số đó, thiết bị (`device`) mà mỗi user dùng nhiều nhất (theo số sự kiện) → đếm phân bố thiết bị chính của nhóm top 100. Kết quả: `main_device, users`.
-- > **Gợi ý:** Tầng 1: top user (`ORDER BY ... LIMIT 100`). Tầng 2: `user_id IN (tầng 1)`, `GROUP BY user_id, device`, rồi lấy device nhiều nhất mỗi user bằng `argMax(device, cnt)` hoặc `topK(1)(device)`. Tầng 3: đếm.




-- ### Bài 8 — LEFT SEMI JOIN vs IN (Medium)
-- Tính tổng doanh thu `orders` (FINAL, paid/shipped) của những user `plan = 'pro'`. Viết bằng `IN` và bằng `LEFT SEMI JOIN`, so sánh `memory_usage`. Kết quả: `revenue`.
-- > **Gợi ý:** `SEMI JOIN` chỉ kiểm tra tồn tại, không nhân bản dòng (giống `EXISTS`). So với `IN`, JOIN dựng hash table từ bảng phải có kèm cột, nên thường tốn bộ nhớ hơn set của `IN`.




-- ### Bài 9 — Đối chiếu tổng đơn với chi tiết đơn (Medium)
-- So sánh `orders.total_amount` với tổng `unit_price * quantity` từ `order_items` cho từng đơn. Đếm số đơn lệch > 10%, đơn không có chi tiết, và chi tiết không có đơn tương ứng. Kết quả: `check_name, cnt`.
-- > **Gợi ý:** Tổng hợp `order_items` về mức `order_id` trong subquery trước, rồi `FULL OUTER JOIN` với `orders FINAL`. Đây là dạng *data reconciliation* hay gặp trong phỏng vấn Data Engineer (dữ liệu mẫu sinh ngẫu nhiên nên lệch nhiều là bình thường).




-- ### Bài 10 — Recursive CTE trong ClickHouse (Hard)
-- Tạo bảng cây danh mục:
-- ```sql
-- CREATE TABLE shop.category_tree (id UInt32, parent_id UInt32, name String) ENGINE = MergeTree ORDER BY id;
-- INSERT INTO shop.category_tree VALUES
--  (1,0,'all'),(2,1,'electronics'),(3,1,'lifestyle'),(4,2,'phones'),(5,2,'laptops'),
--  (6,3,'fashion'),(7,3,'home'),(8,3,'sports'),(9,4,'android'),(10,4,'iphone');
-- ```
-- Dùng `WITH RECURSIVE` in ra toàn bộ cây kèm `level` và `path` (`all > electronics > phones`). Kết quả: `id, name, level, path`.
-- > **Gợi ý:** Cần ClickHouse ≥ 24.4 (analyzer mới). Cú pháp giống Postgres: anchor `WHERE parent_id = 0` `UNION ALL` phần đệ quy join `category_tree`. Bản cũ hơn: mô phỏng bằng nhiều lần self join với số cấp cố định.
