# python-sql-exercises

Bài tập luyện Python và SQL (PostgreSQL, ClickHouse).

## Cấu trúc

```
python/
  python_100_exercises/               100 bài Python (list/dict/set → OOP → thuật toán)
    questions.md                      đề bài
    mock_data.py                      dữ liệu mẫu dùng chung
    part1_basics_list_dict_set.py     bài 1–20
    part2_aggregation_with_dict.py    bài 21–40
    part3_datetime_sorting_window.py  bài 41–60
    part4_functions_oop/              bài 61–80 (main.py, models.py, utils.py)
    part5_algorithms_data_structures.py  bài 81–100

sql/
  postgresql/                         SQL cơ bản (PostgreSQL)
    questions.md
    answers.sql
  clickhouse_100_exercises/           100 bài SQL trên ClickHouse
    questions.md
    00_schema_and_seed_data.sql       tạo database `shop` + sinh dữ liệu mẫu (chạy đầu tiên)
    01_aggregation.sql                chủ đề 1 — bài 1–12
    02_window_functions.sql           chủ đề 2 — bài 13–26
    03_join_asof.sql                  chủ đề 3 — bài 27–38
    04_array_nested.sql               chủ đề 4 — bài 39–50
    05_time_series.sql                chủ đề 5 — bài 51–62
    06_string_regex_json_url.sql      chủ đề 6 — bài 63–74
    07_aggregate_state_mv_dedup.sql   chủ đề 7 — bài 75–86 (tạo thêm bảng demo, thêm projection vào events)
    08_advanced_analytics.sql         chủ đề 8 — bài 87–100
  postgresql_interview/               80 bài PostgreSQL + 50 câu lý thuyết phỏng vấn
    theory.md                         lý thuyết (SQL nền tảng, subquery/CTE/window, index, MVCC/transaction, vận hành)
    questions.md                      đề bài thực hành
    00_schema_and_seed_data.sql       tạo schema `shop` + dữ liệu mẫu (chạy đầu tiên, PostgreSQL 14+)
    01_subquery.sql                   chủ đề 1 — bài 1–10
    02_cte_recursive.sql              chủ đề 2 — bài 11–20
    03_window_functions.sql           chủ đề 3 — bài 21–34
    04_join_set_operations.sql        chủ đề 4 — bài 35–42
    05_gaps_islands_time_series.sql   chủ đề 5 — bài 43–50
    06_advanced_aggregation.sql       chủ đề 6 — bài 51–58
    07_dml_index_optimization.sql     chủ đề 7 — bài 59–66
    08_interview_classics.sql         chủ đề 8 — bài 67–80
  clickhouse_interview/               55 bài ClickHouse + 40 câu lý thuyết phỏng vấn (dùng database `shop` ở trên)
    theory.md                         lý thuyết (kiến trúc MergeTree, engine, JOIN/MV, vận hành)
    questions.md                      đề bài thực hành
    01_subquery_cte.sql               chủ đề 1 — bài 1–10
    02_window_functions.sql           chủ đề 2 — bài 11–22
    03_join_execution.sql             chủ đề 3 — bài 23–30
    04_table_design_performance.sql   chủ đề 4 — bài 31–42 (tạo thêm bảng thử nghiệm)
    05_interview_classics.sql         chủ đề 5 — bài 43–55
```

## Chạy

- Python: `cd python/python_100_exercises && python part1_basics_list_dict_set.py`
- ClickHouse: chạy `00_schema_and_seed_data.sql` trước, sau đó chạy từng file theo chủ đề.
- PostgreSQL (bộ phỏng vấn): `psql -d <db> -f sql/postgresql_interview/00_schema_and_seed_data.sql`, rồi `SET search_path TO shop;` và làm bài trong các file `01_...`–`08_...` (đề đã chép sẵn dạng comment).
- ClickHouse (bộ phỏng vấn): cần database `shop` từ `clickhouse_100_exercises/00_schema_and_seed_data.sql`, sau đó làm bài trong `clickhouse_interview/01_...`–`05_...`.
