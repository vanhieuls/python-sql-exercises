USE shop;

-- =====================================================================
-- Chủ đề 3 — JOIN & cách ClickHouse thực thi JOIN (bài 23–30)
-- =====================================================================

-- ### Bài 23 — Bảng nhỏ đặt bên phải (Medium)
-- Tính doanh thu `order_items` theo `brand`. Viết 2 phiên bản: `products` ở bên phải JOIN và `order_items` ở bên phải JOIN (đảo vị trí). So sánh `memory_usage` và `query_duration_ms` trong `system.query_log`. Kết quả: `brand, revenue`.
-- > **Gợi ý:** Thuật toán mặc định (`hash`) nạp **toàn bộ bảng bên phải** vào hash table trong RAM, bảng trái được stream qua. Quy tắc: bảng nhỏ bên phải (bản mới có thể tự hoán đổi khi đủ thống kê, nhưng đừng dựa vào điều đó). Thử thêm `SETTINGS join_algorithm = 'partial_merge'` / `'grace_hash'` khi bảng phải lớn.




-- ### Bài 24 — join_use_nulls và LEFT JOIN (Medium)
-- `LEFT JOIN` `users` với doanh thu từ `orders` (tổng hợp theo user). Đếm user không có đơn bằng 2 cách: mặc định và với `SETTINGS join_use_nulls = 1`. Tính `avg(revenue)` trên toàn bộ user ở cả 2 chế độ — vì sao kết quả khác nhau? Kết quả: `users_without_orders, avg_revenue`.
-- > **Gợi ý:** Mặc định, user không có đơn có `revenue = 0` (không phải NULL) → kéo trung bình xuống. Với `join_use_nulls = 1`, `avg` bỏ qua NULL. Câu hỏi đúng là: nghiệp vụ muốn trung bình trên *mọi user* hay *user có đơn*?




-- ### Bài 25 — ANY JOIN vs ALL JOIN (Medium)
-- Join `orders FINAL` (1 000 đơn đầu tiên) với `order_items`: đếm số dòng kết quả với `ALL INNER JOIN` và `ANY INNER JOIN`. Giải thích. Khi nào `ANY` hữu ích? Kết quả: `all_rows, any_rows`.
-- > **Gợi ý:** `ANY` chỉ lấy **một** dòng khớp bất kỳ ở bên phải cho mỗi khoá → không nhân bản dòng, nhanh hơn, nhưng không xác định dòng nào. Hữu ích khi bảng phải chắc chắn duy nhất theo khoá (bảng dimension) hoặc chỉ cần "có khớp".




-- ### Bài 26 — JOIN vs IN vs dictGet (Hard)
-- Tạo dictionary từ `products`:
-- ```sql
-- CREATE DICTIONARY shop.products_dict
-- (product_id UInt64, category String, brand String, cost Decimal(18,2))
-- PRIMARY KEY product_id
-- SOURCE(CLICKHOUSE(DB 'shop' TABLE 'products'))
-- LAYOUT(FLAT())
-- LIFETIME(MIN 300 MAX 600);
-- ```
-- Tính lợi nhuận gộp theo `brand` trên `events` purchase bằng 3 cách: JOIN `products`, `dictGet`, và (cho phần lọc) `product_id IN (SELECT ... WHERE brand = 'BrandA')`. So sánh thời gian và bộ nhớ. Kết quả: `brand, revenue, gross_profit`.
-- > **Gợi ý:** `dictGet('shop.products_dict', 'brand', product_id)`. Dictionary nằm sẵn trong RAM, tra cứu O(1), không cần dựng hash table mỗi query — hợp với bảng dimension nhỏ/vừa, ít thay đổi. `LAYOUT(FLAT())` cho khoá số nhỏ, liên tục; `HASHED()` cho khoá bất kỳ.




-- ### Bài 27 — Lọc trước khi JOIN (Medium)
-- Doanh thu `order_items` cho các đơn `refunded` trong 30 ngày gần nhất theo `category`. Viết (a) JOIN cả 3 bảng rồi mới `WHERE`, (b) lọc `orders` trong subquery trước rồi mới JOIN. So sánh `read_rows`/`memory_usage`. Kết quả: `category, refunded_revenue`.
-- > **Gợi ý:** Analyzer mới đẩy được nhiều điều kiện xuống (predicate pushdown), nhưng điều kiện trên bảng **bên phải** của JOIN không phải lúc nào cũng được đẩy vào bước dựng hash table. Thói quen tốt trong ClickHouse: lọc và tổng hợp trong subquery trước khi JOIN.




-- ### Bài 28 — Báo cáo star schema (Medium)
-- Doanh thu (events purchase) theo `brand × plan` của user, kèm số user mua và AOV. Dùng `products` và `users` làm dimension. Kết quả: `brand, plan, buyers, revenue, avg_revenue_per_buyer`.
-- > **Gợi ý:** Fact `events` bên trái, 2 dimension bên phải. Cân nhắc tổng hợp `events` theo `(product_id, user_id)` trước khi JOIN để giảm số dòng đi vào JOIN.




-- ### Bài 29 — Gán khoảng giá không dùng non-equi join (Medium)
-- Gán bậc giá cho mỗi sản phẩm theo các ngưỡng `[0, 50, 100, 150]` (`budget`, `mid`, `upper`, `premium`) rồi tính doanh thu theo bậc. Làm 2 cách: `multiIf` và hàm mảng (`arrayFirstIndex`/`arrayLastIndex` trên mảng ngưỡng). Kết quả: `band, products, revenue`.
-- > **Gợi ý:** Join với điều kiện bất đẳng thức chỉ được hỗ trợ ở các bản mới và còn hạn chế; trong ClickHouse thường biến khoảng thành **biểu thức** hoặc dùng `ASOF JOIN` khi cần "giá trị ngưỡng gần nhất ≤ x".




-- ### Bài 30 — Self join vs window: đơn trước đó (Hard)
-- Với mỗi đơn (orders FINAL) của 10 000 user đầu, lấy `total_amount` của đơn liền trước của cùng user. Viết bằng (a) `ASOF LEFT JOIN` của bảng với chính nó (`ON a.user_id = b.user_id AND a.created_at > b.created_at`), (b) `lagInFrame`. So sánh kết quả và hiệu năng. Kết quả: `user_id, order_id, total_amount, prev_amount`.
-- > **Gợi ý:** `ASOF JOIN` lấy dòng khớp **gần nhất** thoả bất đẳng thức — chính là "đơn ngay trước". Đơn đầu tiên không có đơn trước → default 0 (hoặc NULL với `join_use_nulls`).
