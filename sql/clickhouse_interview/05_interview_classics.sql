USE shop;

-- =====================================================================
-- Chủ đề 5 — Bài phỏng vấn kinh điển bằng ClickHouse (bài 43–55)
-- =====================================================================

-- ### Bài 43 — Giá trị đơn cao thứ N (Easy)
-- Tìm `total_amount` cao thứ 2, thứ 5, thứ 10 (giá trị riêng biệt) trong `orders FINAL`. Làm 2 cách: `DISTINCT ... ORDER BY ... LIMIT 1 OFFSET N-1` và hàm mảng trên `groupUniqArray` / `arraySort`. Kết quả: `nth, value`.
-- > **Gợi ý:** `arrayReverseSort(groupUniqArray(total_amount))[N]` — với tập lớn tốn RAM, chỉ dùng khi số giá trị khác nhau vừa phải. Cách gọn khác: `topK` (xấp xỉ) — không dùng cho bài đòi chính xác.




-- ### Bài 44 — Trạng thái mới nhất không dùng FINAL (Medium)
-- Chèn bản cập nhật cho 1 000 đơn: `INSERT INTO shop.orders SELECT order_id, user_id, 'refunded', total_amount, discount, country, created_at, updated_at + INTERVAL 1 DAY FROM shop.orders WHERE order_id <= 1000`. Đếm số đơn theo trạng thái hiện tại bằng: (a) không `FINAL` (sai), (b) `FINAL`, (c) `argMax(order_status, updated_at)` theo `order_id`. Kết quả: `order_status, cnt`.
-- > **Gợi ý:** (b) và (c) phải ra cùng kết quả. `FINAL` merge lúc đọc — bản mới đã tối ưu nhiều (đọc song song, chỉ merge những part có thể trùng), nhưng vẫn đắt hơn đọc thường. `argMax` hữu ích khi bạn đằng nào cũng `GROUP BY` theo khoá.




-- ### Bài 45 — Top-N mỗi nhóm: 3 cách (Medium)
-- Top 5 sản phẩm theo doanh thu trong từng `category` (events purchase), viết bằng: `row_number()`, `LIMIT 5 BY category`, và `groupArray` + `arraySlice` (sắp mảng theo doanh thu). Kết quả: `category, product_id, revenue`.
-- > **Gợi ý:** Cách mảng: `arraySlice(arrayReverseSort(x -> x.2, groupArray((product_id, revenue))), 1, 5)` rồi `ARRAY JOIN`. Hiểu được cả 3 cách là điểm cộng khi phỏng vấn.




-- ### Bài 46 — Trung vị không dùng quantile (Medium)
-- Tính trung vị `response_ms` theo `path` trong `access_logs` không dùng hàm `quantile*`, đúng cho cả số phần tử chẵn và lẻ. So sánh với `median()` (xấp xỉ) và `quantileExact(0.5)`. Kết quả: `path, my_median, median_approx, median_exact`.
-- > **Gợi ý:** `arraySort(groupArray(response_ms)) AS arr`, `length(arr) AS n`, trung vị = `if(n % 2 = 1, arr[intDiv(n + 1, 2)], (arr[intDiv(n, 2)] + arr[intDiv(n, 2) + 1]) / 2)` (chỉ số mảng bắt đầu từ 1; `/` luôn trả số thực nên chỉ số phải dùng `intDiv`). `median` = `quantile(0.5)` dùng *reservoir sampling* nên là xấp xỉ.




-- ### Bài 47 — User mua hàng 3 ngày liên tiếp (Hard)
-- Tìm user có `purchase` ít nhất 3 ngày lịch liên tiếp. Kết quả: `user_id, start_date, days`.
-- > **Gợi ý:** Như bài 17, hoặc thuần mảng: `arraySort(groupUniqArray(event_date)) AS d` → `arrayDifference(d)` → tìm chuỗi `1, 1` liên tiếp (vd `hasSubstr(arrayDifference(d), [1, 1])`).




-- ### Bài 48 — DAU / WAU / MAU và stickiness (Medium)
-- Theo ngày (30 ngày gần nhất): DAU, WAU (user hoạt động trong 7 ngày tính tới ngày đó), MAU (30 ngày), và stickiness = DAU/MAU. Kết quả: `day, dau, wau, mau, stickiness`.
-- > **Gợi ý:** WAU/MAU **không** cộng được từ DAU (user trùng). Cách 1: `uniqState` theo ngày rồi `uniqMerge` trên cửa sổ bằng window: `uniqMerge(state) OVER (ORDER BY day ROWS BETWEEN 6 PRECEDING AND CURRENT ROW)` — hàm aggregate có combinator `-Merge` vẫn dùng làm window function được. Cách 2: `arrayJoin` mỗi sự kiện ra 7/30 ngày mà nó được tính vào rồi `uniq` — đơn giản nhưng nhân dữ liệu.




-- ### Bài 49 — Retention D1 / D7 / D30 viết tay (Hard)
-- Cohort theo **ngày hoạt động đầu tiên** của user (trong `events`). Với mỗi cohort ngày, tính % user quay lại đúng ngày +1, +7, +30. Không dùng hàm `retention()`. Kết quả: `cohort_day, users, d1_pct, d7_pct, d30_pct`.
-- > **Gợi ý:** Subquery 1: `min(event_date) AS first_day` mỗi user. Subquery 2: các cặp `(user_id, event_date)` distinct. JOIN → `uniqExactIf(user_id, event_date = first_day + 1)` ... Hoặc gom `groupUniqArray(event_date)` rồi `has(days, first_day + 7)`.




-- ### Bài 50 — Tỷ lệ chuyển đổi view → purchase theo sản phẩm (Medium)
-- Với mỗi sản phẩm, đếm số **session** có `view` và số session có cả `view` và `purchase` sản phẩm đó; tính tỷ lệ chuyển đổi. Chỉ giữ sản phẩm có ≥ 200 session xem. Top 20 sản phẩm conversion cao nhất (dữ liệu mẫu ngẫu nhiên nên conversion rất thấp — quan trọng là logic). Kết quả: `product_id, view_sessions, purchase_sessions, conversion_pct`.
-- > **Gợi ý:** Bước 1 `GROUP BY session_id, product_id` với `countIf(event_type='view') > 0 AS viewed`, `countIf(event_type='purchase') > 0 AS bought`. Bước 2 `GROUP BY product_id` với `countIf(viewed)`, `countIf(viewed AND bought)`.




-- ### Bài 51 — Khử trùng sự kiện gần nhau (Medium)
-- Coi 2 sự kiện cùng `(user_id, product_id, event_type)` cách nhau < 2 giây là trùng (double click). Dữ liệu mẫu hầu như không có trùng, nên tạo bảng thử 1 ngày và cấy trùng:
-- ```sql
-- CREATE TABLE shop.events_1d AS shop.events;
-- INSERT INTO shop.events_1d SELECT * FROM shop.events WHERE event_date = (SELECT max(event_date) FROM shop.events);
-- INSERT INTO shop.events_1d (event_id, user_id, session_id, event_type, product_id, category, country, device, price, quantity, event_time)
-- SELECT generateUUIDv4(), user_id, session_id, event_type, product_id, category, country, device, price, quantity, event_time + 1
-- FROM shop.events_1d WHERE cityHash64(event_id) % 50 = 0;
-- ```
-- Đếm số sự kiện trùng và tỷ lệ trên tổng (kết quả phải xấp xỉ 2%). Kết quả: `event_type, total, duplicates, dup_pct`.
-- > **Gợi ý:** `lagInFrame(event_time) OVER (PARTITION BY user_id, product_id, event_type ORDER BY event_time ROWS BETWEEN 1 PRECEDING AND CURRENT ROW)`; trùng nếu `event_time - prev < 2` và không phải dòng đầu (kiểm tra `row_number() > 1`). Dedup "tuyệt đối" theo khoá thì đơn giản hơn: `count() - uniqExact(tuple(...))`.




-- ### Bài 52 — Phát hiện IP spam (Medium)
-- IP trong dữ liệu mẫu là ngẫu nhiên (gần như không lặp lại), nên trước tiên tạo bảng thử và chèn thêm dữ liệu giả lập tấn công:
-- ```sql
-- CREATE TABLE shop.access_logs_test AS shop.access_logs;
-- INSERT INTO shop.access_logs_test SELECT * FROM shop.access_logs WHERE ts >= (SELECT max(ts) FROM shop.access_logs) - INTERVAL 1 DAY;
-- INSERT INTO shop.access_logs_test
-- SELECT (SELECT max(ts) FROM shop.access_logs) - toIntervalSecond(number % 3600),
--        toIPv4(concat('10.0.0.', toString(number % 5))), 'POST', '/login', 401, 120, 30, 'python-requests/2.31'
-- FROM numbers(20000);
-- ```
-- Tìm IP có > 60 request trong cùng 1 phút ở ít nhất 1 phút nào đó; xếp theo số phút vi phạm. Kết quả: `ip, violating_minutes, max_requests_per_minute`.
-- > **Gợi ý:** `GROUP BY ip, toStartOfMinute(ts) HAVING count() > 3` → `GROUP BY ip`. Cột kiểu `IPv4` hiển thị sẵn dạng `a.b.c.d`; cần chuỗi thì `toString(ip)`, gom theo subnet thì `IPv4CIDRToRange` / `bitAnd`. Mở rộng: gom theo subnet `/24` (`IPv4CIDRToRange(ip, 24).1`) để bắt tấn công phân tán.




-- ### Bài 53 — Cảnh báo tỷ lệ lỗi theo giờ (Hard)
-- Theo `path` và giờ: tỷ lệ lỗi 5xx; so với trung bình tỷ lệ lỗi của path đó trong **24 giờ trước** (không tính giờ hiện tại). Đánh dấu `alert` khi tỷ lệ hiện tại > 2 lần trung bình và có ≥ 100 request. Kết quả: `path, hour, requests, error_rate, baseline_rate, alert`.
-- > **Gợi ý:** `countIf(status_code >= 500) / count()`; baseline: `avg(error_rate) OVER (PARTITION BY path ORDER BY hour ROWS BETWEEN 24 PRECEDING AND 1 PRECEDING)`.




-- ### Bài 54 — Pivot doanh thu country × tháng (Medium)
-- Mỗi dòng là một tháng, mỗi cột là một country (`VN, US, JP, SG, TH`), giá trị là doanh thu `orders` paid/shipped. Làm 2 cách: `sumIf` từng cột, và `sumMap` (pivot động trả về map). Kết quả: `month, VN, US, JP, SG, TH` / `month, revenue_by_country`.
-- > **Gợi ý:** `sumMap([country], [toFloat64(total_amount)])` trả về tuple 2 mảng (key, value); `CAST(... AS Map(String, Float64))` hoặc `sumMap(map(country, total_amount))` cho kiểu `Map`.




-- ### Bài 55 — Dashboard trong một query (Hard)
-- Một query duy nhất, trả về **1 dòng** cho 7 ngày gần nhất (mốc `today`): số sự kiện, DAU trung bình, số user mua, doanh thu (events), conversion view→purchase (theo user), top 3 category (mảng), thiết bị có doanh thu cao nhất, p95 `response_ms` của `access_logs`, tỷ lệ lỗi 5xx, và % thay đổi doanh thu so với 7 ngày trước đó.
-- > **Gợi ý:** Dùng nhiều scalar subquery trong `WITH` (mỗi cái 1 giá trị), hoặc một lần quét `events` 14 ngày với `sumIf`/`uniqExactIf` cho 2 kỳ, `topKIf`/`argMax` cho cột "cao nhất". Mục tiêu: quét mỗi bảng đúng **một** lần — kiểm tra bằng `system.query_log`.
