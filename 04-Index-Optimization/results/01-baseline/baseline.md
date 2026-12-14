# 01. MySQL 인덱스 최적화 실습 — 기준 측정

보조 인덱스가 없는 상태에서 회원 417의 주문을 조회하고, 실행 계획과 실제 처리 행 수, 조회 시간을 기록했습니다. 이 결과는 인덱스를 적용하기 전 회원별 주문 조회의 기준값으로 남겼습니다. 이후 실습에서 조회 조건이나 컬럼이 달라지는 경우에는 해당 조회문으로 별도의 적용 전 기준값을 측정합니다.

## 측정 조건

| 항목 | 내용 |
| --- | --- |
| 실행 환경 | MySQL 8.0.46, MySQL Workbench |
| 조회 대상 | `index_lab.orders` |
| 전체 데이터 | 주문 500,000건 (회원 1,000명, 회원당 500건) |
| 조회 조건 | `member_id = 417` |
| 인덱스 구성 | `order_id` 기본 키만 존재 |

## 측정 절차

1. 실행 계획 확인용 SQL에서 `SHOW INDEX`를 실행해 기본 키만 있는 상태인지 확인했습니다.
2. 같은 조회문에 `EXPLAIN`을 적용해 테이블 접근 방식을 확인했습니다. `EXPLAIN ANALYZE`에서는 테이블 스캔과 필터 단계의 실제 행 수를 확인했습니다.
3. 측정용 SQL에서 아래 일반 `SELECT`를 6회 실행했습니다. Workbench에 표시된 `Duration`과 `Fetch`를 기록하고, 첫 실행을 제외한 나머지 5회에서 각 항목의 중앙값을 계산했습니다.
4. 조회 결과를 `member-417-no-secondary-index.csv`로 저장했습니다.

```sql
SELECT order_id, member_id, order_status, ordered_at, amount, memo
FROM index_lab.orders
WHERE member_id = 417;
```

## 측정 결과

| 확인 항목 | 결과 |
| --- | --- |
| `SHOW INDEX` | `PRIMARY`만 확인 |
| `EXPLAIN` 접근 유형 | `ALL` (전체 테이블 스캔) |
| `EXPLAIN ANALYZE` 테이블 스캔 | 500,000행 |
| `EXPLAIN ANALYZE` 필터 결과 | 500행 |
| 일반 `SELECT` Duration 중앙값 | 16 ms |
| 일반 `SELECT` Fetch 중앙값 | 78 ms |

MySQL은 주문 500,000행을 스캔한 뒤 `member_id = 417` 조건에 일치하는 500행을 반환했습니다. 인덱스 적용 후에는 같은 조회문으로 실행 계획, 스캔 행 수, Workbench 측정 시간을 비교하고, 저장한 CSV와 조회 결과를 대조합니다.

### 측정 결과 이미지

<details>
<summary> EXPLAIN 실행 계획 보기 </summary>

`type = ALL`로 전체 테이블을 스캔하는 실행 계획이 표시됩니다.

![보조 인덱스가 없는 상태의 EXPLAIN 결과](images/baseline-explain.png)

</details>

<details>
<summary> EXPLAIN ANALYZE 실행 결과 보기 </summary>

전체 주문 500,000행을 스캔하고, 회원 417의 주문 500행을 반환했습니다.

![전체 스캔과 필터 단계의 실제 행 수](images/baseline-explain-analyze.png)

</details>

<details>
<summary> 일반 SELECT 조회 시간 보기 </summary>

MySQL Workbench의 **Action Output**에 표시된 Duration과 Fetch입니다. 첫 실행은 워밍업으로 제외하고 나머지 5회의 중앙값을 계산했습니다.

![일반 SELECT의 Workbench Duration과 Fetch 측정값](images/baseline-timings.png)

</details>
