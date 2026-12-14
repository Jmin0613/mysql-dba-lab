# 02. MySQL 인덱스 최적화 실습 — 단일 인덱스

`index_lab.orders`의 `member_id`에 단일 인덱스를 생성했습니다. [기준 측정](../01-baseline/baseline.md)과 동일하게 회원 417의 주문을 조회해 실행 계획과 처리 시간을 비교하고, 조회 결과가 일치하는지 확인했습니다.

## 측정 조건

| 항목 | 내용 |
| --- | --- |
| 실행 환경 | MySQL 8.0.46, MySQL Workbench |
| 조회 대상 | `index_lab.orders` |
| 전체 데이터 | 주문 500,000건 (회원 1,000명, 회원당 500건) |
| 조회 조건 | `member_id = 417` |
| 인덱스 구성 | `order_id` 기본 키, `member_id` 단일 인덱스 |

## 측정 절차

실행 계획과 조회 시간은 기준 측정에서 사용한 [explain.sql](../../01-Baseline/explain.sql)과 [measure-select.sql](../../01-Baseline/measure-select.sql)을 그대로 사용해 측정했습니다.

1. `member_id`에 `idx_orders_member_id` 인덱스를 생성했습니다.
2. 기준 측정과 같은 조회문에 `EXPLAIN`과 `EXPLAIN ANALYZE`를 적용했습니다.
3. 일반 `SELECT`를 6회 실행했습니다. 첫 회는 워밍업으로 제외하고, 나머지 5회의 Workbench Duration과 Fetch 중앙값을 각각 계산했습니다.
4. 6회차 조회 결과를 CSV로 저장하고 기준 측정에서 저장한 CSV와 대조했습니다.

```sql
CREATE INDEX idx_orders_member_id ON index_lab.orders (member_id);
```

```sql
SELECT order_id, member_id, order_status, ordered_at, amount, memo
FROM index_lab.orders
WHERE member_id = 417;
```

## 측정 결과

| 확인 항목 | 결과 |
| --- | --- |
| `EXPLAIN` 접근 유형 | `ref` |
| `EXPLAIN` 선택 인덱스 | `idx_orders_member_id` |
| `EXPLAIN` 예상 행 수 | 500행 |
| `EXPLAIN ANALYZE` 실행 결과 | `Index lookup`, 실제 반환 500행, 반복 1회 |
| 일반 `SELECT` Duration 중앙값 | 0 ms |
| 일반 `SELECT` Fetch 중앙값 | 0 ms |

기준 측정에서는 전체 주문 500,000행을 스캔한 뒤 500행을 반환했습니다. 단일 인덱스를 적용한 뒤에는 `member_id = 417`에 해당하는 주문을 인덱스로 찾아 500행을 반환했습니다.

### 측정 결과 이미지

<details>
<summary> EXPLAIN 실행 계획 보기 </summary>

`type = ref`와 `key = idx_orders_member_id`를 확인했습니다.

![단일 인덱스 적용 후 EXPLAIN 실행 계획](images/single-index-explain.png)

</details>

<details>
<summary> EXPLAIN ANALYZE 실행 결과 보기 </summary>

실행 계획에 `Index lookup`이 표시됐으며, 실제 반환 행 수는 500행이었습니다.

![단일 인덱스 조회의 실제 실행 결과와 반환 행 수](images/single-index-explain-analyze.png)

</details>

<details>
<summary> 일반 SELECT 조회 시간 보기 </summary>

Workbench Action Output의 25번은 워밍업이며, 26~30번이 측정 대상입니다. 측정 5회 모두 Duration과 Fetch가 `0.000 sec`로 표시됐습니다. 표에는 이 표시값을 밀리초 단위로 기록했습니다.

![일반 SELECT 6회의 Workbench Duration과 Fetch](images/single-index-timings.png)
</details>

## 조회 결과 대조

[기준 측정 CSV](../01-baseline/csv/member-417-no-secondary-index.csv)와 [단일 인덱스 적용 후 CSV](csv/member-417-single-index.csv)를 `order_id` 기준으로 대조했습니다. 누락·추가·중복 주문은 각각 0건이었으며, 주문 500건의 6개 컬럼 값이 모두 일치했습니다.
