USE shop;

-- =====================================================================
-- Chủ đề 4 — Thiết kế bảng, engine & hiệu năng (bài 31–42)
-- =====================================================================

-- ### Bài 31 — Chọn ORDER BY theo mẫu truy vấn (Medium)
-- Query hay dùng: "mọi sự kiện của user X trong 7 ngày". Đo `read_rows` trên `shop.events` (ORDER BY `(event_type, event_time, user_id)`). Tạo `shop.events_by_user` cùng cột nhưng `ORDER BY (user_id, event_time)`, `INSERT ... SELECT` dữ liệu sang, đo lại. Giải thích chênh lệch.
-- > **Gợi ý:** Sparse primary index chỉ giúp khi điều kiện lọc khớp **tiền tố** của sorting key. `user_id` đứng cuối khoá → gần như phải đọc mọi granule. Đánh đổi: một bảng chỉ có một thứ tự — thứ tự thứ hai dùng projection (bộ 100, bài 85) hoặc bảng/MV riêng.




-- ### Bài 32 — EXPLAIN indexes = 1 (Medium)
-- Chạy `EXPLAIN indexes = 1` cho 3 query trên `shop.events`: lọc theo `event_type = 'purchase'`; lọc theo `event_type = 'purchase' AND event_time >= today - 1`; lọc theo `user_id = 42`. Ghi lại số `Parts` và `Granules` được chọn ở từng bước `MinMax`, `Partition`, `PrimaryKey`.
-- > **Gợi ý:** Mỗi granule mặc định 8192 dòng. `Granules: 120/6000` nghĩa là chỉ đọc 2% dữ liệu. `MinMax`/`Partition` chỉ có tác dụng khi lọc theo cột của khoá partition (`event_date`) — để ý lọc theo `event_time` có giúp được partition pruning không.




-- ### Bài 33 — Data skipping index (Hard)
-- Trên `shop.access_logs`: (a) thêm `INDEX idx_status status_code TYPE set(100) GRANULARITY 4` và đo query `WHERE status_code = 503`; (b) thêm `INDEX idx_ua user_agent TYPE tokenbf_v1(8192, 3, 0) GRANULARITY 4` và đo `WHERE hasToken(user_agent, 'Googlebot')`. Nhớ `ALTER TABLE ... MATERIALIZE INDEX` cho dữ liệu cũ. Dùng `EXPLAIN indexes = 1` xem index có bỏ qua được granule nào không, và giải thích vì sao có khi **không** bỏ qua được gì.
-- > **Gợi ý:** Skip index lưu tóm tắt (min/max, tập giá trị, bloom filter) cho mỗi khối `GRANULARITY` granule. Chỉ hiệu quả khi giá trị cần tìm **tập trung** ở ít khối. Dữ liệu mẫu phân bố ngẫu nhiên (status 503 có mặt ở mọi khối) → index vô dụng. Bài học phỏng vấn: skip index không phải index B-tree.




-- ### Bài 34 — Partition pruning (Medium)
-- So sánh số part/partition được đọc (`EXPLAIN indexes = 1` hoặc `system.query_log.selected_parts`) của: `WHERE event_date >= today - 7`, `WHERE event_time >= now() - INTERVAL 7 DAY`, `WHERE toYYYYMM(event_date) = 202612`, `WHERE toHour(event_time) = 10`. Sau đó đếm số partition/part hiện có của `events` qua `system.parts`.
-- > **Gợi ý:** Partition key nên có **cardinality thấp** (thường theo tháng). Partition quá nhỏ (theo ngày cho bảng nhỏ, theo user_id...) → quá nhiều part, merge kém, lỗi "too many parts". Partition là để quản lý dữ liệu (TTL, DROP PARTITION), không phải công cụ tăng tốc chính — sorting key mới là thứ đó.




-- ### Bài 35 — LowCardinality vs String (Medium)
-- Tạo 2 bảng tạm chứa cột `country` và `device` của 5 triệu events: một bảng kiểu `String`, một bảng `LowCardinality(String)`. So sánh `data_compressed_bytes`, `data_uncompressed_bytes` trong `system.columns` và thời gian `GROUP BY country, device`.
-- > **Gợi ý:** `LowCardinality` mã hoá từ điển — lưu số nguyên thay chuỗi; tốt khi số giá trị khác nhau < ~10 000. Không dùng cho cột cardinality cao (id, URL).




-- ### Bài 36 — Codecs nén (Hard)
-- Tạo bảng `shop.events_codec` với `event_time DateTime CODEC(Delta, ZSTD(1))`, `price Decimal(18,2) CODEC(T64, ZSTD(1))`, `user_id UInt64 CODEC(ZSTD(3))`, chèn dữ liệu từ `events` (đã sắp theo thời gian). So sánh kích thước từng cột với bảng gốc qua `system.columns`.
-- > **Gợi ý:** `Delta`/`DoubleDelta` hợp với giá trị tăng đều (timestamp, counter), `Gorilla` cho float thay đổi chậm, `T64` cho số nguyên có biên độ nhỏ. Codec chuyên dụng biến đổi dữ liệu trước, codec nén chung (`LZ4` mặc định, `ZSTD`) nén sau. Dữ liệu được sắp xếp tốt nén tốt hơn nhiều.




-- ### Bài 37 — Chi phí của Nullable (Medium)
-- Tạo 2 bảng giống nhau, cột `discount` kiểu `Decimal(18,2)` và `Nullable(Decimal(18,2))`, chèn cùng dữ liệu (10% là NULL ở bảng thứ 2, 0 ở bảng thứ nhất). So sánh dung lượng và thời gian `sum`/`avg`. Khi nào nên dùng Nullable?
-- > **Gợi ý:** `Nullable` lưu thêm một cột bitmap "null map" và làm chậm xử lý vector. Ưu tiên giá trị mặc định có nghĩa (0, '') nếu nghiệp vụ không cần phân biệt "không biết" với "bằng 0".




-- ### Bài 38 — Mutation vs lightweight delete (Medium)
-- Trên bản sao `CREATE TABLE shop.orders_copy AS shop.orders; INSERT INTO shop.orders_copy SELECT * FROM shop.orders;`: (a) `ALTER TABLE ... UPDATE order_status = 'cancelled' WHERE ...` và theo dõi `system.mutations`; (b) `DELETE FROM shop.orders_copy WHERE order_status = 'created'` (lightweight delete) rồi kiểm tra `count()`. Giải thích vì sao mutation là thao tác nặng.
-- > **Gợi ý:** Mutation **viết lại toàn bộ part** chứa dữ liệu bị ảnh hưởng, chạy bất đồng bộ (`mutations_sync = 1` để chờ). Lightweight delete chỉ đánh dấu dòng bị xoá (cột ẩn `_row_exists`), dữ liệu thật bị dọn khi merge. Thiết kế đúng cho dữ liệu thay đổi: ReplacingMergeTree / CollapsingMergeTree thay vì UPDATE thường xuyên.




-- ### Bài 39 — Too many parts (Medium)
-- Tạo bảng `shop.tiny_inserts (id UInt64, ts DateTime) ENGINE = MergeTree ORDER BY id`, chạy 50 lệnh `INSERT` mỗi lệnh 1 dòng (hoặc vòng lặp từ client). Xem số part trong `system.parts WHERE active`, sau đó `OPTIMIZE TABLE ... FINAL` và xem lại. Viết đề xuất cho ứng dụng phải ghi từng sự kiện một.
-- > **Gợi ý:** Mỗi `INSERT` tạo ít nhất 1 part mới; merge nền gộp dần. Insert nhỏ, dày → part tăng nhanh hơn merge → chậm và lỗi `TOO_MANY_PARTS`. Giải pháp: gom batch (10k–100k dòng), `async_insert = 1`, hàng đợi (Kafka engine / buffer ở ứng dụng).




-- ### Bài 40 — ReplacingMergeTree với is_deleted (Hard)
-- Tạo `shop.user_profiles (user_id UInt64, plan String, version UInt64, is_deleted UInt8) ENGINE = ReplacingMergeTree(version, is_deleted) ORDER BY user_id`. Chèn bản đầu, chèn bản cập nhật (version lớn hơn), chèn bản xoá (`is_deleted = 1`) cho một số user. So sánh kết quả `SELECT` thường, `SELECT ... FINAL`, và sau `OPTIMIZE ... FINAL CLEANUP` (bản hiện tại cần bật setting `allow_experimental_replacing_merge_with_cleanup = 1` trên bảng).
-- > **Gợi ý:** Dedup chỉ xảy ra khi merge, **không** đảm bảo thời điểm → đọc đúng phải dùng `FINAL` hoặc `argMax(..., version)` + lọc `is_deleted = 0`. Dòng có `is_deleted = 1` bị bỏ khỏi kết quả `FINAL`.




-- ### Bài 41 — Bẫy của Materialized View (Hard)
-- (a) Tạo bảng đích `SummingMergeTree` + MV tổng hợp doanh thu ngày từ `events` **sau khi** `events` đã có dữ liệu → bảng đích rỗng. Backfill dữ liệu cũ thủ công bằng `INSERT INTO target SELECT ...` (giải thích vì sao không nên dùng `POPULATE`).
-- (b) Tạo MV có `JOIN products` → chèn thêm sản phẩm mới vào `products` thì MV có cập nhật không? Chèn events mới thì sao?
-- (c) Query bảng đích không có `GROUP BY` → tại sao số liệu có thể bị "nhân đôi dòng"?
-- > **Gợi ý:** MV của ClickHouse là **trigger lúc INSERT**: chỉ xử lý khối dữ liệu vừa được chèn vào bảng nguồn (bảng bên trái nhất của FROM), không đọc lại bảng nguồn, không phản ứng với thay đổi ở bảng JOIN. `POPULATE` bỏ sót dữ liệu chèn trong lúc populate. Bảng đích Summing/Aggregating chỉ gộp khi merge → luôn đọc bằng `sum()`/`-Merge` + `GROUP BY`.




-- ### Bài 42 — Phân tích system.query_log (Medium)
-- Viết query trên `system.query_log` (type = 'QueryFinish', 1 ngày gần nhất) cho: top 10 query chậm nhất, top 10 query đọc nhiều byte nhất, top 10 **mẫu query** (`normalized_query_hash`) tốn tổng thời gian nhiều nhất, và query dùng nhiều bộ nhớ nhất. Kết quả: `query, query_duration_ms, read_rows, formatReadableSize(read_bytes), formatReadableSize(memory_usage)`.
-- > **Gợi ý:** Tối ưu nên bắt đầu từ query tốn **tổng** tài nguyên nhiều nhất (chạy nhiều lần), không chỉ query chậm nhất. `normalizeQuery(query)` để xem mẫu.
