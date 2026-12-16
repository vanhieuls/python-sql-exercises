# Lý thuyết ClickHouse — Câu hỏi phỏng vấn

> 40 câu hỏi hay gặp khi phỏng vấn vị trí làm việc với ClickHouse (Data Engineer, Analytics Engineer, Backend làm hệ thống log/analytics). Mỗi câu có **mức độ** (Junior / Mid / Senior) và đáp án ẩn trong mục "Đáp án".
>
> Câu hỏi về ClickHouse gần như luôn xoay quanh: **vì sao nó nhanh → MergeTree hoạt động thế nào → chọn khoá/partition ra sao → dữ liệu thay đổi/trùng lặp xử lý thế nào → JOIN và MV có gì khác DB thường**. Nắm chắc 5 ý này là trả lời được phần lớn.

---

## A. Kiến trúc & lưu trữ (câu 1–10)

### Câu 1 — ClickHouse là gì, vì sao truy vấn phân tích nhanh? (Junior)
<details><summary>Đáp án</summary>

ClickHouse là DBMS **cột (column-oriented)** cho OLAP. Nhanh nhờ:
- **Lưu theo cột**: query chỉ đọc các cột cần, dữ liệu cùng kiểu đặt cạnh nhau → nén rất tốt (thường 5–20 lần) → ít I/O.
- **Thực thi vector hoá**: xử lý theo khối (block) hàng nghìn giá trị, tận dụng SIMD, cache CPU.
- **Song song**: chia dữ liệu theo part/granule cho nhiều luồng, nhiều server (sharding).
- **Sparse primary index + data skipping**: bỏ qua phần lớn dữ liệu không liên quan.
- Nhiều hàm aggregate xấp xỉ (`uniq`, `quantile`) đánh đổi độ chính xác lấy tốc độ.
</details>

### Câu 2 — Khi nào KHÔNG nên dùng ClickHouse? (Mid)
<details><summary>Đáp án</summary>

- OLTP: nhiều update/delete từng dòng, truy vấn điểm theo khoá với tần suất rất cao, cần transaction ACID nhiều câu lệnh.
- Cần ràng buộc toàn vẹn (FK, unique) do DB đảm bảo.
- Ghi từng dòng nhỏ liên tục mà không gom batch.
- Lấy nguyên cả dòng "rộng" theo id (key-value lookup) — row store hoặc KV store hợp hơn.
Kiến trúc thường gặp: Postgres/MySQL cho OLTP → CDC/ETL → ClickHouse cho phân tích.
</details>

### Câu 3 — MergeTree hoạt động thế nào? Part, merge là gì? (Mid)
<details><summary>Đáp án</summary>

Mỗi `INSERT` ghi ra một **part** bất biến (immutable) trên đĩa: dữ liệu đã **sắp xếp theo sorting key** (`ORDER BY`), mỗi cột một file (hoặc gộp chung với part nhỏ — định dạng compact), kèm file index và marks. Một tiến trình nền liên tục **merge** các part nhỏ cùng partition thành part lớn hơn (giống LSM-tree). Các engine họ MergeTree (Replacing, Summing, Aggregating, Collapsing) làm thêm việc gộp/khử trùng **trong lúc merge**. Vì part bất biến nên UPDATE/DELETE thực chất là ghi lại part (mutation).
</details>

### Câu 4 — Primary key trong ClickHouse khác primary key của Postgres thế nào? (Mid)
<details><summary>Đáp án</summary>

- **Không đảm bảo duy nhất** — có thể có nhiều dòng cùng khoá.
- Là **sparse index**: không đánh index từng dòng mà lưu giá trị khoá của dòng đầu mỗi **granule** (mặc định 8192 dòng, `index_granularity`). Index nhỏ, luôn nằm trong RAM. Khi lọc, ClickHouse tìm khoảng granule có thể chứa dữ liệu (binary search trên mark) rồi đọc các granule đó.
- Mặc định `PRIMARY KEY` = `ORDER BY`. Có thể khai báo `PRIMARY KEY` là **tiền tố** của `ORDER BY` (vd `ORDER BY (user_id, event_time, event_id)`, `PRIMARY KEY (user_id, event_time)`) để index nhỏ hơn mà dữ liệu vẫn sắp xếp đầy đủ (hữu ích cho Summing/Aggregating MergeTree).
</details>

### Câu 5 — Chọn ORDER BY (sorting key) như thế nào? (Mid → Senior)
<details><summary>Đáp án</summary>

- Đưa các cột **hay dùng để lọc** vào khoá, theo thứ tự query thường dùng.
- Thường xếp cột **cardinality thấp trước, cao sau** (vd `(tenant_id, event_type, toStartOfHour(ts), user_id)`): giúp index loại bỏ granule tốt hơn ở các cột phía sau và nén tốt hơn vì giá trị giống nhau nằm liền nhau.
- Chỉ lọc theo cột không nằm ở tiền tố → gần như full scan (bộ bài, bài 31).
- Một bảng chỉ có một thứ tự; cần thứ tự thứ hai → **projection** hoặc bảng phụ + MV.
- Với ReplacingMergeTree, ORDER BY còn là **khoá khử trùng** → chọn sai sẽ gộp nhầm/không gộp.
</details>

### Câu 6 — PARTITION BY dùng để làm gì? Lỗi hay gặp? (Mid)
<details><summary>Đáp án</summary>

Partition chia dữ liệu thành các nhóm part độc lập (merge không bao giờ gộp qua partition). Dùng chủ yếu cho **quản lý dữ liệu**: `DROP/DETACH/MOVE PARTITION`, TTL, backup theo phần; phụ thêm partition pruning. Thường partition theo tháng (`toYYYYMM(date)`), hiếm khi theo ngày trừ khi dữ liệu rất lớn.

Lỗi hay gặp: partition quá chi tiết (theo ngày cho bảng nhỏ, theo user_id, theo giờ) → hàng nghìn partition, part nhỏ không merge được, insert một batch chạm nhiều partition tạo nhiều part → lỗi "too many parts", query chậm. Quy tắc: số partition nên ở mức hàng chục–vài trăm, **không phải** công cụ tăng tốc chính.
</details>

### Câu 7 — Granule, mark, index_granularity là gì? (Mid)
<details><summary>Đáp án</summary>

**Granule** là đơn vị dữ liệu nhỏ nhất ClickHouse đọc (mặc định 8192 dòng, hoặc giới hạn theo byte với adaptive granularity). **Mark** là con trỏ cho mỗi granule tới vị trí trong file cột đã nén (offset khối nén + offset sau giải nén). Primary index lưu giá trị khoá cho mỗi mark. Tăng `index_granularity` → index nhỏ hơn nhưng đọc thừa nhiều hơn cho truy vấn điểm; giảm → ngược lại. Hiếm khi cần đổi mặc định.
</details>

### Câu 8 — Data skipping index là gì? Khác B-tree index thế nào? (Mid → Senior)
<details><summary>Đáp án</summary>

Index phụ lưu **tóm tắt** của mỗi khối `GRANULARITY` granule: `minmax`, `set(N)` (tập giá trị), `bloom_filter`, `tokenbf_v1`/`ngrambf_v1` (tìm token/chuỗi con), (bản mới có thêm text index, vector index). Khi query, nếu tóm tắt cho thấy khối chắc chắn không chứa giá trị cần tìm thì bỏ qua khối đó. Khác B-tree: **không trỏ tới dòng cụ thể**, chỉ loại trừ khối. Chỉ hiệu quả khi giá trị cần tìm **tập trung** (tương quan với sorting key); nếu phân bố đều khắp bảng, index vô dụng mà còn tốn chi phí kiểm tra (bài 33). Phải `MATERIALIZE INDEX` cho dữ liệu đã có.
</details>

### Câu 9 — LowCardinality, Nullable, codecs ảnh hưởng thế nào? (Mid)
<details><summary>Đáp án</summary>

- **LowCardinality(T)**: mã hoá từ điển, lưu id nhỏ thay giá trị → nhỏ và nhanh với cột < ~10k giá trị khác nhau (country, status, device). Không dùng cho cột cardinality cao.
- **Nullable(T)**: thêm một file null-map, chậm hơn và không dùng được trong sorting key (trừ khi bật `allow_nullable_key`). Tránh nếu giá trị mặc định đủ nghĩa.
- **Codecs**: `LZ4` (mặc định, nhanh), `ZSTD(level)` (nén tốt hơn), codec chuyên dụng `Delta`, `DoubleDelta` (timestamp, counter), `Gorilla` (float), `T64` (số nguyên biên độ nhỏ), ghép chuỗi vd `CODEC(Delta, ZSTD)`.
- Kiểu dữ liệu nhỏ nhất đủ dùng (`UInt8` thay `Int64`, `Date` thay `DateTime` khi không cần giờ) → ít byte, nhanh hơn.
</details>

### Câu 10 — PREWHERE là gì? (Mid)
<details><summary>Đáp án</summary>

Tối ưu riêng của MergeTree: đọc **trước** các cột trong điều kiện `PREWHERE`, lọc ra dòng khớp, rồi mới đọc các cột còn lại chỉ cho những dòng (granule) đó. Giảm I/O mạnh khi điều kiện chọn lọc và các cột còn lại nặng. ClickHouse tự chuyển điều kiện phù hợp từ `WHERE` sang `PREWHERE` (`optimize_move_to_prewhere = 1`), viết tay khi cần kiểm soát.
</details>

---

## B. Họ engine & dữ liệu thay đổi/trùng lặp (câu 11–19)

### Câu 11 — Kể các engine họ MergeTree và khi nào dùng? (Mid)
<details><summary>Đáp án</summary>

- **MergeTree**: mặc định, dữ liệu append-only (event, log).
- **ReplacingMergeTree(ver[, is_deleted])**: giữ bản mới nhất theo sorting key khi merge — dữ liệu dạng "trạng thái hiện tại" (đơn hàng, profile) đồng bộ từ OLTP/CDC.
- **SummingMergeTree**: cộng dồn các cột số của dòng cùng khoá khi merge — bảng đếm/tổng đơn giản.
- **AggregatingMergeTree**: lưu *trạng thái aggregate* (`AggregateFunction(uniq, ...)`) và gộp bằng `-Merge` — bảng tổng hợp cho uniq, quantile, avg...
- **CollapsingMergeTree(sign)** / **VersionedCollapsingMergeTree(sign, ver)**: "huỷ" dòng cũ bằng dòng `sign = -1` — cập nhật trạng thái có thể đảo ngược, Versioned an toàn khi chèn không theo thứ tự.
- Tiền tố **Replicated***: bản có replication qua ClickHouse Keeper/ZooKeeper.
</details>

### Câu 12 — ReplacingMergeTree có đảm bảo không trùng không? (Mid → Senior)
<details><summary>Đáp án</summary>

**Không.** Khử trùng chỉ xảy ra khi merge, merge chạy nền vào thời điểm không xác định và chỉ trong cùng partition và cùng shard. Tại thời điểm đọc có thể còn bản trùng. Cách đọc đúng:
- `SELECT ... FINAL` (merge lúc đọc; bản mới đã tối ưu nhiều nhưng vẫn tốn hơn),
- `argMax(col, version) ... GROUP BY key`,
- hoặc `LIMIT 1 BY key` sau `ORDER BY key, version DESC`.
`OPTIMIZE TABLE ... FINAL` ép merge nhưng rất nặng, không dùng thường xuyên trên production. Thiết kế khoá partition sao cho các bản của cùng một khoá luôn rơi vào cùng partition (vd không partition theo `updated_at`).
</details>

### Câu 13 — FINAL hoạt động thế nào, có nên dùng? (Senior)
<details><summary>Đáp án</summary>

`FINAL` khiến ClickHouse thực hiện logic merge của engine (replace/sum/collapse) **trong lúc đọc** cho dữ liệu khớp. Trước đây rất chậm (đơn luồng); các bản mới đọc song song, chỉ áp dụng merge cho khoảng khoá có thể trùng giữa các part, bỏ qua partition chỉ có 1 part (`do_not_merge_across_partitions_select_final`). Dùng được khi lọc hẹp hoặc bảng vừa phải; với bảng rất lớn, cân nhắc `argMax`/MV tổng hợp. Câu trả lời hay: "đo bằng query_log cả hai cách trên dữ liệu thật".
</details>

### Câu 14 — UPDATE/DELETE trong ClickHouse? Mutation là gì? (Mid)
<details><summary>Đáp án</summary>

- `ALTER TABLE t UPDATE/DELETE ... WHERE ...` là **mutation**: chạy nền, bất đồng bộ, **viết lại toàn bộ các part** chứa dòng bị ảnh hưởng → rất nặng, không dùng cho cập nhật lẻ tẻ tần suất cao. Theo dõi trong `system.mutations`, huỷ bằng `KILL MUTATION`.
- **Lightweight DELETE** (`DELETE FROM t WHERE ...`): chỉ đánh dấu dòng bị xoá qua cột ẩn `_row_exists`, query tự lọc; dữ liệu thật dọn khi merge. Nhanh hơn nhiều nhưng không phải miễn phí.
- Các bản rất mới có thêm lightweight UPDATE (dạng "patch part").
- Cách thiết kế chuẩn cho dữ liệu hay đổi: ReplacingMergeTree/CollapsingMergeTree (ghi phiên bản mới thay vì sửa), xoá theo lô bằng `DROP PARTITION` hoặc TTL.
</details>

### Câu 15 — Materialized View trong ClickHouse khác Postgres thế nào? (Mid → Senior)
<details><summary>Đáp án</summary>

MV (incremental) của ClickHouse là **trigger khi INSERT**: mỗi khối dữ liệu chèn vào bảng nguồn được chạy qua câu `SELECT` của MV, kết quả ghi vào **bảng đích** (`TO target`). Hệ quả:
- Không xử lý dữ liệu đã có từ trước → phải backfill (`INSERT INTO target SELECT ...`). `POPULATE` có thể bỏ sót dữ liệu chèn trong lúc populate.
- Chỉ trigger theo bảng **bên trái nhất** trong `FROM`; thay đổi ở bảng JOIN không cập nhật MV.
- Không thấy UPDATE/DELETE/mutation, không thấy merge của bảng nguồn.
- `GROUP BY` trong MV chỉ gộp **trong từng khối insert**; bảng đích (Summing/Aggregating) gộp tiếp khi merge → lúc đọc vẫn phải `sum`/`-Merge` + `GROUP BY`.
- Lỗi trong MV có thể làm INSERT vào bảng nguồn thất bại.
Postgres MV lưu ảnh chụp kết quả, phải `REFRESH` cả khối. ClickHouse cũng có **Refreshable MV** (`REFRESH EVERY ...`) chạy lại toàn bộ query theo lịch — dùng cho tổng hợp cần JOIN hoặc tính lại toàn bộ.
</details>

### Câu 16 — Combinator -State, -Merge, -If, -Array là gì? (Mid)
<details><summary>Đáp án</summary>

Combinator biến đổi một hàm aggregate:
- `-If`: aggregate có điều kiện (`sumIf(x, cond)`, `uniqIf`) — pivot trong 1 lần quét.
- `-State`: trả về **trạng thái trung gian** (vd tập HLL của `uniq`) thay vì kết quả cuối, kiểu `AggregateFunction(...)`.
- `-Merge`: gộp nhiều trạng thái và ra kết quả cuối; `-MergeState` gộp nhưng vẫn giữ dạng trạng thái.
- `-Array`, `-Distinct`, `-OrNull`, `-Resample`, `-ForEach`...
`State/Merge` là nền tảng của AggregatingMergeTree: ta không thể cộng hai số `uniq` của hai ngày để ra uniq của hai ngày, nhưng gộp được hai trạng thái.
</details>

### Câu 17 — Projection là gì? So với MV? (Senior)
<details><summary>Đáp án</summary>

Projection là một bản dữ liệu phụ **nằm trong chính part** của bảng, với thứ tự sắp xếp khác hoặc đã tổng hợp sẵn. Optimizer tự chọn projection khi query phù hợp — không cần đổi query. Luôn nhất quán với bảng gốc (cùng part, cùng merge/mutation). So với MV + bảng đích: projection đơn giản, trong suốt với người dùng, nhưng kém linh hoạt (không JOIN, không đổi engine/TTL riêng, tăng dung lượng và thời gian insert). MV linh hoạt hơn nhưng phải query đúng bảng đích.
</details>

### Câu 18 — TTL dùng để làm gì? (Mid)
<details><summary>Đáp án</summary>

Tự động xử lý dữ liệu theo thời gian ở mức bảng/cột: xoá dòng (`TTL event_date + INTERVAL 90 DAY`), xoá giá trị cột, chuyển part sang volume/disk khác (`TO VOLUME 'cold'` — lưu trữ nóng/lạnh, S3), hoặc **gộp dữ liệu cũ** (`GROUP BY ... SET ...`). Thực hiện khi merge (và theo `merge_with_ttl_timeout`); `ttl_only_drop_parts = 1` giúp xoá nguyên part rẻ hơn khi partition theo thời gian.
</details>

### Câu 19 — Insert dữ liệu thế nào cho đúng? "Too many parts" là gì? (Mid)
<details><summary>Đáp án</summary>

Mỗi INSERT tạo ít nhất một part. Insert nhỏ và dày → số part tăng nhanh hơn tốc độ merge → ClickHouse làm chậm rồi từ chối insert (`TOO_MANY_PARTS`), query cũng chậm vì đọc nhiều part. Thực hành tốt:
- Gom batch lớn (hàng chục nghìn – trăm nghìn dòng), khoảng ≥ 1 giây/insert cho mỗi bảng.
- Dùng `async_insert = 1` (server tự gom) khi client không gom được.
- Ingest qua Kafka engine / ClickPipes / Vector...
- Mỗi batch nên chạm ít partition.
- Insert có tính idempotent: block giống hệt được khử trùng ở bảng Replicated (insert deduplication) → retry an toàn.
</details>

---

## C. Truy vấn: JOIN, subquery, aggregate (câu 20–30)

### Câu 20 — ClickHouse thực thi JOIN thế nào? Vì sao bảng nhỏ đặt bên phải? (Mid → Senior)
<details><summary>Đáp án</summary>

Thuật toán mặc định là **hash join**: nạp toàn bộ bảng **bên phải** vào hash table trong RAM (mỗi luồng / `parallel_hash`), rồi stream bảng trái đi qua. Nên bảng nhỏ (dimension) để bên phải; bảng phải quá lớn → hết RAM. Các thuật toán khác: `grace_hash` (chia bucket ra đĩa), `partial_merge`/`full_sorting_merge` (sort-merge, ít RAM), `direct` (tra trực tiếp vào dictionary/Join engine/EmbeddedRocksDB), `auto`. Các bản mới có thể tự hoán đổi hai bên dựa trên ước lượng kích thước, nhưng vẫn nên viết đúng.
Mẹo: lọc và tổng hợp trước khi JOIN, dùng dictionary cho bảng dimension, cân nhắc denormalize lúc ingest để tránh JOIN lúc query.
</details>

### Câu 21 — ANY vs ALL JOIN, SEMI/ANTI JOIN, ASOF JOIN? (Mid)
<details><summary>Đáp án</summary>

- `ALL` (mặc định): chuẩn SQL, mọi dòng khớp đều xuất hiện (có thể nhân bản).
- `ANY`: mỗi dòng trái lấy tối đa một dòng phải khớp (bất kỳ) → không nhân bản.
- `SEMI`: giữ dòng trái có khớp (như `EXISTS`); `ANTI`: giữ dòng trái không khớp (như `NOT EXISTS`).
- `ASOF`: khớp theo khoá bằng nhau + **một** điều kiện bất đẳng thức, lấy dòng gần nhất (giá tại thời điểm, tỷ giá gần nhất, sự kiện trước đó).
</details>

### Câu 22 — join_use_nulls là gì? Bẫy gì? (Mid)
<details><summary>Đáp án</summary>

Mặc định `join_use_nulls = 0`: cột của bên không khớp trong OUTER JOIN được điền **giá trị mặc định** của kiểu (0, '', 1970-01-01) thay vì NULL. Bẫy: `WHERE right.col IS NULL` không bao giờ đúng; `avg`/`count(col)` tính cả các số 0 giả; không phân biệt được 0 thật với "không khớp". Bật `join_use_nulls = 1` để có hành vi chuẩn SQL (cột thành Nullable, chậm hơn chút), hoặc dùng `ANTI JOIN` cho bài "không có".
</details>

### Câu 23 — Distributed table, GLOBAL IN / GLOBAL JOIN? (Senior)
<details><summary>Đáp án</summary>

Bảng `Distributed` không lưu dữ liệu, là lớp định tuyến tới các bảng local trên các shard: insert được chia theo sharding key, query được gửi tới mọi shard rồi gộp kết quả trung gian ở node khởi tạo. Khi query distributed có `IN (subquery)`/`JOIN` với một bảng distributed khác:
- Thường: mỗi shard tự chạy subquery trên **dữ liệu local** của nó → sai nếu dữ liệu liên quan nằm ở shard khác, và nếu subquery cũng là distributed thì số query tăng theo bình phương số shard.
- `GLOBAL IN/JOIN`: node khởi tạo chạy subquery **một lần**, gửi kết quả (bảng tạm) tới mọi shard → đúng, nhưng tốn băng thông nếu kết quả lớn.
Cách tốt nhất: sharding hai bảng theo **cùng khoá** (vd `user_id`) để JOIN cục bộ (co-located).
</details>

### Câu 24 — Replication trong ClickHouse hoạt động thế nào? (Senior)
<details><summary>Đáp án</summary>

Engine `ReplicatedMergeTree` dùng **ClickHouse Keeper** (hoặc ZooKeeper) để lưu log thao tác (insert part, merge, mutation) và metadata. Replication là **multi-master, bất đồng bộ**: insert vào replica nào cũng được, các replica khác tải part về. Merge được điều phối để các replica tạo ra cùng kết quả. Replication theo bảng, không phải theo server. Sharding (chia dữ liệu) và replication (sao lưu) là hai khái niệm độc lập; cluster thường có N shard × M replica.
</details>

### Câu 25 — WITH (CTE) trong ClickHouse khác Postgres thế nào? (Mid)
<details><summary>Đáp án</summary>

- Có dạng riêng `WITH <biểu thức> AS name` để đặt tên biểu thức/hằng (kể cả scalar subquery — tính một lần).
- Dạng `WITH name AS (subquery)` mặc định được **inline**: tham chiếu bao nhiêu lần thì chạy bấy nhiêu lần (không materialize như Postgres khi dùng ≥ 2 lần) → muốn tính một lần thì dùng bảng tạm/temporary table hoặc viết lại bằng window/`-If` (bài 6).
- `WITH RECURSIVE` có từ 24.4 với analyzer mới.
- Correlated subquery: các bản cũ không hỗ trợ, bản mới hỗ trợ một phần (thử nghiệm) → thói quen tốt là viết lại thành JOIN/aggregate (bài 5).
</details>

### Câu 26 — IN subquery được xử lý thế nào? (Mid)
<details><summary>Đáp án</summary>

Vế phải của `IN (subquery)` được chạy trước và dựng thành **set** trong RAM; nếu cột bên trái thuộc primary key thì set còn được dùng để lọc theo index (bỏ granule). Set rất lớn → tốn RAM (giới hạn bởi `max_rows_in_set`, `max_bytes_in_set`). `IN` thường nhẹ hơn JOIN tương đương vì chỉ lưu khoá. `NOT IN` với NULL **khác Postgres**: mặc định `transform_null_in = 0`, NULL ở vế phải bị bỏ qua khỏi set nên không có bẫy "rỗng toàn bộ" (`2 NOT IN (1, NULL)` trả 1); dòng có NULL ở vế trái thì không khớp `IN`.
</details>

### Câu 27 — uniq, uniqExact, uniqHLL12, uniqCombined khác nhau? (Mid)
<details><summary>Đáp án</summary>

`uniqExact`: chính xác, bộ nhớ tỷ lệ với số giá trị khác nhau. `uniq`: xấp xỉ (adaptive sampling), sai số ~1–2%, nhanh, ít RAM — mặc định nên dùng cho dashboard. `uniqHLL12`: HyperLogLog, sai số lớn hơn, không khuyến nghị. `uniqCombined`: kết hợp mảng → hash set → HLL theo kích thước, chính xác cao hơn `uniq` với RAM cố định. `count(DISTINCT x)` mặc định ánh xạ sang `uniqExact` (setting `count_distinct_implementation`). Tất cả đều có `-State/-Merge` để tổng hợp trước.
</details>

### Câu 28 — quantile vs quantileExact vs quantileTDigest? (Mid)
<details><summary>Đáp án</summary>

`quantile`/`median`: reservoir sampling (mẫu 8192), xấp xỉ, kết quả có thể **khác nhau giữa các lần chạy** — dùng `quantileDeterministic` nếu cần ổn định. `quantileExact`: chính xác, lưu toàn bộ giá trị → tốn RAM. `quantileTDigest`: t-digest, xấp xỉ tốt ở đuôi phân phối (p99), gộp được. `quantileTiming`: tối ưu cho thời gian phản hồi (ms). Dùng `quantiles(0.5, 0.9, 0.99)(x)` để tính nhiều mức trong một lần.
</details>

### Câu 29 — Top-N mỗi nhóm trong ClickHouse có những cách nào? (Mid)
<details><summary>Đáp án</summary>

`ORDER BY ... LIMIT N BY group` (đặc sản ClickHouse, gọn và nhanh), window `row_number()` rồi lọc, `groupArray` + `arraySort` + `arraySlice` rồi `ARRAY JOIN`, `topK(N)(x)` (xấp xỉ, theo tần suất), `argMax` cho N = 1. Bài 45.
</details>

### Câu 30 — Window function trong ClickHouse có gì khác? (Mid)
<details><summary>Đáp án</summary>

Hỗ trợ đầy đủ từ 21.x với cú pháp chuẩn, nhưng:
- `lag/lead` dạng chuẩn ra đời muộn; quen thuộc là `lagInFrame/leadInFrame` — **tôn trọng frame**, nên với frame mặc định (`RANGE UNBOUNDED PRECEDING → CURRENT ROW`) `leadInFrame` không thấy dòng sau (bài 11).
- Giá trị không tồn tại trả **default của kiểu** chứ không phải NULL (trừ khi cột Nullable).
- Window function chạy trên một luồng cho mỗi partition sau khi sắp xếp → `PARTITION BY` nhiều dữ liệu tốn RAM; với bài đơn giản, `GROUP BY` + hàm mảng hoặc `argMax` thường nhanh hơn.
</details>

---

## D. Vận hành & tối ưu (câu 31–40)

### Câu 31 — Đọc EXPLAIN trong ClickHouse? (Mid)
<details><summary>Đáp án</summary>

- `EXPLAIN` / `EXPLAIN PLAN`: các bước (ReadFromMergeTree, Aggregating, Sorting, Join...).
- `EXPLAIN indexes = 1`: số part/granule được chọn sau từng lớp **MinMax → Partition → PrimaryKey → Skip index** — công cụ quan trọng nhất để biết query có tận dụng khoá không.
- `EXPLAIN PIPELINE`: luồng xử lý song song (số luồng).
- `EXPLAIN SYNTAX` / `EXPLAIN QUERY TREE`: query sau khi được viết lại.
- `EXPLAIN ESTIMATE`: ước lượng số dòng/part sẽ đọc.
Đo thực tế bằng `system.query_log` (read_rows, read_bytes, memory_usage, ProfileEvents).
</details>

### Câu 32 — Các bảng system quan trọng? (Mid)
<details><summary>Đáp án</summary>

`system.query_log` (lịch sử query + tài nguyên), `system.processes` (đang chạy; `KILL QUERY`), `system.parts` (part, kích thước, số dòng mỗi partition), `system.columns` (dung lượng nén từng cột), `system.mutations`, `system.merges`, `system.replicas` / `system.replication_queue`, `system.errors`, `system.metrics` / `system.events` / `system.asynchronous_metrics`, `system.dictionaries`, `system.part_log` (lịch sử tạo/merge part).
</details>

### Câu 33 — Query ClickHouse chậm/tốn RAM, bạn xử lý thế nào? (Senior)
<details><summary>Đáp án</summary>

1. Tìm query trong `system.query_log`, xem `read_rows/read_bytes` so với kích thước bảng, `memory_usage`.
2. `EXPLAIN indexes = 1`: có dùng partition/primary key không? Nếu không → đổi điều kiện lọc cho khớp khoá, thêm projection/skip index, hoặc thiết kế lại ORDER BY.
3. Giảm dữ liệu đọc: chỉ chọn cột cần (tránh `SELECT *`), lọc sớm, PREWHERE.
4. GROUP BY cardinality cao / JOIN lớn tốn RAM: lọc/tổng hợp trước JOIN, bảng nhỏ bên phải, dictionary, `grace_hash`, `max_bytes_before_external_group_by` (spill ra đĩa), dùng hàm xấp xỉ.
5. Tính sẵn: MV/AggregatingMergeTree, projection tổng hợp.
6. Kiểm tra số part (too many parts), `FINAL` không cần thiết, kiểu dữ liệu (Nullable, String thay LowCardinality).
</details>

### Câu 34 — Vì sao ClickHouse không hợp với "SELECT * WHERE id = ?" tần suất cao? (Mid)
<details><summary>Đáp án</summary>

Tra một dòng phải đọc ít nhất một granule (8192 dòng) **cho mỗi cột**, giải nén từng cột riêng rồi ghép lại thành dòng; mỗi query có overhead lập kế hoạch và luồng. Một DB row store với B-tree chỉ cần đọc vài trang. ClickHouse xử lý được hàng trăm–nghìn query/giây loại này nếu dữ liệu nằm trong cache, nhưng không phải điểm mạnh; cho key-value lookup cân nhắc dictionary, engine `EmbeddedRocksDB`, hoặc DB khác.
</details>

### Câu 35 — Dictionary là gì, dùng khi nào? (Mid)
<details><summary>Đáp án</summary>

Bảng tra cứu key → thuộc tính được nạp vào RAM từ một nguồn (bảng ClickHouse, Postgres, MySQL, file, HTTP), tự làm mới theo `LIFETIME`. Truy cập bằng `dictGet('db.dict', 'attr', key)` — O(1), không cần dựng hash table mỗi query như JOIN. Layout: `FLAT` (khoá số nhỏ), `HASHED`, `RANGE_HASHED` (thuộc tính theo khoảng thời gian), `IP_TRIE`, `CACHE` (chỉ giữ phần hay dùng). Hợp với dimension nhỏ/vừa, ít thay đổi. Có thể JOIN trực tiếp với dictionary (thuật toán `direct`).
</details>

### Câu 36 — ClickHouse có transaction không? Tính nhất quán? (Senior)
<details><summary>Đáp án</summary>

Không có transaction ACID nhiều câu lệnh như Postgres (có tính năng thử nghiệm cho MergeTree nhưng ít dùng). Một INSERT vào một bảng MergeTree là **atomic theo từng block** (mặc định tới ~1 triệu dòng — `max_insert_block_size`), có thể tạo nhiều part nếu chạm nhiều partition. Insert vào bảng nguồn + MV không atomic cùng nhau. Replication bất đồng bộ → đọc từ replica khác có thể chưa thấy dữ liệu vừa ghi (`select_sequential_consistency`, `insert_quorum` khi cần mạnh hơn). Thiết kế pipeline idempotent (insert deduplication token, ReplacingMergeTree) thay vì dựa vào transaction.
</details>

### Câu 37 — Đồng bộ dữ liệu từ Postgres sang ClickHouse thế nào? (Senior)
<details><summary>Đáp án</summary>

- **Batch ETL**: định kỳ lấy dữ liệu thay đổi (`updated_at > watermark`) rồi insert; đơn giản nhưng trễ và không bắt được DELETE.
- **CDC**: Debezium đọc WAL Postgres (logical decoding) → Kafka → ClickHouse (Kafka engine + MV, hoặc connector); bên ClickHouse dùng `ReplacingMergeTree(version, is_deleted)` với version là LSN/timestamp để biểu diễn update/delete. Dịch vụ quản lý: ClickPipes, PeerDB, MaterializedPostgreSQL (thử nghiệm).
- Đọc trực tiếp: table function `postgresql(...)` / engine `PostgreSQL` cho bảng nhỏ (dimension) hoặc truy vấn liên hợp.
Điểm cần nêu khi phỏng vấn: thứ tự sự kiện, xử lý delete, khử trùng, backfill lần đầu, schema thay đổi.
</details>

### Câu 38 — Sampling (SAMPLE BY) dùng làm gì? (Mid)
<details><summary>Đáp án</summary>

Khai báo `SAMPLE BY intHash32(user_id)` (biểu thức phải nằm trong primary key) cho phép `SELECT ... SAMPLE 0.1` chỉ đọc ~10% dữ liệu một cách **nhất quán** (cùng user luôn được chọn hoặc không) → ước lượng nhanh cho dashboard, nhân kết quả với `_sample_factor`. Phải thiết kế từ lúc tạo bảng.
</details>

### Câu 39 — So sánh ClickHouse với Postgres trong một câu trả lời phỏng vấn (Mid)
<details><summary>Đáp án</summary>

| | PostgreSQL | ClickHouse |
|---|---|---|
| Loại | Row store, OLTP (đa năng) | Column store, OLAP |
| Ghi | Từng dòng, UPDATE/DELETE rẻ | Batch lớn, UPDATE/DELETE đắt (mutation) |
| Index | B-tree trỏ tới dòng, nhiều loại | Sparse primary index + skip index |
| Khoá chính | Duy nhất | Không đảm bảo duy nhất |
| Transaction | ACID đầy đủ, MVCC | Insert atomic theo block, không transaction nhiều lệnh |
| JOIN | Mạnh, 3 thuật toán, optimizer chín muồi | Hash join trong RAM là chính, cần viết cẩn thận |
| Quét/tổng hợp tỷ dòng | Chậm | Rất nhanh |
| MV | Ảnh chụp, REFRESH thủ công | Trigger khi insert (incremental) + refreshable MV |
Kết luận: bổ trợ nhau — Postgres làm nguồn sự thật cho nghiệp vụ, ClickHouse cho phân tích/log/metrics.
</details>

### Câu 40 — Thiết kế bảng lưu event clickstream 1 tỷ dòng/ngày (Senior — câu hỏi mở)
<details><summary>Đáp án</summary>

Ý chính cần trình bày:
- **Engine**: `MergeTree` (Replicated + Distributed nếu nhiều node), sharding theo `cityHash64(user_id)` để các phân tích theo user chạy cục bộ.
- **Partition**: theo ngày hoặc tháng tuỳ retention (1 tỷ dòng/ngày → theo ngày hợp lý), TTL xoá/chuyển sang cold storage sau N ngày.
- **ORDER BY**: theo mẫu truy vấn chính, vd `(event_type, toStartOfHour(event_time), user_id)` hoặc `(project_id, event_date, user_id, event_time)`; projection cho mẫu truy vấn thứ hai.
- **Kiểu dữ liệu**: LowCardinality cho cột ít giá trị, tránh Nullable, `DateTime` (hoặc `DateTime64` nếu cần ms) với `CODEC(Delta, ZSTD)`, JSON thuộc tính động bằng kiểu `JSON`/`Map` hoặc tách cột hay dùng.
- **Ingest**: Kafka → Kafka engine/MV hoặc ClickPipes, batch lớn, idempotent.
- **Tính sẵn**: MV vào AggregatingMergeTree cho DAU/doanh thu theo giờ/ngày; dashboard đọc bảng tổng hợp.
- **Vận hành**: giám sát số part, merge, replication lag, query_log; giới hạn tài nguyên theo user (`max_memory_usage`, quotas).
</details>
