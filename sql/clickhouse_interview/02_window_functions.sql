USE shop;

-- =====================================================================
-- Chủ đề 2 — Window Functions nâng cao (bài 11–22)
-- =====================================================================

-- ### Bài 11 — lagInFrame / leadInFrame và frame mặc định (Medium)
-- Với 1 000 user đầu tiên, tính cho mỗi đơn (orders FINAL): thời gian (giờ) từ đơn **trước** và tới đơn **kế tiếp** của cùng user. 
--Viết bản "ngây thơ" `leadInFrame(created_at) OVER (PARTITION BY user_id ORDER BY created_at)` → giải thích vì sao luôn ra giá trị mặc định (1970-01-01), rồi sửa.
-- Kết quả: `user_id, order_id, created_at, hours_since_prev, hours_to_next`.
-- > **Gợi ý:** `lagInFrame`/`leadInFrame` **tôn trọng frame**. Frame mặc định khi có `ORDER BY` là `RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW` → không có dòng phía sau. 
--Sửa: `ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING` (hoặc `ROWS BETWEEN CURRENT ROW AND 1 FOLLOWING`). 
--Giá trị không tồn tại trả default của kiểu → dùng tham số thứ 3 hoặc kiểm tra `row_number()`.

SELECT user_id, order_id, created_at, 
       dateDiff('hour', lagInFrame(created_at) OVER (PARTITION BY user_id ORDER BY created_at),created_at) AS hours_since_prev,
       dateDiff('hour', created_at, leadInFrame(created_at) OVER (PARTITION BY user_id ORDER BY created_at ROWS BETWEEN CURRENT ROW AND UNBOUNDED FOLLOWING)) AS hours_to_next
FROM shop.orders FINAL
WHERE user_id <= 1000
ORDER BY user_id, created_at;


-- ### Bài 12 — Doanh thu tháng và MoM (Easy)
-- Doanh thu theo tháng từ `orders FINAL` (paid/shipped), doanh thu tháng trước và % tăng trưởng. Tháng đầu tiên phải là `NULL` chứ không phải 0. Kết quả: `month, revenue, prev_revenue, mom_pct`.
-- > **Gợi ý:** `lagInFrame(toNullable(revenue)) OVER (ORDER BY month ROWS BETWEEN 1 PRECEDING AND CURRENT ROW)` — bọc `toNullable` để dòng đầu ra `NULL` thay vì 0. Chia: `revenue / nullIf(prev, 0)`.

WITH monthly_revenue AS(
    SELECT toStartOfMonth(created_at) AS month, sum(total_amount) AS revenue
    FROM shop.orders FINAL
    WHERE order_status IN ('paid', 'shipped')
    GROUP BY month
)
SELECT month, revenue, lagInFrame(toNullable(revenue)) OVER (ORDER BY month) AS pre_revenue, (toFloat64(revenue)-toFloat64(pre_revenue))/toFloat64(pre_revenue)*100 AS mom_pct
FROM monthly_revenue
ORDER BY month;


-- ### Bài 13 — Top 3 quốc gia mỗi tháng: window vs LIMIT BY (Medium)
-- Với mỗi tháng, lấy 3 quốc gia doanh thu cao nhất (events purchase). Viết bằng `row_number() OVER (...)` và bằng `ORDER BY month, revenue DESC LIMIT 3 BY month`. Kết quả: `month, country, revenue, rnk`.
-- > **Gợi ý:** `LIMIT n BY cols` là cú pháp riêng của ClickHouse, gọn và thường nhanh hơn window cho top-N mỗi nhóm. Muốn cột `rnk` thì vẫn cần window.

WITH monthly_rank AS(
SELECT toStartOfMonth(event_date) AS month, country,
       sum(price*quantity) AS revenue
FROM shop.events
WHERE event_type='purchase'
GROUP BY month, country
)
SELECT *
FROM( 
    SELECT month, country, revenue, row_number() OVER (PARTITION BY month ORDER BY revenue DESC) AS rnk
    FROM monthly_rank
)

WHERE rnk <=3
ORDER BY month, rnk;


-- ### Bài 14 — Running total reset theo tháng (Medium)
-- Doanh thu theo ngày (events purchase) và doanh thu lũy kế từ đầu tháng (MTD), kèm % MTD so với tổng cả tháng. Kết quả: `event_date, revenue, mtd_revenue, mtd_pct_of_month`.
-- > **Gợi ý:** `sum(revenue) OVER (PARTITION BY toStartOfMonth(event_date) ORDER BY event_date)` và `sum(revenue) OVER (PARTITION BY toStartOfMonth(event_date))` (không `ORDER BY` → cả partition).

WITH daily AS (
    SELECT event_date, toFloat64(sum(price*quantity)) AS revenue
    FROM shop.events
    WHERE event_type='purchase'
    GROUP BY event_date
)
SELECT event_date, revenue, 
       sum(revenue) OVER (PARTITION BY toStartOfMonth(event_date) ORDER BY event_date ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS mtd_revenue,
       round(mtd_revenue/sum(revenue) OVER(PARTITION BY toStartOfMonth(event_date))*100,2) AS mtd_pct_of_month
FROM daily 
ORDER BY event_date;


-- ### Bài 15 — Moving average 7 ngày: ROWS vs RANGE (Hard)
-- Tính MA7 doanh thu theo ngày bằng `ROWS BETWEEN 6 PRECEDING AND CURRENT ROW` và `RANGE BETWEEN 6 PRECEDING AND CURRENT ROW` (ORDER BY cột `Date`). Lọc bỏ các ngày Chủ nhật **trước khi** tính để thấy khác biệt. Kết quả: `event_date, revenue, ma7_rows, ma7_range`.
-- > **Gợi ý:** `RANGE` với offset số trên cột `Date` tính theo **giá trị ngày** (6 ngày lịch), `ROWS` tính theo **số dòng**. Cách khác: dựng đủ ngày bằng `ORDER BY event_date WITH FILL` rồi dùng `ROWS`.

WITH daily AS (
    SELECT event_date, toFloat64(sum(price * quantity)) AS revenue
    FROM shop.events
    WHERE event_type = 'purchase'
      AND toDayOfWeek(event_date) != 7         
)
SELECT event_date, revenue,
       avg(revenue) OVER (ORDER BY event_date ROWS  BETWEEN 6 PRECEDING AND CURRENT ROW) AS ma7_rows,
       avg(revenue) OVER (ORDER BY event_date RANGE BETWEEN 6 PRECEDING AND CURRENT ROW) AS ma7_range
FROM daily
ORDER BY event_date;


-- ### Bài 16 — So với cùng ngày tuần trước (Medium)
-- Doanh thu theo ngày và % thay đổi so với **cùng thứ của tuần trước** (D-7). Kết quả: `event_date, revenue, revenue_d7, wow_pct`.
-- > **Gợi ý:** `lagInFrame(revenue, 7) OVER (ORDER BY event_date ROWS BETWEEN 7 PRECEDING AND CURRENT ROW)` — chỉ đúng khi không thiếu ngày. An toàn hơn: self join `ON a.event_date = b.event_date + 7`, hoặc `any(revenue) OVER (ORDER BY event_date RANGE BETWEEN 7 PRECEDING AND 7 PRECEDING)`.

WITH daily AS (
    SELECT event_date, toFloat64(sum(price * quantity)) AS revenue
    FROM shop.events
    WHERE event_type = 'purchase'
    GROUP BY event_date
)
SELECT event_date, revenue,
       any(toNullable(revenue)) OVER (ORDER BY event_date
                                      RANGE BETWEEN 7 PRECEDING AND 7 PRECEDING) AS revenue_d7,
       round((revenue - revenue_d7) / nullIf(revenue_d7, 0) * 100, 2)            AS wow_pct
FROM daily
ORDER BY event_date;

-- ### Bài 17 — Gaps & islands: chuỗi ngày hoạt động liên tiếp (Hard)
-- Với mỗi user có `purchase`, tìm chuỗi ngày mua hàng liên tiếp dài nhất. Liệt kê top 20 user có chuỗi dài nhất. Kết quả: `user_id, streak_start, streak_end, streak_days`.
-- > **Gợi ý:** Lấy `DISTINCT user_id, event_date` → `event_date - row_number() OVER (PARTITION BY user_id ORDER BY event_date)` làm khoá nhóm → `GROUP BY user_id, grp` → `argMax`/`LIMIT 1 BY user_id`. Cách thuần ClickHouse: `groupArray` + `arrayDifference` + `arraySplit`.

WITH days AS (                                   -- 1. mỗi user mỗi ngày 1 dòng
    SELECT DISTINCT user_id, event_date AS d
    FROM shop.events
    WHERE event_type = 'purchase'
),
grouped AS (                                     -- 2. tạo khóa nhóm
    SELECT user_id, d,
           d - row_number() OVER (PARTITION BY user_id ORDER BY d) AS grp
    FROM days
)
SELECT user_id,                                  -- 3. gộp mỗi chuỗi thành 1 dòng
       min(d)  AS streak_start,
       max(d)  AS streak_end,
       count() AS streak_days
FROM grouped
GROUP BY user_id, grp
ORDER BY streak_days DESC, user_id, streak_start
LIMIT 1 BY user_id                               -- 4. giữ chuỗi dài nhất của mỗi user
LIMIT 20; 


-- ### Bài 18 — Khách mới vs khách quay lại theo tháng (Medium)
-- Đánh dấu mỗi đơn (orders FINAL, paid/shipped) là `new` nếu là đơn đầu tiên của user, ngược lại `returning`. Tính doanh thu và số đơn mỗi loại theo tháng, cùng % doanh thu từ khách quay lại. Kết quả: `month, new_orders, returning_orders, returning_revenue_pct`.
-- > **Gợi ý:** `row_number() OVER (PARTITION BY user_id ORDER BY created_at) = 1`. Cách không dùng window: tính `min(created_at)` mỗi user rồi JOIN.


WITH numbered AS (
    SELECT toStartOfMonth(created_at) AS month,
           toFloat64(total_amount) AS amount,
           row_number() OVER (PARTITION BY user_id ORDER BY created_at, order_id) AS rn
    FROM shop.orders FINAL
    WHERE order_status IN ('paid','shipped')
)

SELECT month,
       countIf(rn=1) AS new_order,
       countIf(rn>1) AS returning_order,
       round(sumIf(amount, rn > 1) / sum(amount) * 100, 2) AS returning_revenue_pct
FROM numbered
GROUP BY month
ORDER BY month;                                                                                                    


-- ### Bài 19 — ntile và percent_rank cho chi tiêu (Medium)
-- Chia user (có đơn paid/shipped) thành 10 nhóm (decile) theo tổng chi tiêu; mỗi nhóm cho biết số user, chi tiêu min/max và % doanh thu. Thêm `percent_rank()` cho từng user. Kết quả: `decile, users, min_spent, max_spent, revenue_share_pct`.
-- > **Gợi ý:** `ntile(10) OVER (ORDER BY spent DESC)`; `percent_rank()` có từ các bản 23.x. % doanh thu: `sum(spent) / sum(sum(spent)) OVER ()` sau `GROUP BY decile`.


WITH user_spent AS ( -- 1. tổng chi tiêu mỗi user
    SELECT user_id, toFloat64(sum(total_amount)) AS spent
    FROM shop.orders FINAL
    WHERE order_status IN ('paid', 'shipped')
    GROUP BY user_id
),
ranked AS ( -- 2. chia 10 nhóm
    SELECT user_id, spent,
           ntile(10) OVER (ORDER BY spent DESC, user_id) AS decile
    FROM user_spent
)
SELECT decile,                                   -- 3. gộp theo nhóm
       count() AS users,
       min(spent) AS min_spent,
       max(spent) AS max_spent,
       round(sum(spent)/sum(sum(spent)) OVER ()*100, 2) AS revenue_share_pct
FROM ranked
GROUP BY decile
ORDER BY decile;

-- ### Bài 20 — Khoảng cách tới đơn kế tiếp & dự báo rời bỏ (Medium)
-- Với mỗi user có ≥ 3 đơn, tính trung bình số ngày giữa các đơn. Đánh dấu `at_risk` nếu số ngày từ đơn cuối tới mốc `today` lớn hơn 2 lần khoảng cách trung bình. Kết quả: `user_id, orders, avg_gap_days, days_since_last, at_risk`.
-- > **Gợi ý:** Có thể không cần window: `(max(created_at) - min(created_at)) / (count() - 1)` chính là khoảng cách trung bình. Đây là mẹo hay khi phỏng vấn — so sánh với cách dùng `lagInFrame`.


SELECT user_id, count() AS orders,
       dateDiff('day', min(created_at), max(created_at)) / (count() - 1) AS avg_gap_days,
       dateDiff('day', max(created_at), now()) AS days_since_last,
       days_since_last > 2 * avg_gap_days AS at_risk
FROM shop.orders FINAL
GROUP BY user_id
HAVING orders >= 3
ORDER BY user_id;

-- ### Bài 21 — first_value / nth_value trong phiên (Medium)
-- Với mỗi `session_id` (lấy 1 ngày dữ liệu), lấy `product_id` xem đầu tiên, `product_id` của sự kiện thứ 2, và `product_id` mua đầu tiên (nếu có). Kết quả: `session_id, first_viewed, second_event_product, first_purchased`.
-- > **Gợi ý:** `first_value(product_id) OVER w`, `nth_value(product_id, 2) OVER w` với frame `ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING`. "Mua đầu tiên": `argMinIf(product_id, event_time, event_type = 'purchase')` ở mức `GROUP BY session_id` — gọn hơn window.

WITH e AS (                                      -- 1. đánh số sự kiện trong phiên
    SELECT session_id, event_type, product_id,
        row_number() OVER (PARTITION BY session_id ORDER BY event_time, event_id) AS rn
    FROM shop.events
    WHERE event_date = '2026-11-04'
)
SELECT session_id,                               -- 2. gộp mỗi phiên thành 1 dòng
    argMinIf(toNullable(product_id), rn, event_type = 'view') AS first_viewed,
    anyIf(toNullable(product_id), rn = 2) AS second_event_product,
    argMinIf(toNullable(product_id), rn, event_type = 'purchase') AS first_purchased
FROM e
GROUP BY session_id
ORDER BY session_id;


-- ### Bài 22 — Window trên kết quả GROUP BY (Medium)
-- Theo từng tháng, doanh thu từng `country` (events purchase), % đóng góp của country trong tháng đó và hạng của country trong tháng. Kết quả: `month, country, revenue, share_in_month_pct, rank_in_month`.
-- > **Gợi ý:** Window chạy **sau** `GROUP BY`: `sum(sum(price*quantity)) OVER (PARTITION BY month)` và `rank() OVER (PARTITION BY month ORDER BY sum(price*quantity) DESC)` trong cùng một `SELECT`.
SELECT toStartOfMonth(event_date) AS month, country,
       toFloat64(sum(price * quantity)) AS revenue,
       round(revenue / sum(revenue) OVER (PARTITION BY month) * 100, 2) AS share_in_month_pct,
       rank() OVER (PARTITION BY month ORDER BY revenue DESC) AS rank_in_month
FROM shop.events
WHERE event_type = 'purchase'
GROUP BY month, country
ORDER BY month, rank_in_month;