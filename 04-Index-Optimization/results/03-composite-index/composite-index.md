# 03. MySQL 인덱스 최적화 실습 — 복합 인덱스

회원 417의 취소 주문을 조회하여 `member_id` 단일 인덱스와 `(member_id, order_status)` 복합 인덱스의 실행 계획을 비교했습니다. 회원 417의 전체 주문 500건 중 취소 주문은 25건(5%)이며, 이 상태를 조회 조건으로 사용했습니다.

## 측정 조건

| 항목 | 내용 |
| --- | --- |
| 실행 환경 | MySQL 8.0.46, MySQL Workbench |
| 조회 대상 | `index_lab.orders`, 전체 주문 500,000건 |
| 조회 조건 | `member_id = 417 AND order_status = 'CANCELED'` |
| 적용 전 | 기본 키와 `idx_orders_member_id` 단일 인덱스 |
| 적용 후 | 기존 인덱스를 유지하고 `idx_orders_member_id_order_status` 추가 |

## 측정 절차

1. 단일 인덱스가 있는 상태에서 `EXPLAIN`과 `EXPLAIN ANALYZE`로 취소 주문 조회의 실행 계획을 확인했습니다.
2. `(member_id, order_status)` 복합 인덱스를 생성한 뒤 같은 조회문으로 실행 계획을 다시 확인했습니다.
3. 적용 전후에 일반 `SELECT`를 각각 6회 실행했습니다. 첫 회는 워밍업으로 제외하고, 나머지 5회의 Workbench Duration과 Fetch 중앙값을 기록했습니다.
4. 각 조건의 마지막 조회 결과를 CSV로 저장하고 `order_id`를 기준으로 대조했습니다.

```sql
CREATE INDEX idx_orders_member_id_order_status
ON index_lab.orders (member_id, order_status);
```

```sql
SELECT order_id, member_id, order_status, ordered_at, amount, memo
FROM index_lab.orders
WHERE member_id = 417
  AND order_status = 'CANCELED';
```

## 측정 결과

| 비교 항목 | 복합 인덱스 적용 전 | 복합 인덱스 적용 후 |
| --- | --- | --- |
| 접근 유형 (`EXPLAIN`) | `ref` | `ref` |
| 선택된 인덱스 | `idx_orders_member_id` | `idx_orders_member_id_order_status` |
| 인덱스 조회 단계의 예상 행 수 (`EXPLAIN`의 `rows`) | 500행 | 25행 |
| 인덱스 조회 단계의 실제 반환 행 수 (`EXPLAIN ANALYZE`) | 500행 | 25행 |
| 주문 상태 필터 | 인덱스 조회 후 별도 필터 적용 | 복합 인덱스 조회 조건에 포함 |
| 최종 반환 행 수 | 25행 | 25행 |
| Workbench Duration 중앙값 | 0.000 sec | 0.000 sec |
| Workbench Fetch 중앙값 | 0.000 sec | 0.000 sec |

복합 인덱스 적용 전에는 회원 417의 주문 500행을 인덱스로 찾은 뒤 취소 주문 25행을 걸러냈습니다. 적용 후에는 회원과 상태 두 조건을 인덱스 조회에 함께 사용하여 25행을 반환했습니다. Workbench에 표시된 중앙값은 전후가 같아, 이 측정만으로 조회 시간 차이를 판단하기 어려웠습니다.

### 측정 결과 이미지

<details>
<summary>EXPLAIN 비교</summary>

**적용 전**

![단일 인덱스를 선택한 EXPLAIN 결과](images/composite-before-explain.png)

**적용 후**

![복합 인덱스를 선택한 EXPLAIN 결과](images/composite-after-explain.png)

</details>

<details>
<summary>EXPLAIN ANALYZE 비교</summary>

**적용 전**

![단일 인덱스로 500행을 조회하고 필터로 25행을 반환한 실행 계획](images/composite-before-explain-analyze.png)

**적용 후**

![복합 인덱스로 두 조건에 일치하는 25행을 반환한 실행 계획](images/composite-after-explain-analyze.png)

</details>

<details>
<summary>일반 SELECT 조회 시간 비교</summary>

**적용 전** — 11번은 워밍업, 12~16번은 측정입니다.

![복합 인덱스 적용 전 일반 SELECT 6회의 Duration과 Fetch](images/composite-before-timings.png)

**적용 후** — 23번은 워밍업, 24~28번은 측정입니다.

![복합 인덱스 적용 후 일반 SELECT 6회의 Duration과 Fetch](images/composite-after-timings.png)

</details>

## 조회 결과 대조

[적용 전 CSV](csv/member-417-canceled-before-composite-index.csv)와 [적용 후 CSV](csv/member-417-canceled-after-composite-index.csv)를 `order_id` 기준으로 대조했습니다. 누락·추가·중복은 각각 0건이었으며, 취소 주문 25건의 6개 컬럼 값이 모두 일치했습니다.
