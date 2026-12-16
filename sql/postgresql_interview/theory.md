# Lý thuyết PostgreSQL / SQL — Câu hỏi phỏng vấn

> 50 câu hỏi hay gặp khi phỏng vấn Data Engineer / Data Analyst / Backend, chia theo nhóm. Mỗi câu có **mức độ** (Junior / Mid / Senior) và đáp án gợi ý được ẩn trong mục "Đáp án" — hãy tự trả lời thành tiếng trước khi mở.
>
> Mẹo trả lời phỏng vấn: **định nghĩa ngắn → ví dụ → khi nào dùng / đánh đổi**. Nếu có thể, liên hệ với bài thực hành tương ứng trong `questions.md`.

---

## A. SQL nền tảng (câu 1–12)

### Câu 1 — Thứ tự thực thi logic của một câu SELECT? (Junior)
<details><summary>Đáp án</summary>

`FROM` (+ `JOIN`) → `WHERE` → `GROUP BY` → `HAVING` → *window functions* → `SELECT` (tính biểu thức, alias) → `DISTINCT` → `ORDER BY` → `LIMIT/OFFSET`.

Hệ quả thường bị hỏi:
- Không dùng được alias của `SELECT` trong `WHERE` (Postgres cho phép dùng alias trong `ORDER BY`, và trong `GROUP BY` nhưng không phải chuẩn SQL).
- Không lọc được window function trong `WHERE`/`HAVING` → phải bọc subquery/CTE (bài 22).
- `WHERE` lọc trước khi gom nhóm, `HAVING` lọc sau.

Đây là thứ tự *logic*; planner có thể thực thi khác miễn kết quả giống nhau (vd đẩy điều kiện xuống sớm).
</details>

### Câu 2 — WHERE khác HAVING thế nào? (Junior)
<details><summary>Đáp án</summary>

`WHERE` lọc **dòng** trước khi gom nhóm, không dùng được aggregate. `HAVING` lọc **nhóm** sau `GROUP BY`, dùng được aggregate. Điều kiện không cần aggregate nên đặt ở `WHERE` để giảm số dòng phải gom (planner Postgres cũng tự đẩy những điều kiện như vậy từ HAVING xuống).
</details>

### Câu 3 — Các loại JOIN? Khác nhau giữa LEFT JOIN và LEFT JOIN + điều kiện ở WHERE? (Junior)
<details><summary>Đáp án</summary>

`INNER` (chỉ dòng khớp), `LEFT/RIGHT` (giữ toàn bộ một bên, bên kia `NULL` nếu không khớp), `FULL` (giữ cả hai), `CROSS` (tích Descartes), *self join* (bảng join với chính nó), *semi join* (`EXISTS`/`IN`, chỉ kiểm tra tồn tại, không nhân dòng), *anti join* (`NOT EXISTS`).

Đặt điều kiện lên bảng bên phải ở `WHERE` (vd `WHERE o.status = 'cancelled'`) sẽ loại các dòng `NULL` → LEFT JOIN thành INNER JOIN. Muốn giữ dòng không khớp thì đặt ở `ON` (bài 36).
</details>

### Câu 4 — NULL hoạt động thế nào trong so sánh, aggregate, NOT IN? (Junior → Mid)
<details><summary>Đáp án</summary>

- SQL dùng logic 3 giá trị: TRUE / FALSE / UNKNOWN. `NULL = NULL` là UNKNOWN, `WHERE` chỉ giữ TRUE. Dùng `IS NULL`, `IS DISTINCT FROM`.
- Aggregate bỏ qua `NULL` (trừ `COUNT(*)`). `AVG(col)` chia cho số dòng khác NULL. `SUM` của tập toàn NULL là `NULL` chứ không phải 0.
- `x NOT IN (subquery)` mà subquery có 1 giá trị `NULL` → không trả dòng nào. Dùng `NOT EXISTS` (bài 4).
- `GROUP BY`, `DISTINCT`, `UNION` coi các `NULL` là bằng nhau (cùng nhóm).
- Trong `ORDER BY`, Postgres mặc định `NULLS LAST` khi ASC, `NULLS FIRST` khi DESC.
</details>

### Câu 5 — COUNT(*), COUNT(1), COUNT(col), COUNT(DISTINCT col)? (Junior)
<details><summary>Đáp án</summary>

`COUNT(*)` và `COUNT(1)` đếm mọi dòng (như nhau về hiệu năng trong Postgres; `COUNT(*)` là cách viết chuẩn). `COUNT(col)` đếm dòng có `col IS NOT NULL`. `COUNT(DISTINCT col)` đếm giá trị khác nhau không tính NULL. Khi LEFT JOIN, đếm số dòng khớp phải dùng `COUNT(right.id)` (bài 8).
</details>

### Câu 6 — UNION vs UNION ALL? INTERSECT, EXCEPT? (Junior)
<details><summary>Đáp án</summary>

`UNION` gộp và **khử trùng** (cần sort hoặc hash → tốn chi phí), `UNION ALL` gộp giữ nguyên. Mặc định nên dùng `UNION ALL` nếu biết không trùng hoặc không cần khử. `INTERSECT` lấy phần chung, `EXCEPT` lấy phần có ở tập 1 mà không có ở tập 2 (cả hai mặc định khử trùng, có bản `ALL`). Yêu cầu: cùng số cột, kiểu tương thích; tên cột lấy từ query đầu.
</details>

### Câu 7 — DELETE vs TRUNCATE vs DROP? (Junior)
<details><summary>Đáp án</summary>

- `DELETE`: xoá theo điều kiện, từng dòng, ghi WAL, kích hoạt trigger, để lại dead tuple cần VACUUM, rollback được.
- `TRUNCATE`: xoá toàn bộ bảng rất nhanh (bỏ file dữ liệu cũ), không quét từng dòng, không kích hoạt trigger `ON DELETE` dòng, reset sequence nếu có `RESTART IDENTITY`. **Trong Postgres TRUNCATE vẫn rollback được** trong transaction (khác MySQL/Oracle). Lấy lock `ACCESS EXCLUSIVE`.
- `DROP`: xoá cả cấu trúc bảng, index, quyền.
</details>

### Câu 8 — PRIMARY KEY vs UNIQUE? Các loại constraint? (Junior)
<details><summary>Đáp án</summary>

PK = `UNIQUE + NOT NULL`, mỗi bảng tối đa 1 PK; UNIQUE cho phép nhiều NULL (mặc định NULL không bằng nhau; PG15 có `UNIQUE NULLS NOT DISTINCT`). Cả hai đều tự tạo unique B-tree index. Constraint khác: `NOT NULL`, `CHECK`, `FOREIGN KEY` (kèm `ON DELETE CASCADE/SET NULL/RESTRICT`), `EXCLUDE` (vd chống chồng lấn khoảng thời gian đặt phòng). Lưu ý: Postgres **không** tự tạo index cho cột khoá ngoại phía con — nên tạo để JOIN và DELETE bảng cha nhanh.
</details>

### Câu 9 — Chuẩn hoá 1NF, 2NF, 3NF, BCNF? Khi nào denormalize? (Mid)
<details><summary>Đáp án</summary>

- 1NF: giá trị nguyên tử, không nhóm lặp.
- 2NF: 1NF + mọi cột không khoá phụ thuộc **toàn bộ** khoá (không phụ thuộc một phần khoá ghép). Vd `order_details(order_id, product_id, product_name)` vi phạm vì `product_name` chỉ phụ thuộc `product_id`.
- 3NF: 2NF + không có phụ thuộc bắc cầu (cột không khoá phụ thuộc cột không khoá khác). Vd lưu `city` và `city_population` trong `customers`.
- BCNF: mọi phụ thuộc hàm X → Y thì X là siêu khoá.

Denormalize khi đọc nhiều hơn ghi rất nhiều, cần tránh JOIN tốn kém (data warehouse, star schema, bảng báo cáo), chấp nhận chi phí đồng bộ dữ liệu. `order_details.unit_price` lưu giá tại thời điểm bán là ví dụ "lặp có chủ đích" vì giá sản phẩm thay đổi theo thời gian.
</details>

### Câu 10 — OLTP vs OLAP? Postgres phù hợp với cái nào? (Mid)
<details><summary>Đáp án</summary>

OLTP: nhiều giao dịch nhỏ, đọc/ghi theo khoá, cần ACID, schema chuẩn hoá, lưu theo dòng (row store) → Postgres, MySQL. OLAP: ít truy vấn nhưng quét/tổng hợp hàng triệu–tỷ dòng trên ít cột, ghi theo batch → column store (ClickHouse, BigQuery, Redshift). Postgres làm OLAP được ở quy mô vừa (partitioning, BRIN, parallel query, materialized view) nhưng sẽ thua column store khi dữ liệu lớn.
</details>

### Câu 11 — TIMESTAMP vs TIMESTAMPTZ? (Mid)
<details><summary>Đáp án</summary>

`TIMESTAMPTZ` **không** lưu múi giờ: nó quy đổi về UTC khi lưu và hiển thị theo `TimeZone` của session. `TIMESTAMP` (without time zone) lưu nguyên giá trị "đồng hồ treo tường", không biết múi giờ. Khuyến nghị dùng `TIMESTAMPTZ` cho thời điểm sự kiện. Bẫy: `date_trunc('day', ts_tz)` và `ts_tz::date` phụ thuộc múi giờ của session → báo cáo theo ngày có thể lệch nếu server để UTC mà nghiệp vụ dùng giờ Việt Nam (`AT TIME ZONE 'Asia/Ho_Chi_Minh'`).
</details>

### Câu 12 — NUMERIC vs REAL/DOUBLE? (Junior)
<details><summary>Đáp án</summary>

`NUMERIC(p,s)` là số thập phân chính xác — dùng cho tiền. `REAL`/`DOUBLE PRECISION` là số thực dấu phẩy động nhị phân, nhanh nhưng sai số (`0.1 + 0.2 <> 0.3`). Chú ý chia số nguyên: `5 / 2 = 2` trong Postgres → viết `5.0 / 2` hoặc ép kiểu.
</details>

---

## B. Subquery, CTE, Window Function (câu 13–24)

### Câu 13 — Subquery có những loại nào? (Junior)
<details><summary>Đáp án</summary>

- **Scalar subquery**: trả 1 giá trị, dùng trong `SELECT`/`WHERE` (bài 1). Trả > 1 dòng → lỗi.
- **Row/table subquery** trong `IN`, `EXISTS`, `ANY/ALL` (bài 3–5).
- **Derived table**: subquery trong `FROM`, bắt buộc alias (bài 6).
- **Correlated subquery**: tham chiếu cột của query ngoài, về logic chạy lại cho từng dòng ngoài (bài 2, 7).
- **LATERAL**: subquery trong `FROM` được tham chiếu bảng đứng trước (bài 9).
</details>

### Câu 14 — IN vs EXISTS vs JOIN, cái nào nhanh hơn? (Mid)
<details><summary>Đáp án</summary>

Trong Postgres hiện đại, `IN (subquery)` và `EXISTS` thường được planner chuyển thành **semi join** nên hiệu năng tương đương. Khác biệt chính về **ngữ nghĩa**:
- `JOIN` có thể nhân bản dòng nếu bên phải có nhiều dòng khớp → phải `DISTINCT`, còn semi join thì không.
- `NOT IN` hỏng khi có `NULL`, và khó tối ưu thành anti join; `NOT EXISTS` an toàn và được chuyển thành **anti join**.
Câu trả lời tốt: "phụ thuộc planner, hãy xem `EXPLAIN`; về mặt đúng đắn ưu tiên `EXISTS`/`NOT EXISTS`".
</details>

### Câu 15 — CTE là gì? CTE có nhanh hơn subquery không? (Mid)
<details><summary>Đáp án</summary>

CTE (`WITH ...`) là truy vấn con được đặt tên, giúp tách logic thành từng bước dễ đọc và dùng lại. Về hiệu năng:
- Trước PG12: mọi CTE bị **materialize** (tính một lần, lưu tạm) và là "optimization fence" — điều kiện ngoài không đẩy vào được.
- Từ PG12: CTE không đệ quy, không có side-effect, chỉ được tham chiếu **1 lần** sẽ được inline như subquery. Tham chiếu ≥ 2 lần thì mặc định materialize. Có thể ép bằng `AS MATERIALIZED` / `AS NOT MATERIALIZED` (bài 18).
Vì vậy CTE không tự động nhanh hơn; nó chủ yếu giúp code dễ đọc. Materialize có lợi khi CTE đắt và dùng nhiều lần, có hại khi chặn pushdown của filter chọn lọc.
</details>

### Câu 16 — Recursive CTE hoạt động thế nào? Rủi ro? (Mid)
<details><summary>Đáp án</summary>

Gồm phần **anchor** (chạy 1 lần) `UNION [ALL]` phần **đệ quy** tham chiếu chính CTE. Postgres lặp: lấy kết quả vòng trước ("working table") làm đầu vào cho vòng sau cho tới khi vòng đó trả 0 dòng. Dùng cho cây/đồ thị (sơ đồ tổ chức, danh mục cha-con, BOM), sinh dãy số/ngày (bài 13–17).

Rủi ro: lặp vô hạn khi dữ liệu có chu trình hoặc thiếu điều kiện dừng. Cách phòng: mang theo mảng path và kiểm tra `NOT id = ANY(path)`, giới hạn độ sâu (`WHERE level < 20`), hoặc mệnh đề `CYCLE` (PG14+). `UNION` (không ALL) khử trùng giữa các vòng cũng giúp dừng khi gặp lại dòng đã có.
</details>

### Câu 17 — Window function khác GROUP BY thế nào? (Junior)
<details><summary>Đáp án</summary>

`GROUP BY` gộp nhiều dòng thành một dòng mỗi nhóm. Window function tính giá trị trên một "cửa sổ" các dòng liên quan nhưng **giữ nguyên số dòng** — mỗi dòng vẫn còn và có thêm cột tính toán (bài 31). Cú pháp `func() OVER (PARTITION BY ... ORDER BY ... frame)`. Window chạy sau `WHERE/GROUP BY/HAVING`, nên có thể bọc aggregate: `SUM(SUM(x)) OVER ()`.
</details>

### Câu 18 — ROW_NUMBER, RANK, DENSE_RANK khác nhau? (Junior)
<details><summary>Đáp án</summary>

Với lương 100, 90, 90, 80: `ROW_NUMBER` = 1,2,3,4 (luôn duy nhất, đồng hạng thì thứ tự tuỳ ý nếu không có tiêu chí phá hoà); `RANK` = 1,2,2,4 (bỏ số); `DENSE_RANK` = 1,2,2,3 (không bỏ số). "Top 3 người" → `ROW_NUMBER`; "top 3 mức lương" → `DENSE_RANK`; "xếp hạng thi đấu" → `RANK` (bài 21, 69).
</details>

### Câu 19 — Frame của window: ROWS vs RANGE vs GROUPS? Frame mặc định? (Mid → Senior)
<details><summary>Đáp án</summary>

- Không có `ORDER BY` trong `OVER`: frame là toàn bộ partition.
- Có `ORDER BY`: mặc định `RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW` — **bao gồm cả các dòng đồng hạng (peers)** với dòng hiện tại. Đó là lý do running total "nhảy cóc" khi có giá trị `ORDER BY` trùng, và `LAST_VALUE` trả về dòng hiện tại (bài 27).
- `ROWS`: đếm theo vị trí vật lý. `RANGE` với offset (`INTERVAL '6 days' PRECEDING`): theo giá trị cột sắp xếp (bài 26). `GROUPS`: theo số nhóm đồng hạng.
- Có thể loại trừ: `EXCLUDE CURRENT ROW / TIES / GROUP`.
</details>

### Câu 20 — LAG/LEAD dùng để làm gì? (Junior)
<details><summary>Đáp án</summary>

Lấy giá trị của dòng trước/sau trong cùng partition theo thứ tự: tính MoM, khoảng cách giữa 2 sự kiện, phát hiện thay đổi trạng thái, gaps & islands. `LAG(col, offset, default)`. Không phụ thuộc frame (khác `FIRST_VALUE/LAST_VALUE/NTH_VALUE`).
</details>

### Câu 21 — Bài toán "Gaps and Islands" là gì, giải thế nào? (Mid → Senior)
<details><summary>Đáp án</summary>

Tìm các đoạn liên tiếp ("đảo") và khoảng trống trong chuỗi giá trị có thứ tự (ngày đăng nhập liên tiếp, dải id liên tục, trạng thái kéo dài). Hai kỹ thuật:
1. **Hiệu với ROW_NUMBER**: `value - ROW_NUMBER() OVER (ORDER BY value)` không đổi trong một chuỗi liên tiếp → dùng làm khoá nhóm (bài 43, 47).
2. **Cờ bắt đầu + cumulative sum**: đánh dấu `1` khi dòng bắt đầu đảo mới (dùng `LAG` so sánh khoảng cách > ngưỡng), `SUM(flag) OVER (ORDER BY ...)` ra id của đảo (bài 46). Linh hoạt hơn vì ngưỡng tuỳ ý.
</details>

### Câu 22 — Top-N mỗi nhóm có những cách nào? (Mid)
<details><summary>Đáp án</summary>

1. `ROW_NUMBER()/DENSE_RANK()` trong subquery, lọc `rn <= N` — tổng quát nhất.
2. `LATERAL (... ORDER BY ... LIMIT N)` — nhanh nhất khi có index phù hợp và số nhóm ít (bài 9).
3. `DISTINCT ON` cho N = 1 (bài 34).
4. Correlated subquery `WHERE (SELECT COUNT(*) FROM t t2 WHERE t2.grp = t.grp AND t2.val > t.val) < N` — cách cũ, chậm.
</details>

### Câu 23 — DISTINCT ON là gì? (Mid)
<details><summary>Đáp án</summary>

Cú pháp riêng của Postgres: giữ **dòng đầu tiên** của mỗi nhóm giá trị trong `DISTINCT ON (...)`, "đầu tiên" theo `ORDER BY` (bắt buộc bắt đầu bằng các biểu thức trong `DISTINCT ON`). Gọn cho bài "bản ghi mới nhất mỗi khoá". Không chuẩn SQL, không mang sang DB khác được.
</details>

### Câu 24 — Correlated subquery có chậm không? Làm sao viết lại? (Mid)
<details><summary>Đáp án</summary>

Về logic nó chạy lại cho mỗi dòng ngoài (nested loop) → O(n·m) nếu không có index. Planner chuyển được `EXISTS/IN` thành semi join, nhưng scalar correlated subquery trong `SELECT` thường vẫn là SubPlan chạy từng dòng. Viết lại: pre-aggregate trong CTE rồi JOIN, dùng window function (bài 7), hoặc `LATERAL` có index.
</details>

---

## C. Index & Query Plan (câu 25–36)

### Câu 25 — Index là gì? Đánh đổi? (Junior)
<details><summary>Đáp án</summary>

Cấu trúc dữ liệu phụ (mặc định B-tree) giúp tìm dòng mà không quét toàn bảng. Đánh đổi: tốn dung lượng, làm chậm `INSERT/UPDATE/DELETE` (phải cập nhật mọi index), có thể làm mất HOT update, planner phải cân nhắc thêm. Không phải cột nào cũng nên đánh index.
</details>

### Câu 26 — Các loại index trong Postgres và khi nào dùng? (Mid)
<details><summary>Đáp án</summary>

- **B-tree** (mặc định): `=`, `<`, `>`, `BETWEEN`, `ORDER BY`, `LIKE 'abc%'` (với collation C hoặc `text_pattern_ops`).
- **Hash**: chỉ `=`; ít khi tốt hơn B-tree.
- **GIN**: giá trị chứa nhiều phần tử — `jsonb` (`@>`), mảng, full-text search, `pg_trgm` cho `LIKE '%abc%'`.
- **GiST / SP-GiST**: dữ liệu hình học, khoảng (`tsrange`), nearest-neighbour, exclusion constraint.
- **BRIN**: bảng rất lớn mà cột có tương quan với thứ tự vật lý (timestamp của log ghi tuần tự) — index cực nhỏ, lưu min/max theo khối trang.
</details>

### Câu 27 — Index nhiều cột: thứ tự cột quan trọng thế nào? (Mid)
<details><summary>Đáp án</summary>

B-tree `(a, b, c)` sắp xếp theo a, rồi b, rồi c. Hiệu quả nhất khi điều kiện dùng **tiền tố trái** (`a`, `a,b`, `a,b,c`). Lọc chỉ theo `b` thường không dùng được hiệu quả (PG18 có skip scan cho một số trường hợp). Quy tắc: cột so sánh bằng `=` đặt trước, cột khoảng/sắp xếp đặt sau; ví dụ `orders(customer_id, order_date DESC)` phục vụ "đơn gần nhất của khách X" (bài 62). Độ chọn lọc chỉ là tiêu chí phụ.
</details>

### Câu 28 — Covering index, Index Only Scan, INCLUDE? (Mid → Senior)
<details><summary>Đáp án</summary>

Nếu index chứa đủ mọi cột query cần, Postgres có thể trả kết quả chỉ từ index (**Index Only Scan**) mà không đọc bảng (heap). `INCLUDE (cols)` thêm cột vào lá của index mà không tham gia khoá sắp xếp. Điều kiện: trang heap phải được đánh dấu *all-visible* trong visibility map (do VACUUM cập nhật) — nếu không phải kiểm tra heap, thấy ở `Heap Fetches` (bài 64).
</details>

### Câu 29 — Partial index và expression index? (Mid)
<details><summary>Đáp án</summary>

- **Partial**: `CREATE INDEX ... WHERE status = 'pending'` — chỉ đánh index tập con, nhỏ và nhanh; dùng được khi `WHERE` của query hàm ý điều kiện của index. Cũng dùng cho unique có điều kiện (`UNIQUE ... WHERE deleted_at IS NULL`).
- **Expression**: `CREATE INDEX ON customers (lower(email))` — query phải dùng đúng biểu thức đó (bài 63).
</details>

### Câu 30 — Khi nào index không được dùng? (Mid)
<details><summary>Đáp án</summary>

- Bọc hàm/ép kiểu lên cột: `WHERE date(order_date) = ...`, `WHERE col::text = ...` (không sargable).
- `LIKE '%abc'` với B-tree.
- Kiểu dữ liệu không khớp (so sánh bigint với numeric).
- Độ chọn lọc thấp: lấy phần lớn bảng thì Seq Scan rẻ hơn.
- Thống kê cũ → ước lượng sai (chạy `ANALYZE`).
- Bảng quá nhỏ.
- `OR` giữa các cột khác nhau (có thể BitmapOr nếu mỗi cột có index).
- Thứ tự cột của index nhiều cột không khớp.
</details>

### Câu 31 — Đọc EXPLAIN / EXPLAIN ANALYZE thế nào? (Mid)
<details><summary>Đáp án</summary>

`EXPLAIN` cho kế hoạch dự kiến với `cost=startup..total`, `rows` ước lượng, `width`. `EXPLAIN ANALYZE` **chạy thật** và thêm `actual time`, `actual rows`, `loops` (cẩn thận với câu lệnh ghi — bọc trong transaction rồi ROLLBACK). `BUFFERS` cho biết số trang đọc từ cache (`shared hit`) và từ đĩa (`read`).

Đọc từ trong (node thụt sâu nhất) ra ngoài. Dấu hiệu xấu: `rows` ước lượng lệch `actual rows` hàng chục lần (thống kê sai), Seq Scan trên bảng lớn với filter chọn lọc, `Sort Method: external merge Disk` (thiếu `work_mem`), Nested Loop với vòng ngoài rất nhiều dòng, `Rows Removed by Filter` lớn.
</details>

### Câu 32 — Seq Scan, Index Scan, Index Only Scan, Bitmap Heap Scan? (Mid)
<details><summary>Đáp án</summary>

- **Seq Scan**: đọc toàn bảng tuần tự.
- **Index Scan**: duyệt index, với mỗi entry nhảy vào heap — tốt khi lấy ít dòng; đọc ngẫu nhiên.
- **Index Only Scan**: không cần heap (câu 28).
- **Bitmap Index Scan → Bitmap Heap Scan**: gom các vị trí khớp thành bitmap, sau đó đọc heap theo thứ tự vật lý — hợp với số dòng vừa phải, và kết hợp được nhiều index (BitmapAnd/BitmapOr).
</details>

### Câu 33 — Các thuật toán JOIN của Postgres? (Mid → Senior)
<details><summary>Đáp án</summary>

- **Nested Loop**: với mỗi dòng ngoài, tìm dòng trong (thường qua index). Tốt khi bên ngoài nhỏ. Là thuật toán duy nhất cho điều kiện non-equi không hỗ trợ khác.
- **Hash Join**: dựng hash table từ bảng nhỏ hơn, dò bằng bảng lớn. Tốt cho equi-join không có index, dữ liệu lớn; cần `work_mem` (thiếu thì chia batch ra đĩa).
- **Merge Join**: hai bên đã sắp xếp theo khoá join (do index hoặc sort) rồi trộn. Tốt cho hai tập lớn đã có thứ tự.
</details>

### Câu 34 — Thống kê (statistics) và ANALYZE? (Senior)
<details><summary>Đáp án</summary>

Planner ước lượng số dòng dựa trên `pg_statistic` (xem qua `pg_stats`): tỷ lệ NULL, số giá trị khác nhau, giá trị phổ biến nhất (MCV), histogram. `ANALYZE` (tự chạy bởi autovacuum) lấy mẫu để cập nhật. Ước lượng sai thường do: thống kê cũ sau khi load lớn, cột tương quan nhau (giải bằng `CREATE STATISTICS` mở rộng), điều kiện trên biểu thức. Tăng độ chi tiết: `ALTER TABLE ... ALTER COLUMN ... SET STATISTICS 1000`.
</details>

### Câu 35 — Phân trang OFFSET có vấn đề gì? (Mid)
<details><summary>Đáp án</summary>

`OFFSET n` vẫn phải sinh và bỏ đi n dòng → trang càng sau càng chậm; dữ liệu thay đổi giữa các lần gọi dễ làm lặp/sót dòng. **Keyset pagination**: nhớ khoá của dòng cuối trang trước và lọc `WHERE (order_date, id) < (:d, :id) ORDER BY order_date DESC, id DESC LIMIT 20`, có index phù hợp → mọi trang nhanh như nhau (bài 65). Nhược điểm: không nhảy tới trang bất kỳ.
</details>

### Câu 36 — Vấn đề N+1 query là gì? (Junior → Mid)
<details><summary>Đáp án</summary>

Ứng dụng chạy 1 query lấy danh sách N đối tượng, rồi chạy thêm N query để lấy dữ liệu liên quan cho từng đối tượng → N+1 round-trip. Khắc phục: JOIN, `WHERE id = ANY(:ids)` / `IN (...)` lấy theo lô, eager loading trong ORM, hoặc `LATERAL`/`json_agg` để trả dữ liệu lồng nhau trong 1 query.
</details>

---

## D. Transaction, MVCC, Concurrency (câu 37–44)

### Câu 37 — ACID là gì? (Junior)
<details><summary>Đáp án</summary>

- **Atomicity**: transaction thực hiện trọn vẹn hoặc không gì cả.
- **Consistency**: đưa DB từ trạng thái hợp lệ sang trạng thái hợp lệ (thoả constraint).
- **Isolation**: các transaction đồng thời không thấy trạng thái dở dang của nhau (theo mức isolation).
- **Durability**: commit rồi thì không mất kể cả khi crash — Postgres đảm bảo nhờ WAL được flush xuống đĩa khi commit.
</details>

### Câu 38 — MVCC trong Postgres hoạt động thế nào? (Mid → Senior)
<details><summary>Đáp án</summary>

Multi-Version Concurrency Control: mỗi dòng (tuple) có `xmin` (transaction tạo ra) và `xmax` (transaction xoá/cập nhật). `UPDATE` = tạo phiên bản mới + đánh dấu phiên bản cũ là chết; không ghi đè tại chỗ. Mỗi câu lệnh/transaction đọc theo một **snapshot**, chỉ thấy các phiên bản đã commit trước snapshot đó. Kết quả: **đọc không chặn ghi, ghi không chặn đọc**; chỉ ghi–ghi trên cùng dòng mới chặn nhau. Cái giá: dead tuple tích tụ → cần VACUUM.
</details>

### Câu 39 — VACUUM, autovacuum, bloat, transaction ID wraparound? (Senior)
<details><summary>Đáp án</summary>

- `VACUUM` dọn dead tuple để tái sử dụng chỗ trống (không trả lại dung lượng cho OS, trừ trang cuối), cập nhật visibility map (cho Index Only Scan) và free space map, *freeze* các tuple cũ.
- `VACUUM FULL` viết lại toàn bộ bảng, thu hồi dung lượng nhưng khoá `ACCESS EXCLUSIVE` (thay thế online: `pg_repack`).
- **Bloat**: bảng/index phình to vì dead tuple do autovacuum không theo kịp hoặc bị chặn bởi transaction chạy quá lâu (`idle in transaction`).
- **Wraparound**: transaction ID 32-bit; nếu không freeze kịp, Postgres sẽ dừng nhận ghi để bảo vệ dữ liệu. Autovacuum chống wraparound là việc bắt buộc.
</details>

### Câu 40 — Các mức isolation và hiện tượng bất thường? (Mid → Senior)
<details><summary>Đáp án</summary>

| Mức | Dirty read | Non-repeatable read | Phantom | Serialization anomaly |
|---|---|---|---|---|
| Read Uncommitted (PG coi như Read Committed) | không | có | có | có |
| **Read Committed** (mặc định) | không | có | có | có |
| Repeatable Read | không | không | không (trong PG) | có (vd write skew) |
| Serializable (SSI) | không | không | không | không |

Read Committed: mỗi **câu lệnh** lấy snapshot mới. Repeatable Read: cả **transaction** dùng 1 snapshot; ghi đè dòng đã bị transaction khác sửa → lỗi serialization, ứng dụng phải retry. Serializable: phát hiện xung đột đọc-ghi và huỷ 1 bên (`40001`) — ứng dụng phải có cơ chế retry.

Ví dụ **lost update** ở Read Committed: 2 phiên cùng đọc `stock = 10`, cùng ghi `stock = 9` → mất 1 lần trừ. Sửa: `UPDATE ... SET stock = stock - 1` (atomic), `SELECT ... FOR UPDATE`, hoặc optimistic locking bằng cột version.
</details>

### Câu 41 — Các loại lock hay gặp? SELECT FOR UPDATE, SKIP LOCKED? (Mid → Senior)
<details><summary>Đáp án</summary>

- Row-level: `FOR UPDATE` (khoá để sửa/xoá), `FOR NO KEY UPDATE` (UPDATE thông thường lấy cái này), `FOR SHARE`, `FOR KEY SHARE` (FK check lấy cái này).
- Table-level: từ `ACCESS SHARE` (SELECT) tới `ACCESS EXCLUSIVE` (DROP, TRUNCATE, nhiều ALTER TABLE) — cái sau chặn cả SELECT.
- `FOR UPDATE SKIP LOCKED`: bỏ qua dòng đang bị khoá → xây hàng đợi công việc nhiều worker (bài 66). `NOWAIT`: lỗi ngay thay vì chờ.
- Bẫy vận hành: `ALTER TABLE` cần `ACCESS EXCLUSIVE` phải chờ query dài đang chạy, trong lúc chờ nó chặn mọi query mới → đặt `lock_timeout` khi chạy migration.
</details>

### Câu 42 — Deadlock là gì? Postgres xử lý thế nào? Phòng tránh? (Mid)
<details><summary>Đáp án</summary>

Hai (hoặc nhiều) transaction chờ lock của nhau theo vòng. Postgres phát hiện sau `deadlock_timeout` (mặc định 1s) và huỷ một transaction (lỗi `40P01`). Phòng tránh: luôn khoá tài nguyên theo **cùng một thứ tự** (vd sắp xếp theo id), giữ transaction ngắn, khoá sớm những gì cần (`SELECT ... FOR UPDATE` đầu transaction), retry ở ứng dụng.
</details>

### Câu 43 — WAL là gì? Dùng cho việc gì? (Senior)
<details><summary>Đáp án</summary>

Write-Ahead Log: mọi thay đổi được ghi vào log tuần tự **trước** khi ghi vào file dữ liệu. Commit chỉ cần flush WAL (ghi tuần tự, nhanh). Dùng cho: khôi phục sau crash (replay WAL từ checkpoint), streaming replication (standby nhận WAL), point-in-time recovery (base backup + lưu trữ WAL), logical replication / CDC (Debezium đọc WAL qua logical decoding).
</details>

### Câu 44 — Savepoint là gì? (Mid)
<details><summary>Đáp án</summary>

Điểm đánh dấu trong transaction để rollback một phần: `SAVEPOINT s1; ... ROLLBACK TO SAVEPOINT s1;` mà không huỷ cả transaction. Trong Postgres, một lỗi trong transaction đưa cả transaction vào trạng thái aborted — savepoint là cách "cứu" (nhiều driver dùng savepoint ngầm cho từng câu lệnh). Dùng quá nhiều subtransaction có thể gây vấn đề hiệu năng.
</details>

---

## E. Thiết kế & vận hành (câu 45–50)

### Câu 45 — View vs Materialized View? (Junior → Mid)
<details><summary>Đáp án</summary>

View chỉ là câu truy vấn được đặt tên, chạy lại mỗi lần đọc, luôn mới. Materialized view lưu kết quả vật lý, đọc nhanh nhưng cũ cho tới khi `REFRESH MATERIALIZED VIEW`. `REFRESH ... CONCURRENTLY` không chặn đọc nhưng yêu cầu một unique index trên MV. Postgres không có incremental refresh sẵn (phải tự làm bằng bảng tổng hợp + trigger/job, hoặc extension).
</details>

### Câu 46 — Partitioning trong Postgres? Khi nào nên dùng? (Mid → Senior)
<details><summary>Đáp án</summary>

Declarative partitioning: `PARTITION BY RANGE (order_date)` / `LIST (country)` / `HASH (customer_id)`. Lợi ích: **partition pruning** (chỉ quét partition liên quan), xoá dữ liệu cũ bằng `DROP/DETACH PARTITION` thay vì `DELETE` hàng loạt, VACUUM/index nhỏ hơn. Nên dùng khi bảng rất lớn (hàng trăm triệu dòng) và truy vấn/retention theo một khoá rõ ràng (thường là thời gian). Nhược điểm: unique/PK phải chứa khoá partition, query không lọc theo khoá partition phải quét tất cả, quá nhiều partition làm planning chậm.
</details>

### Câu 47 — JSON vs JSONB? (Mid)
<details><summary>Đáp án</summary>

`JSON` lưu nguyên văn (giữ khoảng trắng, thứ tự khoá, khoá trùng), parse mỗi lần đọc. `JSONB` lưu dạng nhị phân đã parse: ghi chậm hơn chút, đọc/truy vấn nhanh hơn, hỗ trợ index GIN và toán tử `@>`, `?`, `jsonb_path_query`. Gần như luôn chọn `JSONB`. Không nên nhét mọi thứ vào JSONB: cột hay lọc/join nên là cột thường để có thống kê và ràng buộc.
</details>

### Câu 48 — SERIAL vs IDENTITY vs UUID làm khoá chính? (Mid)
<details><summary>Đáp án</summary>

`SERIAL` là cú pháp cũ (sequence + default). `GENERATED ALWAYS AS IDENTITY` là chuẩn SQL, khuyến nghị dùng. Sequence **không** đảm bảo liên tục (rollback hay cache làm "nhảy số"). UUID: sinh được ở client, không lộ số lượng, hợp hệ phân tán; nhưng 16 byte và UUIDv4 ngẫu nhiên làm index B-tree phân mảnh → ưu tiên UUIDv7 (có thứ tự thời gian; PG18 có `uuidv7()`).
</details>

### Câu 49 — Replication và connection pooling? (Senior)
<details><summary>Đáp án</summary>

- **Streaming (physical) replication**: standby nhận WAL, bản sao y hệt cả cluster, dùng cho HA và đọc (read replica). Đồng bộ hoặc bất đồng bộ (có replication lag → đọc từ replica có thể thấy dữ liệu cũ).
- **Logical replication**: publish/subscribe theo bảng, khác phiên bản được, dùng cho migrate, CDC.
- **Pooling**: mỗi connection Postgres là một process (tốn RAM), không nên mở hàng nghìn connection → dùng PgBouncer (transaction pooling). Lưu ý transaction pooling hạn chế session state (SET, advisory lock, prepared statement cũ).
</details>

### Câu 50 — Một query đang chậm trên production, bạn xử lý thế nào? (Mid → Senior)
<details><summary>Đáp án</summary>

1. Xác định: `pg_stat_statements` (query tốn tổng thời gian nhiều nhất, không chỉ chậm nhất), `pg_stat_activity` (đang chạy/chờ lock gì), log `log_min_duration_statement`.
2. Tái hiện với tham số thật, `EXPLAIN (ANALYZE, BUFFERS)`.
3. Tìm nguyên nhân: ước lượng sai (ANALYZE, extended statistics), thiếu index / index không sargable, join order kém, sort/hash tràn đĩa (`work_mem`), bloat, lock contention.
4. Sửa ít rủi ro trước: viết lại query, thêm index (`CREATE INDEX CONCURRENTLY` để không khoá ghi), cập nhật thống kê; sau đó mới tới cấu hình, thiết kế lại (partition, bảng tổng hợp, cache).
5. Đo lại, theo dõi sau khi triển khai.
</details>
