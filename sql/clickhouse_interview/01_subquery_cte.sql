USE shop;

-- =====================================================================
-- Chủ đề 1 — Subquery & CTE trong ClickHouse (bài 1–10)
-- =====================================================================

-- ### Bài 1 — WITH biểu thức vs WITH subquery (Easy)
-- Liệt kê các đơn (`FINAL`, trạng thái `paid`) có `total_amount` lớn hơn giá trị trung bình của các đơn `paid`. Viết 2 cách: (a) `WITH (SELECT avg(...) ...) AS avg_amt SELECT ...` (scalar), (b) `WITH paid AS (SELECT ...) SELECT ...` (CTE kiểu chuẩn SQL). Kết quả: `order_id, total_amount, avg_amt`.
-- > **Gợi ý:** ClickHouse có 2 dạng `WITH`: `WITH <biểu thức> AS <tên>` (đặt tên cho một biểu thức/hằng — kể cả scalar subquery) và `WITH <tên> AS (<subquery>)`. Scalar subquery được tính **một lần** rồi thay vào như hằng số.

--cách 1

WITH(SELECT avg(total_amount) FROM shop.orders WHERE order_status='paid') AS                                     avg_amt     
SELECT order_status, order_id, avg_amt, total_amount
FROM shop.orders FINAL
WHERE  order_status='paid' AND total_amount > avg_amt;

-- cách 2
WITH paid AS(
    SELECT avg(total_amount) AS avg_amt FROM shop.orders WHERE order_status='paid'
)
SELECT o.order_status, o.order_id, paid.avg_amt, o.total_amount
FROM shop.orders AS o FINAL
CROSS JOIN paid
WHERE  o.order_status='paid' AND o.total_amount > paid.avg_amt;


-- ### Bài 2 — IN subquery (Medium)
-- Tìm user vừa có sự kiện `purchase` trong `events` (30 ngày gần nhất tính theo mốc `today`) vừa có ít nhất 1 đơn `refunded`. Đếm số user và liệt kê 20 user bất kỳ. Kết quả: `user_id`.
-- > **Gợi ý:** `WHERE user_id IN (SELECT user_id FROM shop.orders FINAL WHERE order_status = 'refunded')`. Vế phải của `IN` được dựng thành một **set trong RAM** — set càng nhỏ càng tốt; lọc sớm trong subquery. Có thể dùng `INTERSECT` để so sánh.

SELECT DISTINCT user_id
FROM shop.events
WHERE user_id IN (SELECT user_id FROM shop.orders FINAL WHERE order_status='refunded') 
AND event_type='purchase'
AND event_time >= today() - INTERVAL 30 DAY
LIMIT 20;


-- ### Bài 3 — Anti join: NOT IN vs LEFT ANTI JOIN vs LEFT JOIN (Medium)
-- Tìm user `is_active = 1` không có sự kiện nào trong 30 ngày gần nhất. Viết 3 cách: `NOT IN`, `LEFT ANTI JOIN`, và `LEFT JOIN ... WHERE e.user_id = 0`. Giải thích vì sao cách thứ 3 dùng `= 0` chứ không phải `IS NULL`. Kết quả: `count()`.
-- > **Gợi ý:** Mặc định `join_use_nulls = 0`: cột của bảng phải khi không khớp được điền **giá trị mặc định của kiểu** (0, '', 1970-01-01) thay vì `NULL`. Bật `SETTINGS join_use_nulls = 1` để có hành vi giống chuẩn SQL (cột thành `Nullable`). Bẫy: nếu khoá thật sự có giá trị 0 thì cách `= 0` sai.

-- cách 1: NOT IN
WITH (SELECT max(event_date) FROM shop.events) AS today
SELECT count() AS inactive_user
FROM shop.users
WHERE is_active = 1
AND user_id NOT IN (
  SELECT user_id
  FROM shop.events
  WHERE event_date > today - INTERVAL 30 DAY
);
             
-- cách 2: LEFT ANTI JOIN
WITH (SELECT max(event_date) FROM shop.events) AS today
SELECT count() AS inactive_users
FROM shop.users AS u
LEFT ANTI JOIN (
    SELECT DISTINCT user_id
    FROM shop.events
    WHERE event_date > today - INTERVAL 30 DAY
) AS e ON e.user_id = u.user_id
WHERE u.is_active = 1;


-- ### Bài 4 — Scalar subquery tính tỷ trọng (Easy)
-- Tính doanh thu (events purchase) theo `country` và % đóng góp trên tổng, dùng scalar subquery cho mẫu số (không dùng window). Kết quả: `country, revenue, share_pct`.
-- > **Gợi ý:** `WITH (SELECT sum(price * quantity) FROM shop.events WHERE event_type = 'purchase') AS total`. So sánh với cách `sum(revenue) OVER ()` ở chủ đề 2 — cách nào quét bảng ít lần hơn?

WITH (
    SELECT sum(price * quantity)
    FROM shop.events
    WHERE event_type = 'purchase'
) AS total                                        
SELECT country,
       sum(price * quantity) AS revenue,
       round(toFloat64(revenue) / toFloat64(total) * 100, 2)  AS share_pct
FROM shop.events
WHERE event_type = 'purchase'
GROUP BY country
ORDER BY revenue DESC
SETTINGS log_comment = 'b4_scalar';


-- ### Bài 5 — Correlated subquery và cách viết lại (Medium)
-- Viết theo kiểu Postgres: "sản phẩm có `list_price` lớn hơn giá trung bình của **chính category đó**" bằng correlated subquery. Chạy thử — ClickHouse bản cũ báo lỗi, bản mới chỉ hỗ trợ thử nghiệm. Viết lại bằng (a) JOIN với subquery tổng hợp, (b) window function `avg(...) OVER (PARTITION BY category)`. Kết quả: `product_id, category, list_price, category_avg`.
-- > **Gợi ý:** Trong ClickHouse, cách nghĩ chuẩn là **tổng hợp trước rồi JOIN**, hoặc dùng window — không dựa vào correlated subquery.

WITH (
    SELECT mapFromArrays(groupArray(toString(category)), groupArray(avg_price))
    FROM (
        SELECT category, avg(list_price) AS avg_price
        FROM shop.products
        GROUP BY category
    )
) AS cat_avg_map                                   -- Map(String, Float64), tính 1 lần
SELECT product_id,
       category,
       list_price,
       round(cat_avg_map[toString(category)], 2) AS category_avg
FROM shop.products
WHERE toFloat64(list_price) > cat_avg_map[toString(category)]
ORDER BY category, list_price DESC;


-- ### Bài 6 — CTE được tham chiếu 2 lần có bị tính 2 lần? (Hard)
-- Viết CTE `daily AS (SELECT event_date, sum(price*quantity) AS rev FROM shop.events WHERE event_type='purchase' GROUP BY event_date)` và query chính tham chiếu `daily` **2 lần** (vd JOIN `daily` với chính nó để lấy doanh thu ngày hôm trước). Kiểm tra `read_rows` trong `system.query_log`. Viết lại chỉ quét bảng 1 lần.
-- > **Gợi ý:** CTE dạng `WITH name AS (subquery)` của ClickHouse mặc định được **inline** — mỗi lần tham chiếu là một lần chạy lại subquery (khác Postgres materialize CTE dùng nhiều lần). Viết lại bằng `lagInFrame` hoặc tính 1 lần vào bảng tạm (`CREATE TEMPORARY TABLE ... AS SELECT` / engine `Memory`).




-- ### Bài 7 — Subquery nhiều tầng (Medium)
-- Tìm top 100 user theo doanh thu (events purchase) → trong số đó, thiết bị (`device`) mà mỗi user dùng nhiều nhất (theo số sự kiện) → đếm phân bố thiết bị chính của nhóm top 100. Kết quả: `main_device, users`.
-- > **Gợi ý:** Tầng 1: top user (`ORDER BY ... LIMIT 100`). Tầng 2: `user_id IN (tầng 1)`, `GROUP BY user_id, device`, rồi lấy device nhiều nhất mỗi user bằng `argMax(device, cnt)` hoặc `topK(1)(device)`. Tầng 3: đếm.




-- ### Bài 8 — LEFT SEMI JOIN vs IN (Medium)
-- Tính tổng doanh thu `orders` (FINAL, paid/shipped) của những user `plan = 'pro'`. Viết bằng `IN` và bằng `LEFT SEMI JOIN`, so sánh `memory_usage`. Kết quả: `revenue`.
-- > **Gợi ý:** `SEMI JOIN` chỉ kiểm tra tồn tại, không nhân bản dòng (giống `EXISTS`). So với `IN`, JOIN dựng hash table từ bảng phải có kèm cột, nên thường tốn bộ nhớ hơn set của `IN`.

--cách 1: IN
SELECT sum(total_amount) AS revenue
FROM shop.orders FINAL
WHERE order_status IN ('paid', 'shipped')
  AND user_id IN (SELECT user_id FROM shop.users WHERE plan = 'pro')
SETTINGS log_comment = 'b8_in';

--cách 2: LEFT SEMI JOIN 

SELECT sum(o.total_amount) AS revenue
FROM (
    SELECT user_id, total_amount
    FROM shop.orders FINAL
    WHERE order_status IN ('paid', 'shipped')        -- lọc TRƯỚC khi JOIN
) AS o
LEFT SEMI JOIN (
    SELECT user_id FROM shop.users WHERE plan = 'pro'
) AS u ON u.user_id = o.user_id
SETTINGS log_comment = 'b8_semi';

-- ### Bài 9 — Đối chiếu tổng đơn với chi tiết đơn (Medium)
-- So sánh `orders.total_amount` với tổng `unit_price * quantity` từ `order_items` cho từng đơn. Đếm số đơn lệch > 10%, đơn không có chi tiết, và chi tiết không có đơn tương ứng. Kết quả: `check_name, cnt`.
-- > **Gợi ý:** Tổng hợp `order_items` về mức `order_id` trong subquery trước, rồi `FULL OUTER JOIN` với `orders FINAL`. Đây là dạng *data reconciliation* hay gặp trong phỏng vấn Data Engineer (dữ liệu mẫu sinh ngẫu nhiên nên lệch nhiều là bình thường).

SELECT c.1 AS check_name, c.2 AS cnt
FROM (
    SELECT
        count() AS total_order_ids,
        countIf(has_o AND has_i AND abs(o_total - i_total) > 0.1 * i_total) AS mismatch_gt_10pct,
        countIf(has_o AND NOT has_i) AS orders_without_items,
        countIf(NOT has_o AND has_i) AS items_without_order
    FROM (
        SELECT order_id,
               sum(oa) AS o_total,          
               sum(ia) AS i_total,
               max(in_o) AS has_o,           
               max(in_i) AS has_i            
        FROM (
            SELECT order_id,
                   toFloat64(total_amount) AS oa, toFloat64(0) AS ia,
                   toUInt8(1) AS in_o, toUInt8(0) AS in_i
            FROM shop.orders FINAL
            UNION ALL
            SELECT order_id,
                   toFloat64(0), toFloat64(unit_price * quantity),
                   toUInt8(0), toUInt8(1)
            FROM shop.order_items
        )
        GROUP BY order_id
    )
)
ARRAY JOIN [
    ('total_order_ids', total_order_ids),
    ('mismatch_gt_10pct', mismatch_gt_10pct),
    ('orders_without_items', orders_without_items),
    ('items_without_order', items_without_order)
] AS c;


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
