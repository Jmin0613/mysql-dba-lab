# 04. MySQL 인덱스 최적화 실습 — 커버링 인덱스

회원 417의 취소 주문을 대상으로, 기존 복합 인덱스가 조회에 필요한 컬럼을 모두 포함할 때의 실행 계획을 확인했습니다. 이어서 금액 조회의 조건과 반환 컬럼을 고정하고, 인덱스에 `amount`를 포함했을 때 서버의 실행 시간이 어떻게 달라지는지 측정했습니다.

## 실습 조건

| 항목 | 내용 |
| --- | --- |
| 실행 환경 | MySQL 8.0.46, InnoDB, MySQL Workbench |
| 조회 대상 | `index_lab.orders`, 전체 주문 500,000건 |
| 조회 조건 | `member_id = 417 AND order_status = 'CANCELED'` |
| 조회 대상 건수 | 취소 주문 25건 |

## 1. 기존 복합 인덱스의 커버링 여부 확인

5단계에서 사용한 `(member_id, order_status)` 인덱스와 `WHERE` 조건을 유지하고, 반환 컬럼을 `member_id`, `order_status` 두 개로 줄였습니다. [실행 계획 확인 SQL](../../04-Covering-Index/explain.sql)을 사용했습니다.

```sql
SELECT member_id, order_status
FROM index_lab.orders
WHERE member_id = 417
  AND order_status = 'CANCELED';
```

| 확인 항목 | 5단계 주문 상세 조회 | 6단계 두 컬럼 조회 |
| --- | --- | --- |
| 선택된 인덱스 | `idx_orders_member_id_order_status` | `idx_orders_member_id_order_status` |
| `EXPLAIN`의 `Extra` | 빈 값 | `Using index` |
| `EXPLAIN ANALYZE` 조회 방식 | `Index lookup` | `Covering index lookup` |
| 실제 반환 행 수 | 25행 | 25행 |

<details>
<summary> 커버링 여부 확인 보기 </summary>

![EXPLAIN의 Using index 표시](./images/covering-index-explain.png)

![EXPLAIN ANALYZE의 Covering index lookup과 실제 반환 25행](./images/covering-index-explain-analyze.png)

</details>

## 2. 동일한 금액 조회의 서버 실행 시간 비교

`SELECT amount`의 조회 조건과 반환 컬럼을 고정했습니다. 기존 복합 인덱스를 유지하고, [인덱스 생성 SQL](../../04-Covering-Index/create-index.sql)로 `(member_id, order_status, amount)` 인덱스를 추가했습니다. 두 인덱스를 각각 지정한 [실행 계획 비교 SQL](../../04-Covering-Index/explain-amount-comparison.sql)에서 조회 방식과 반환 행 수를 확인했습니다.

| 확인 항목 | 기존 복합 인덱스 | `amount`를 포함한 커버링 인덱스 |
| --- | --- | --- |
| `FORCE INDEX`에 지정한 인덱스 | `idx_orders_member_id_order_status` | `idx_orders_member_status_amount` |
| `EXPLAIN ANALYZE` 조회 방식 | `Index lookup` | `Covering index lookup` |
| `amount`를 읽는 위치 | 테이블의 주문 행 | 인덱스 |
| 실제 반환 행 수 | 25행 | 25행 |

<details>
<summary> 금액 조회 실행 계획 비교 보기 </summary>

![기존 복합 인덱스를 사용한 금액 조회](./images/amount-non-covering-explain-analyze.png)

![커버링 인덱스를 사용한 금액 조회](./images/amount-covering-explain-analyze.png)

</details>

[기존 복합 인덱스 측정 SQL](../../04-Covering-Index/measure-select-amount-non-covering.sql)과 [커버링 인덱스 측정 SQL](../../04-Covering-Index/measure-select-amount-covering.sql)을 사용해 인덱스별로 워밍업 1회와 측정 5회를 진행했습니다. 일반 `SELECT`를 실행한 직후 현재 연결의 `performance_schema.events_statements_history`에서 `TIMER_WAIT`을 읽어 마이크로초로 변환했습니다. 각 측정에서 새 `EVENT_ID`와 반환 행 수 25행을 확인했습니다.

| 실행 순서 | 기존 복합 인덱스 (µs) | 커버링 인덱스 (µs) |
| --- | ---: | ---: |
| 워밍업 | 456.200 | 304.400 |
| 측정 1 | 383.600 | 317.300 |
| 측정 2 | 329.300 | 283.100 |
| 측정 3 | 334.900 | 289.600 |
| 측정 4 | 345.700 | 294.200 |
| 측정 5 | 329.700 | 281.600 |
| **측정 중앙값** | **334.900** | **289.600** |

이번 로컬 실습에서 커버링 조회의 서버 실행 시간 중앙값은 기존 복합 인덱스 조회보다 **45.300µs(약 13.5%)** 짧았습니다. 두 조건을 각각 5회씩 순차 측정한 값이므로, 이 수치는 해당 조회와 실습 환경에서 관찰한 결과입니다.

<details>
<summary> 서버 실행 시간 측정 보기 </summary>

![기존 복합 인덱스의 워밍업과 측정 5회](./images/amount-non-covering-timings.png)

![커버링 인덱스의 워밍업과 측정 5회](./images/amount-covering-timings.png)

</details>
