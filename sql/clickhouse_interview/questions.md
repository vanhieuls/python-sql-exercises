# 55 Bài Tập ClickHouse — Luyện Phỏng Vấn

> Bộ bài tiếp nối `sql/clickhouse_100_exercises/`, dùng lại database `shop` (chạy `../clickhouse_100_exercises/00_schema_and_seed_data.sql` nếu chưa có). Mỗi bài gồm **Đề bài**, **Độ khó** (Easy / Medium / Hard) và **Gợi ý**. Lý thuyết phỏng vấn nằm ở `theory.md`.
>
> Bộ này tập trung vào những gì bộ 100 bài chưa đào sâu: **subquery & CTE kiểu ClickHouse**, **window function và các bẫy frame**, **JOIN và cách ClickHouse thực thi JOIN**, **thiết kế bảng / đọc kế hoạch truy vấn / đo hiệu năng**, và **các bài phỏng vấn kinh điển viết bằng ClickHouse**.
>
> Quy ước:
> - Dữ liệu mẫu được sinh lùi từ `now()` lúc seed. Để đề "N ngày gần nhất" luôn có dữ liệu, dùng mốc `WITH (SELECT max(event_date) FROM shop.events) AS today` (hoặc `max(created_at)` của `orders`) thay cho `today()`.
> - Bảng `orders` là `ReplacingMergeTree(updated_at)` — khi đề nói "trạng thái hiện tại" hãy dùng `FINAL` hoặc `argMax`.
> - Doanh thu từ `events` = `sum(price * quantity)` với `event_type = 'purchase'`; doanh thu từ `orders` = `sum(total_amount)` với `order_status IN ('paid','shipped')`.
> - Các bài đo hiệu năng: sau khi chạy query, `SYSTEM FLUSH LOGS` rồi xem `system.query_log` (cột `read_rows`, `read_bytes`, `memory_usage`, `query_duration_ms`).

---

## Schema (tóm tắt)

```sql
shop.events      (event_id, user_id, session_id, event_type, product_id, category, country, device,
                  price, quantity, event_time, event_date)      -- MergeTree, PARTITION BY toYYYYMM(event_date),
                                                                 -- ORDER BY (event_type, event_time, user_id)
shop.orders      (order_id, user_id, order_status, total_amount, discount, country, created_at, updated_at)
                                                                 -- ReplacingMergeTree(updated_at) ORDER BY order_id
shop.order_items (order_id, product_id, unit_price, quantity)   -- ORDER BY (order_id, product_id)
shop.products    (product_id, name, category, brand, cost, list_price, created_at)
shop.users       (user_id, signup_date, country, plan, is_active)
shop.access_logs (ts, ip, method, path, status_code, bytes_sent, response_ms, user_agent)
                                                                 -- PARTITION BY toDate(ts) ORDER BY ts
shop.price_history (product_id, price, valid_from)
```

---

## Chủ đề 1 — Subquery & CTE trong ClickHouse (bài 1–10)

### Bài 1 — WITH biểu thức vs WITH subquery (Easy)
Liệt kê các đơn (`FINAL`, trạng thái `paid`) có `total_amount` lớn hơn giá trị trung bình của các đơn `paid`. Viết 2 cách: (a) `WITH (SELECT avg(...) ...) AS avg_amt SELECT ...` (scalar), (b) `WITH paid AS (SELECT ...) SELECT ...` (CTE kiểu chuẩn SQL). Kết quả: `order_id, total_amount, avg_amt`.
> **Gợi ý:** ClickHouse có 2 dạng `WITH`: `WITH <biểu thức> AS <tên>` (đặt tên cho một biểu thức/hằng — kể cả scalar subquery) và `WITH <tên> AS (<subquery>)`. Scalar subquery được tính **một lần** rồi thay vào như hằng số.

    ### Bài 2 — IN subquery (Medium)
    Tìm user vừa có sự kiện `purchase` trong `events` (30 ngày gần nhất tính theo mốc `today`) vừa có ít nhất 1 đơn `refunded`. Đếm số user và liệt kê 20 user bất kỳ. Kết quả: `user_id`.
> **Gợi ý:** `WHERE user_id IN (SELECT user_id FROM shop.orders FINAL WHERE order_status = 'refunded')`. Vế phải của `IN` được dựng thành một **set trong RAM** — set càng nhỏ càng tốt; lọc sớm trong subquery. Có thể dùng `INTERSECT` để so sánh.

### Bài 3 — Anti join: NOT IN vs LEFT ANTI JOIN vs LEFT JOIN (Medium)
Tìm user `is_active = 1` không có sự kiện nào trong 30 ngày gần nhất. Viết 3 cách: `NOT IN`, `LEFT ANTI JOIN`, và `LEFT JOIN ... WHERE e.user_id = 0`. Giải thích vì sao cách thứ 3 dùng `= 0` chứ không phải `IS NULL`. Kết quả: `count()`.
> **Gợi ý:** Mặc định `join_use_nulls = 0`: cột của bảng phải khi không khớp được điền **giá trị mặc định của kiểu** (0, '', 1970-01-01) thay vì `NULL`. Bật `SETTINGS join_use_nulls = 1` để có hành vi giống chuẩn SQL (cột thành `Nullable`). Bẫy: nếu khoá thật sự có giá trị 0 thì cách `= 0` sai.

### Bài 4 — Scalar subquery tính tỷ trọng (Easy)
Tính doanh thu (events purchase) theo `country` và % đóng góp trên tổng, dùng scalar subquery cho mẫu số (không dùng window). Kết quả: `country, revenue, share_pct`.
> **Gợi ý:** `WITH (SELECT sum(price * quantity) FROM shop.events WHERE event_type = 'purchase') AS total`. So sánh với cách `sum(revenue) OVER ()` ở chủ đề 2 — cách nào quét bảng ít lần hơn?

### Bài 5 — Correlated subquery và cách viết lại (Medium)
Viết theo kiểu Postgres: "sản phẩm có `list_price` lớn hơn giá trung bình của **chính category đó**" bằng correlated subquery. Chạy thử — ClickHouse bản cũ báo lỗi, bản mới chỉ hỗ trợ thử nghiệm. Viết lại bằng (a) JOIN với subquery tổng hợp, (b) window function `avg(...) OVER (PARTITION BY category)`. Kết quả: `product_id, category, list_price, category_avg`.
> **Gợi ý:** Trong ClickHouse, cách nghĩ chuẩn là **tổng hợp trước rồi JOIN**, hoặc dùng window — không dựa vào correlated subquery.


### Bài 6 — CTE được tham chiếu 2 lần có bị tính 2 lần? (Hard)
Viết CTE `daily AS (SELECT event_date, sum(price*quantity) AS rev FROM shop.events WHERE event_type='purchase' GROUP BY event_date)` và query chính tham chiếu `daily` **2 lần** (vd JOIN `daily` với chính nó để lấy doanh thu ngày hôm trước). Kiểm tra `read_rows` trong `system.query_log`. Viết lại chỉ quét bảng 1 lần.
> **Gợi ý:** CTE dạng `WITH name AS (subquery)` của ClickHouse mặc định được **inline** — mỗi lần tham chiếu là một lần chạy lại subquery (khác Postgres materialize CTE dùng nhiều lần). Viết lại bằng `lagInFrame` hoặc tính 1 lần vào bảng tạm (`CREATE TEMPORARY TABLE ... AS SELECT` / engine `Memory`).

### Bài 7 — Subquery nhiều tầng (Medium)
Tìm top 100 user theo doanh thu (events purchase) → trong số đó, thiết bị (`device`) mà mỗi user dùng nhiều nhất (theo số sự kiện) → đếm phân bố thiết bị chính của nhóm top 100. Kết quả: `main_device, users`.
> **Gợi ý:** Tầng 1: top user (`ORDER BY ... LIMIT 100`). Tầng 2: `user_id IN (tầng 1)`, `GROUP BY user_id, device`, rồi lấy device nhiều nhất mỗi user bằng `argMax(device, cnt)` hoặc `topK(1)(device)`. Tầng 3: đếm.

### Bài 8 — LEFT SEMI JOIN vs IN (Medium)
Tính tổng doanh thu `orders` (FINAL, paid/shipped) của những user `plan = 'pro'`. Viết bằng `IN` và bằng `LEFT SEMI JOIN`, so sánh `memory_usage`. Kết quả: `revenue`.
> **Gợi ý:** `SEMI JOIN` chỉ kiểm tra tồn tại, không nhân bản dòng (giống `EXISTS`). So với `IN`, JOIN dựng hash table từ bảng phải có kèm cột, nên thường tốn bộ nhớ hơn set của `IN`.

### Bài 9 — Đối chiếu tổng đơn với chi tiết đơn (Medium)
So sánh `orders.total_amount` với tổng `unit_price * quantity` từ `order_items` cho từng đơn. Đếm số đơn lệch > 10%, đơn không có chi tiết, và chi tiết không có đơn tương ứng. Kết quả: `check_name, cnt`.
> **Gợi ý:** Tổng hợp `order_items` về mức `order_id` trong subquery trước, rồi `FULL OUTER JOIN` với `orders FINAL`. Đây là dạng *data reconciliation* hay gặp trong phỏng vấn Data Engineer (dữ liệu mẫu sinh ngẫu nhiên nên lệch nhiều là bình thường).

### Bài 10 — Recursive CTE trong ClickHouse (Hard)
Tạo bảng cây danh mục:
```sql
CREATE TABLE shop.category_tree (id UInt32, parent_id UInt32, name String) ENGINE = MergeTree ORDER BY id;
INSERT INTO shop.category_tree VALUES
 (1,0,'all'),(2,1,'electronics'),(3,1,'lifestyle'),(4,2,'phones'),(5,2,'laptops'),
 (6,3,'fashion'),(7,3,'home'),(8,3,'sports'),(9,4,'android'),(10,4,'iphone');
```
Dùng `WITH RECURSIVE` in ra toàn bộ cây kèm `level` và `path` (`all > electronics > phones`). Kết quả: `id, name, level, path`.
> **Gợi ý:** Cần ClickHouse ≥ 24.4 (analyzer mới). Cú pháp giống Postgres: anchor `WHERE parent_id = 0` `UNION ALL` phần đệ quy join `category_tree`. Bản cũ hơn: mô phỏng bằng nhiều lần self join với số cấp cố định.

---

## Chủ đề 2 — Window Functions nâng cao (bài 11–22)

### Bài 11 — lagInFrame / leadInFrame và frame mặc định (Medium)
Với 1 000 user đầu tiên, tính cho mỗi đơn (orders FINAL): thời gian (giờ) từ đơn **trước** và tới đơn **kế tiếp** của cùng user. Viết bản "ngây thơ" `leadInFrame(created_at) OVER (PARTITION BY user_id ORDER BY created_at)` → giải thích vì sao luôn ra giá trị mặc định (1970-01-01), rồi sửa. Kết quả: `user_id, order_id, created_at, hours_since_prev, hours_to_next`.
> **Gợi ý:** `lagInFrame`/`leadInFrame` **tôn trọng frame**. Frame mặc định khi có `ORDER BY` là `RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW` → không có dòng phía sau. Sửa: `ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING` (hoặc `ROWS BETWEEN CURRENT ROW AND 1 FOLLOWING`). Giá trị không tồn tại trả default của kiểu → dùng tham số thứ 3 hoặc kiểm tra `row_number()`.

### Bài 12 — Doanh thu tháng và MoM (Easy)
Doanh thu theo tháng từ `orders FINAL` (paid/shipped), doanh thu tháng trước và % tăng trưởng. Tháng đầu tiên phải là `NULL` chứ không phải 0. Kết quả: `month, revenue, prev_revenue, mom_pct`.
> **Gợi ý:** `lagInFrame(toNullable(revenue)) OVER (ORDER BY month ROWS BETWEEN 1 PRECEDING AND CURRENT ROW)` — bọc `toNullable` để dòng đầu ra `NULL` thay vì 0. Chia: `revenue / nullIf(prev, 0)`.

### Bài 13 — Top 3 quốc gia mỗi tháng: window vs LIMIT BY (Medium)
Với mỗi tháng, lấy 3 quốc gia doanh thu cao nhất (events purchase). Viết bằng `row_number() OVER (...)` và bằng `ORDER BY month, revenue DESC LIMIT 3 BY month`. Kết quả: `month, country, revenue, rnk`.
> **Gợi ý:** `LIMIT n BY cols` là cú pháp riêng của ClickHouse, gọn và thường nhanh hơn window cho top-N mỗi nhóm. Muốn cột `rnk` thì vẫn cần window.

### Bài 14 — Running total reset theo tháng (Medium)
Doanh thu theo ngày (events purchase) và doanh thu lũy kế từ đầu tháng (MTD), kèm % MTD so với tổng cả tháng. Kết quả: `event_date, revenue, mtd_revenue, mtd_pct_of_month`.
> **Gợi ý:** `sum(revenue) OVER (PARTITION BY toStartOfMonth(event_date) ORDER BY event_date)` và `sum(revenue) OVER (PARTITION BY toStartOfMonth(event_date))` (không `ORDER BY` → cả partition).

### Bài 15 — Moving average 7 ngày: ROWS vs RANGE (Hard)
Tính MA7 doanh thu theo ngày bằng `ROWS BETWEEN 6 PRECEDING AND CURRENT ROW` và `RANGE BETWEEN 6 PRECEDING AND CURRENT ROW` (ORDER BY cột `Date`). Lọc bỏ các ngày Chủ nhật **trước khi** tính để thấy khác biệt. Kết quả: `event_date, revenue, ma7_rows, ma7_range`.
> **Gợi ý:** `RANGE` với offset số trên cột `Date` tính theo **giá trị ngày** (6 ngày lịch), `ROWS` tính theo **số dòng**. Cách khác: dựng đủ ngày bằng `ORDER BY event_date WITH FILL` rồi dùng `ROWS`.

### Bài 16 — So với cùng ngày tuần trước (Medium)
Doanh thu theo ngày và % thay đổi so với **cùng thứ của tuần trước** (D-7). Kết quả: `event_date, revenue, revenue_d7, wow_pct`.
> **Gợi ý:** `lagInFrame(revenue, 7) OVER (ORDER BY event_date ROWS BETWEEN 7 PRECEDING AND CURRENT ROW)` — chỉ đúng khi không thiếu ngày. An toàn hơn: self join `ON a.event_date = b.event_date + 7`, hoặc `any(revenue) OVER (ORDER BY event_date RANGE BETWEEN 7 PRECEDING AND 7 PRECEDING)`.

### Bài 17 — Gaps & islands: chuỗi ngày hoạt động liên tiếp (Hard)
Với mỗi user có `purchase`, tìm chuỗi ngày mua hàng liên tiếp dài nhất. Liệt kê top 20 user có chuỗi dài nhất. Kết quả: `user_id, streak_start, streak_end, streak_days`.
> **Gợi ý:** Lấy `DISTINCT user_id, event_date` → `event_date - row_number() OVER (PARTITION BY user_id ORDER BY event_date)` làm khoá nhóm → `GROUP BY user_id, grp` → `argMax`/`LIMIT 1 BY user_id`. Cách thuần ClickHouse: `groupArray` + `arrayDifference` + `arraySplit`.

### Bài 18 — Khách mới vs khách quay lại theo tháng (Medium)
Đánh dấu mỗi đơn (orders FINAL, paid/shipped) là `new` nếu là đơn đầu tiên của user, ngược lại `returning`. Tính doanh thu và số đơn mỗi loại theo tháng, cùng % doanh thu từ khách quay lại. Kết quả: `month, new_orders, returning_orders, returning_revenue_pct`.
> **Gợi ý:** `row_number() OVER (PARTITION BY user_id ORDER BY created_at) = 1`. Cách không dùng window: tính `min(created_at)` mỗi user rồi JOIN.

### Bài 19 — ntile và percent_rank cho chi tiêu (Medium)
Chia user (có đơn paid/shipped) thành 10 nhóm (decile) theo tổng chi tiêu; mỗi nhóm cho biết số user, chi tiêu min/max và % doanh thu. Thêm `percent_rank()` cho từng user. Kết quả: `decile, users, min_spent, max_spent, revenue_share_pct`.
> **Gợi ý:** `ntile(10) OVER (ORDER BY spent DESC)`; `percent_rank()` có từ các bản 23.x. % doanh thu: `sum(spent) / sum(sum(spent)) OVER ()` sau `GROUP BY decile`.

### Bài 20 — Khoảng cách tới đơn kế tiếp & dự báo rời bỏ (Medium)
Với mỗi user có ≥ 3 đơn, tính trung bình số ngày giữa các đơn. Đánh dấu `at_risk` nếu số ngày từ đơn cuối tới mốc `today` lớn hơn 2 lần khoảng cách trung bình. Kết quả: `user_id, orders, avg_gap_days, days_since_last, at_risk`.
> **Gợi ý:** Có thể không cần window: `(max(created_at) - min(created_at)) / (count() - 1)` chính là khoảng cách trung bình. Đây là mẹo hay khi phỏng vấn — so sánh với cách dùng `lagInFrame`.

### Bài 21 — first_value / nth_value trong phiên (Medium)
Với mỗi `session_id` (lấy 1 ngày dữ liệu), lấy `product_id` xem đầu tiên, `product_id` của sự kiện thứ 2, và `product_id` mua đầu tiên (nếu có). Kết quả: `session_id, first_viewed, second_event_product, first_purchased`.
> **Gợi ý:** `first_value(product_id) OVER w`, `nth_value(product_id, 2) OVER w` với frame `ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING`. "Mua đầu tiên": `argMinIf(product_id, event_time, event_type = 'purchase')` ở mức `GROUP BY session_id` — gọn hơn window.

### Bài 22 — Window trên kết quả GROUP BY (Medium)
Theo từng tháng, doanh thu từng `country` (events purchase), % đóng góp của country trong tháng đó và hạng của country trong tháng. Kết quả: `month, country, revenue, share_in_month_pct, rank_in_month`.
> **Gợi ý:** Window chạy **sau** `GROUP BY`: `sum(sum(price*quantity)) OVER (PARTITION BY month)` và `rank() OVER (PARTITION BY month ORDER BY sum(price*quantity) DESC)` trong cùng một `SELECT`.

---

## Chủ đề 3 — JOIN & cách ClickHouse thực thi JOIN (bài 23–30)

### Bài 23 — Bảng nhỏ đặt bên phải (Medium)
Tính doanh thu `order_items` theo `brand`. Viết 2 phiên bản: `products` ở bên phải JOIN và `order_items` ở bên phải JOIN (đảo vị trí). So sánh `memory_usage` và `query_duration_ms` trong `system.query_log`. Kết quả: `brand, revenue`.
> **Gợi ý:** Thuật toán mặc định (`hash`) nạp **toàn bộ bảng bên phải** vào hash table trong RAM, bảng trái được stream qua. Quy tắc: bảng nhỏ bên phải (bản mới có thể tự hoán đổi khi đủ thống kê, nhưng đừng dựa vào điều đó). Thử thêm `SETTINGS join_algorithm = 'partial_merge'` / `'grace_hash'` khi bảng phải lớn.

### Bài 24 — join_use_nulls và LEFT JOIN (Medium)
`LEFT JOIN` `users` với doanh thu từ `orders` (tổng hợp theo user). Đếm user không có đơn bằng 2 cách: mặc định và với `SETTINGS join_use_nulls = 1`. Tính `avg(revenue)` trên toàn bộ user ở cả 2 chế độ — vì sao kết quả khác nhau? Kết quả: `users_without_orders, avg_revenue`.
> **Gợi ý:** Mặc định, user không có đơn có `revenue = 0` (không phải NULL) → kéo trung bình xuống. Với `join_use_nulls = 1`, `avg` bỏ qua NULL. Câu hỏi đúng là: nghiệp vụ muốn trung bình trên *mọi user* hay *user có đơn*?

### Bài 25 — ANY JOIN vs ALL JOIN (Medium)
Join `orders FINAL` (1 000 đơn đầu tiên) với `order_items`: đếm số dòng kết quả với `ALL INNER JOIN` và `ANY INNER JOIN`. Giải thích. Khi nào `ANY` hữu ích? Kết quả: `all_rows, any_rows`.
> **Gợi ý:** `ANY` chỉ lấy **một** dòng khớp bất kỳ ở bên phải cho mỗi khoá → không nhân bản dòng, nhanh hơn, nhưng không xác định dòng nào. Hữu ích khi bảng phải chắc chắn duy nhất theo khoá (bảng dimension) hoặc chỉ cần "có khớp".

### Bài 26 — JOIN vs IN vs dictGet (Hard)
Tạo dictionary từ `products`:
```sql
CREATE DICTIONARY shop.products_dict
(product_id UInt64, category String, brand String, cost Decimal(18,2))
PRIMARY KEY product_id
SOURCE(CLICKHOUSE(DB 'shop' TABLE 'products'))
LAYOUT(FLAT())
LIFETIME(MIN 300 MAX 600);
```
Tính lợi nhuận gộp theo `brand` trên `events` purchase bằng 3 cách: JOIN `products`, `dictGet`, và (cho phần lọc) `product_id IN (SELECT ... WHERE brand = 'BrandA')`. So sánh thời gian và bộ nhớ. Kết quả: `brand, revenue, gross_profit`.
> **Gợi ý:** `dictGet('shop.products_dict', 'brand', product_id)`. Dictionary nằm sẵn trong RAM, tra cứu O(1), không cần dựng hash table mỗi query — hợp với bảng dimension nhỏ/vừa, ít thay đổi. `LAYOUT(FLAT())` cho khoá số nhỏ, liên tục; `HASHED()` cho khoá bất kỳ.

### Bài 27 — Lọc trước khi JOIN (Medium)
Doanh thu `order_items` cho các đơn `refunded` trong 30 ngày gần nhất theo `category`. Viết (a) JOIN cả 3 bảng rồi mới `WHERE`, (b) lọc `orders` trong subquery trước rồi mới JOIN. So sánh `read_rows`/`memory_usage`. Kết quả: `category, refunded_revenue`.
> **Gợi ý:** Analyzer mới đẩy được nhiều điều kiện xuống (predicate pushdown), nhưng điều kiện trên bảng **bên phải** của JOIN không phải lúc nào cũng được đẩy vào bước dựng hash table. Thói quen tốt trong ClickHouse: lọc và tổng hợp trong subquery trước khi JOIN.

### Bài 28 — Báo cáo star schema (Medium)
Doanh thu (events purchase) theo `brand × plan` của user, kèm số user mua và AOV. Dùng `products` và `users` làm dimension. Kết quả: `brand, plan, buyers, revenue, avg_revenue_per_buyer`.
> **Gợi ý:** Fact `events` bên trái, 2 dimension bên phải. Cân nhắc tổng hợp `events` theo `(product_id, user_id)` trước khi JOIN để giảm số dòng đi vào JOIN.

### Bài 29 — Gán khoảng giá không dùng non-equi join (Medium)
Gán bậc giá cho mỗi sản phẩm theo các ngưỡng `[0, 50, 100, 150]` (`budget`, `mid`, `upper`, `premium`) rồi tính doanh thu theo bậc. Làm 2 cách: `multiIf` và hàm mảng (`arrayFirstIndex`/`arrayLastIndex` trên mảng ngưỡng). Kết quả: `band, products, revenue`.
> **Gợi ý:** Join với điều kiện bất đẳng thức chỉ được hỗ trợ ở các bản mới và còn hạn chế; trong ClickHouse thường biến khoảng thành **biểu thức** hoặc dùng `ASOF JOIN` khi cần "giá trị ngưỡng gần nhất ≤ x".

### Bài 30 — Self join vs window: đơn trước đó (Hard)
Với mỗi đơn (orders FINAL) của 10 000 user đầu, lấy `total_amount` của đơn liền trước của cùng user. Viết bằng (a) `ASOF LEFT JOIN` của bảng với chính nó (`ON a.user_id = b.user_id AND a.created_at > b.created_at`), (b) `lagInFrame`. So sánh kết quả và hiệu năng. Kết quả: `user_id, order_id, total_amount, prev_amount`.
> **Gợi ý:** `ASOF JOIN` lấy dòng khớp **gần nhất** thoả bất đẳng thức — chính là "đơn ngay trước". Đơn đầu tiên không có đơn trước → default 0 (hoặc NULL với `join_use_nulls`).

---

## Chủ đề 4 — Thiết kế bảng, engine & hiệu năng (bài 31–42)

### Bài 31 — Chọn ORDER BY theo mẫu truy vấn (Medium)
Query hay dùng: "mọi sự kiện của user X trong 7 ngày". Đo `read_rows` trên `shop.events` (ORDER BY `(event_type, event_time, user_id)`). Tạo `shop.events_by_user` cùng cột nhưng `ORDER BY (user_id, event_time)`, `INSERT ... SELECT` dữ liệu sang, đo lại. Giải thích chênh lệch.
> **Gợi ý:** Sparse primary index chỉ giúp khi điều kiện lọc khớp **tiền tố** của sorting key. `user_id` đứng cuối khoá → gần như phải đọc mọi granule. Đánh đổi: một bảng chỉ có một thứ tự — thứ tự thứ hai dùng projection (bộ 100, bài 85) hoặc bảng/MV riêng.

### Bài 32 — EXPLAIN indexes = 1 (Medium)
Chạy `EXPLAIN indexes = 1` cho 3 query trên `shop.events`: lọc theo `event_type = 'purchase'`; lọc theo `event_type = 'purchase' AND event_time >= today - 1`; lọc theo `user_id = 42`. Ghi lại số `Parts` và `Granules` được chọn ở từng bước `MinMax`, `Partition`, `PrimaryKey`.
> **Gợi ý:** Mỗi granule mặc định 8192 dòng. `Granules: 120/6000` nghĩa là chỉ đọc 2% dữ liệu. `MinMax`/`Partition` chỉ có tác dụng khi lọc theo cột của khoá partition (`event_date`) — để ý lọc theo `event_time` có giúp được partition pruning không.

### Bài 33 — Data skipping index (Hard)
Trên `shop.access_logs`: (a) thêm `INDEX idx_status status_code TYPE set(100) GRANULARITY 4` và đo query `WHERE status_code = 503`; (b) thêm `INDEX idx_ua user_agent TYPE tokenbf_v1(8192, 3, 0) GRANULARITY 4` và đo `WHERE hasToken(user_agent, 'Googlebot')`. Nhớ `ALTER TABLE ... MATERIALIZE INDEX` cho dữ liệu cũ. Dùng `EXPLAIN indexes = 1` xem index có bỏ qua được granule nào không, và giải thích vì sao có khi **không** bỏ qua được gì.
> **Gợi ý:** Skip index lưu tóm tắt (min/max, tập giá trị, bloom filter) cho mỗi khối `GRANULARITY` granule. Chỉ hiệu quả khi giá trị cần tìm **tập trung** ở ít khối. Dữ liệu mẫu phân bố ngẫu nhiên (status 503 có mặt ở mọi khối) → index vô dụng. Bài học phỏng vấn: skip index không phải index B-tree.

### Bài 34 — Partition pruning (Medium)
So sánh số part/partition được đọc (`EXPLAIN indexes = 1` hoặc `system.query_log.selected_parts`) của: `WHERE event_date >= today - 7`, `WHERE event_time >= now() - INTERVAL 7 DAY`, `WHERE toYYYYMM(event_date) = 202612`, `WHERE toHour(event_time) = 10`. Sau đó đếm số partition/part hiện có của `events` qua `system.parts`.
> **Gợi ý:** Partition key nên có **cardinality thấp** (thường theo tháng). Partition quá nhỏ (theo ngày cho bảng nhỏ, theo user_id...) → quá nhiều part, merge kém, lỗi "too many parts". Partition là để quản lý dữ liệu (TTL, DROP PARTITION), không phải công cụ tăng tốc chính — sorting key mới là thứ đó.

### Bài 35 — LowCardinality vs String (Medium)
Tạo 2 bảng tạm chứa cột `country` và `device` của 5 triệu events: một bảng kiểu `String`, một bảng `LowCardinality(String)`. So sánh `data_compressed_bytes`, `data_uncompressed_bytes` trong `system.columns` và thời gian `GROUP BY country, device`.
> **Gợi ý:** `LowCardinality` mã hoá từ điển — lưu số nguyên thay chuỗi; tốt khi số giá trị khác nhau < ~10 000. Không dùng cho cột cardinality cao (id, URL).

### Bài 36 — Codecs nén (Hard)
Tạo bảng `shop.events_codec` với `event_time DateTime CODEC(Delta, ZSTD(1))`, `price Decimal(18,2) CODEC(T64, ZSTD(1))`, `user_id UInt64 CODEC(ZSTD(3))`, chèn dữ liệu từ `events` (đã sắp theo thời gian). So sánh kích thước từng cột với bảng gốc qua `system.columns`.
> **Gợi ý:** `Delta`/`DoubleDelta` hợp với giá trị tăng đều (timestamp, counter), `Gorilla` cho float thay đổi chậm, `T64` cho số nguyên có biên độ nhỏ. Codec chuyên dụng biến đổi dữ liệu trước, codec nén chung (`LZ4` mặc định, `ZSTD`) nén sau. Dữ liệu được sắp xếp tốt nén tốt hơn nhiều.

### Bài 37 — Chi phí của Nullable (Medium)
Tạo 2 bảng giống nhau, cột `discount` kiểu `Decimal(18,2)` và `Nullable(Decimal(18,2))`, chèn cùng dữ liệu (10% là NULL ở bảng thứ 2, 0 ở bảng thứ nhất). So sánh dung lượng và thời gian `sum`/`avg`. Khi nào nên dùng Nullable?
> **Gợi ý:** `Nullable` lưu thêm một cột bitmap "null map" và làm chậm xử lý vector. Ưu tiên giá trị mặc định có nghĩa (0, '') nếu nghiệp vụ không cần phân biệt "không biết" với "bằng 0".

### Bài 38 — Mutation vs lightweight delete (Medium)
Trên bản sao `CREATE TABLE shop.orders_copy AS shop.orders; INSERT INTO shop.orders_copy SELECT * FROM shop.orders;`: (a) `ALTER TABLE ... UPDATE order_status = 'cancelled' WHERE ...` và theo dõi `system.mutations`; (b) `DELETE FROM shop.orders_copy WHERE order_status = 'created'` (lightweight delete) rồi kiểm tra `count()`. Giải thích vì sao mutation là thao tác nặng.
> **Gợi ý:** Mutation **viết lại toàn bộ part** chứa dữ liệu bị ảnh hưởng, chạy bất đồng bộ (`mutations_sync = 1` để chờ). Lightweight delete chỉ đánh dấu dòng bị xoá (cột ẩn `_row_exists`), dữ liệu thật bị dọn khi merge. Thiết kế đúng cho dữ liệu thay đổi: ReplacingMergeTree / CollapsingMergeTree thay vì UPDATE thường xuyên.

### Bài 39 — Too many parts (Medium)
Tạo bảng `shop.tiny_inserts (id UInt64, ts DateTime) ENGINE = MergeTree ORDER BY id`, chạy 50 lệnh `INSERT` mỗi lệnh 1 dòng (hoặc vòng lặp từ client). Xem số part trong `system.parts WHERE active`, sau đó `OPTIMIZE TABLE ... FINAL` và xem lại. Viết đề xuất cho ứng dụng phải ghi từng sự kiện một.
> **Gợi ý:** Mỗi `INSERT` tạo ít nhất 1 part mới; merge nền gộp dần. Insert nhỏ, dày → part tăng nhanh hơn merge → chậm và lỗi `TOO_MANY_PARTS`. Giải pháp: gom batch (10k–100k dòng), `async_insert = 1`, hàng đợi (Kafka engine / buffer ở ứng dụng).

### Bài 40 — ReplacingMergeTree với is_deleted (Hard)
Tạo `shop.user_profiles (user_id UInt64, plan String, version UInt64, is_deleted UInt8) ENGINE = ReplacingMergeTree(version, is_deleted) ORDER BY user_id`. Chèn bản đầu, chèn bản cập nhật (version lớn hơn), chèn bản xoá (`is_deleted = 1`) cho một số user. So sánh kết quả `SELECT` thường, `SELECT ... FINAL`, và sau `OPTIMIZE ... FINAL CLEANUP` (bản hiện tại cần bật setting `allow_experimental_replacing_merge_with_cleanup = 1` trên bảng).
> **Gợi ý:** Dedup chỉ xảy ra khi merge, **không** đảm bảo thời điểm → đọc đúng phải dùng `FINAL` hoặc `argMax(..., version)` + lọc `is_deleted = 0`. Dòng có `is_deleted = 1` bị bỏ khỏi kết quả `FINAL`.

### Bài 41 — Bẫy của Materialized View (Hard)
(a) Tạo bảng đích `SummingMergeTree` + MV tổng hợp doanh thu ngày từ `events` **sau khi** `events` đã có dữ liệu → bảng đích rỗng. Backfill dữ liệu cũ thủ công bằng `INSERT INTO target SELECT ...` (giải thích vì sao không nên dùng `POPULATE`).
(b) Tạo MV có `JOIN products` → chèn thêm sản phẩm mới vào `products` thì MV có cập nhật không? Chèn events mới thì sao?
(c) Query bảng đích không có `GROUP BY` → tại sao số liệu có thể bị "nhân đôi dòng"?
> **Gợi ý:** MV của ClickHouse là **trigger lúc INSERT**: chỉ xử lý khối dữ liệu vừa được chèn vào bảng nguồn (bảng bên trái nhất của FROM), không đọc lại bảng nguồn, không phản ứng với thay đổi ở bảng JOIN. `POPULATE` bỏ sót dữ liệu chèn trong lúc populate. Bảng đích Summing/Aggregating chỉ gộp khi merge → luôn đọc bằng `sum()`/`-Merge` + `GROUP BY`.

### Bài 42 — Phân tích system.query_log (Medium)
Viết query trên `system.query_log` (type = 'QueryFinish', 1 ngày gần nhất) cho: top 10 query chậm nhất, top 10 query đọc nhiều byte nhất, top 10 **mẫu query** (`normalized_query_hash`) tốn tổng thời gian nhiều nhất, và query dùng nhiều bộ nhớ nhất. Kết quả: `query, query_duration_ms, read_rows, formatReadableSize(read_bytes), formatReadableSize(memory_usage)`.
> **Gợi ý:** Tối ưu nên bắt đầu từ query tốn **tổng** tài nguyên nhiều nhất (chạy nhiều lần), không chỉ query chậm nhất. `normalizeQuery(query)` để xem mẫu.

---

## Chủ đề 5 — Bài phỏng vấn kinh điển bằng ClickHouse (bài 43–55)

### Bài 43 — Giá trị đơn cao thứ N (Easy)
Tìm `total_amount` cao thứ 2, thứ 5, thứ 10 (giá trị riêng biệt) trong `orders FINAL`. Làm 2 cách: `DISTINCT ... ORDER BY ... LIMIT 1 OFFSET N-1` và hàm mảng trên `groupUniqArray` / `arraySort`. Kết quả: `nth, value`.
> **Gợi ý:** `arrayReverseSort(groupUniqArray(total_amount))[N]` — với tập lớn tốn RAM, chỉ dùng khi số giá trị khác nhau vừa phải. Cách gọn khác: `topK` (xấp xỉ) — không dùng cho bài đòi chính xác.

### Bài 44 — Trạng thái mới nhất không dùng FINAL (Medium)
Chèn bản cập nhật cho 1 000 đơn: `INSERT INTO shop.orders SELECT order_id, user_id, 'refunded', total_amount, discount, country, created_at, updated_at + INTERVAL 1 DAY FROM shop.orders WHERE order_id <= 1000`. Đếm số đơn theo trạng thái hiện tại bằng: (a) không `FINAL` (sai), (b) `FINAL`, (c) `argMax(order_status, updated_at)` theo `order_id`. Kết quả: `order_status, cnt`.
> **Gợi ý:** (b) và (c) phải ra cùng kết quả. `FINAL` merge lúc đọc — bản mới đã tối ưu nhiều (đọc song song, chỉ merge những part có thể trùng), nhưng vẫn đắt hơn đọc thường. `argMax` hữu ích khi bạn đằng nào cũng `GROUP BY` theo khoá.

### Bài 45 — Top-N mỗi nhóm: 3 cách (Medium)
Top 5 sản phẩm theo doanh thu trong từng `category` (events purchase), viết bằng: `row_number()`, `LIMIT 5 BY category`, và `groupArray` + `arraySlice` (sắp mảng theo doanh thu). Kết quả: `category, product_id, revenue`.
> **Gợi ý:** Cách mảng: `arraySlice(arrayReverseSort(x -> x.2, groupArray((product_id, revenue))), 1, 5)` rồi `ARRAY JOIN`. Hiểu được cả 3 cách là điểm cộng khi phỏng vấn.

### Bài 46 — Trung vị không dùng quantile (Medium)
Tính trung vị `response_ms` theo `path` trong `access_logs` không dùng hàm `quantile*`, đúng cho cả số phần tử chẵn và lẻ. So sánh với `median()` (xấp xỉ) và `quantileExact(0.5)`. Kết quả: `path, my_median, median_approx, median_exact`.
> **Gợi ý:** `arraySort(groupArray(response_ms)) AS arr`, `length(arr) AS n`, trung vị = `if(n % 2 = 1, arr[intDiv(n + 1, 2)], (arr[intDiv(n, 2)] + arr[intDiv(n, 2) + 1]) / 2)` (chỉ số mảng bắt đầu từ 1; `/` luôn trả số thực nên chỉ số phải dùng `intDiv`). `median` = `quantile(0.5)` dùng *reservoir sampling* nên là xấp xỉ.

### Bài 47 — User mua hàng 3 ngày liên tiếp (Hard)
Tìm user có `purchase` ít nhất 3 ngày lịch liên tiếp. Kết quả: `user_id, start_date, days`.
> **Gợi ý:** Như bài 17, hoặc thuần mảng: `arraySort(groupUniqArray(event_date)) AS d` → `arrayDifference(d)` → tìm chuỗi `1, 1` liên tiếp (vd `hasSubstr(arrayDifference(d), [1, 1])`).

### Bài 48 — DAU / WAU / MAU và stickiness (Medium)
Theo ngày (30 ngày gần nhất): DAU, WAU (user hoạt động trong 7 ngày tính tới ngày đó), MAU (30 ngày), và stickiness = DAU/MAU. Kết quả: `day, dau, wau, mau, stickiness`.
> **Gợi ý:** WAU/MAU **không** cộng được từ DAU (user trùng). Cách 1: `uniqState` theo ngày rồi `uniqMerge` trên cửa sổ bằng window: `uniqMerge(state) OVER (ORDER BY day ROWS BETWEEN 6 PRECEDING AND CURRENT ROW)` — hàm aggregate có combinator `-Merge` vẫn dùng làm window function được. Cách 2: `arrayJoin` mỗi sự kiện ra 7/30 ngày mà nó được tính vào rồi `uniq` — đơn giản nhưng nhân dữ liệu.

### Bài 49 — Retention D1 / D7 / D30 viết tay (Hard)
Cohort theo **ngày hoạt động đầu tiên** của user (trong `events`). Với mỗi cohort ngày, tính % user quay lại đúng ngày +1, +7, +30. Không dùng hàm `retention()`. Kết quả: `cohort_day, users, d1_pct, d7_pct, d30_pct`.
> **Gợi ý:** Subquery 1: `min(event_date) AS first_day` mỗi user. Subquery 2: các cặp `(user_id, event_date)` distinct. JOIN → `uniqExactIf(user_id, event_date = first_day + 1)` ... Hoặc gom `groupUniqArray(event_date)` rồi `has(days, first_day + 7)`.

### Bài 50 — Tỷ lệ chuyển đổi view → purchase theo sản phẩm (Medium)
Với mỗi sản phẩm, đếm số **session** có `view` và số session có cả `view` và `purchase` sản phẩm đó; tính tỷ lệ chuyển đổi. Chỉ giữ sản phẩm có ≥ 200 session xem. Top 20 sản phẩm conversion cao nhất (dữ liệu mẫu ngẫu nhiên nên conversion rất thấp — quan trọng là logic). Kết quả: `product_id, view_sessions, purchase_sessions, conversion_pct`.
> **Gợi ý:** Bước 1 `GROUP BY session_id, product_id` với `countIf(event_type='view') > 0 AS viewed`, `countIf(event_type='purchase') > 0 AS bought`. Bước 2 `GROUP BY product_id` với `countIf(viewed)`, `countIf(viewed AND bought)`.

### Bài 51 — Khử trùng sự kiện gần nhau (Medium)
Coi 2 sự kiện cùng `(user_id, product_id, event_type)` cách nhau < 2 giây là trùng (double click). Dữ liệu mẫu hầu như không có trùng, nên tạo bảng thử 1 ngày và cấy trùng:
```sql
CREATE TABLE shop.events_1d AS shop.events;
INSERT INTO shop.events_1d SELECT * FROM shop.events WHERE event_date = (SELECT max(event_date) FROM shop.events);
INSERT INTO shop.events_1d (event_id, user_id, session_id, event_type, product_id, category, country, device, price, quantity, event_time)
SELECT generateUUIDv4(), user_id, session_id, event_type, product_id, category, country, device, price, quantity, event_time + 1
FROM shop.events_1d WHERE cityHash64(event_id) % 50 = 0;
```
Đếm số sự kiện trùng và tỷ lệ trên tổng (kết quả phải xấp xỉ 2%). Kết quả: `event_type, total, duplicates, dup_pct`.
> **Gợi ý:** `lagInFrame(event_time) OVER (PARTITION BY user_id, product_id, event_type ORDER BY event_time ROWS BETWEEN 1 PRECEDING AND CURRENT ROW)`; trùng nếu `event_time - prev < 2` và không phải dòng đầu (kiểm tra `row_number() > 1`). Dedup "tuyệt đối" theo khoá thì đơn giản hơn: `count() - uniqExact(tuple(...))`.

### Bài 52 — Phát hiện IP spam (Medium)
IP trong dữ liệu mẫu là ngẫu nhiên (gần như không lặp lại), nên trước tiên tạo bảng thử và chèn thêm dữ liệu giả lập tấn công:
```sql
CREATE TABLE shop.access_logs_test AS shop.access_logs;
INSERT INTO shop.access_logs_test SELECT * FROM shop.access_logs WHERE ts >= (SELECT max(ts) FROM shop.access_logs) - INTERVAL 1 DAY;
INSERT INTO shop.access_logs_test
SELECT (SELECT max(ts) FROM shop.access_logs) - toIntervalSecond(number % 3600),
       toIPv4(concat('10.0.0.', toString(number % 5))), 'POST', '/login', 401, 120, 30, 'python-requests/2.31'
FROM numbers(20000);
```
Tìm IP có > 60 request trong cùng 1 phút ở ít nhất 1 phút nào đó; xếp theo số phút vi phạm. Kết quả: `ip, violating_minutes, max_requests_per_minute`.
> **Gợi ý:** `GROUP BY ip, toStartOfMinute(ts) HAVING count() > 3` → `GROUP BY ip`. Cột kiểu `IPv4` hiển thị sẵn dạng `a.b.c.d`; cần chuỗi thì `toString(ip)`, gom theo subnet thì `IPv4CIDRToRange` / `bitAnd`. Mở rộng: gom theo subnet `/24` (`IPv4CIDRToRange(ip, 24).1`) để bắt tấn công phân tán.

### Bài 53 — Cảnh báo tỷ lệ lỗi theo giờ (Hard)
Theo `path` và giờ: tỷ lệ lỗi 5xx; so với trung bình tỷ lệ lỗi của path đó trong **24 giờ trước** (không tính giờ hiện tại). Đánh dấu `alert` khi tỷ lệ hiện tại > 2 lần trung bình và có ≥ 100 request. Kết quả: `path, hour, requests, error_rate, baseline_rate, alert`.
> **Gợi ý:** `countIf(status_code >= 500) / count()`; baseline: `avg(error_rate) OVER (PARTITION BY path ORDER BY hour ROWS BETWEEN 24 PRECEDING AND 1 PRECEDING)`.

### Bài 54 — Pivot doanh thu country × tháng (Medium)
Mỗi dòng là một tháng, mỗi cột là một country (`VN, US, JP, SG, TH`), giá trị là doanh thu `orders` paid/shipped. Làm 2 cách: `sumIf` từng cột, và `sumMap` (pivot động trả về map). Kết quả: `month, VN, US, JP, SG, TH` / `month, revenue_by_country`.
> **Gợi ý:** `sumMap([country], [toFloat64(total_amount)])` trả về tuple 2 mảng (key, value); `CAST(... AS Map(String, Float64))` hoặc `sumMap(map(country, total_amount))` cho kiểu `Map`.

### Bài 55 — Dashboard trong một query (Hard)
Một query duy nhất, trả về **1 dòng** cho 7 ngày gần nhất (mốc `today`): số sự kiện, DAU trung bình, số user mua, doanh thu (events), conversion view→purchase (theo user), top 3 category (mảng), thiết bị có doanh thu cao nhất, p95 `response_ms` của `access_logs`, tỷ lệ lỗi 5xx, và % thay đổi doanh thu so với 7 ngày trước đó.
> **Gợi ý:** Dùng nhiều scalar subquery trong `WITH` (mỗi cái 1 giá trị), hoặc một lần quét `events` 14 ngày với `sumIf`/`uniqExactIf` cho 2 kỳ, `topKIf`/`argMax` cho cột "cao nhất". Mục tiêu: quét mỗi bảng đúng **một** lần — kiểm tra bằng `system.query_log`.
