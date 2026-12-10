# 3. MySQL 장애 전환 및 검증

[실습 2](../02-Replication/README.md)에서 구성한 MySQL 원본과 복제본을 사용합니다. 원본 서버 중단 이후의 주문 처리 결과를 비교하기 위해 먼저 정상 상태에서 주문 입력과 복제를 검증했습니다.

## 실습 환경

| 항목 | 구성 |
| --- | --- |
| 운영체제와 DBMS | Windows, MySQL Community Server 8.0.46 |
| 원본(Source) | `127.0.0.1:3308` |
| 복제본(Replica) | `127.0.0.1:3309` |
| 도구 | 주문 생성은 Python과 PowerShell, 조회와 비교는 MySQL Workbench |
| 테스트 테이블 | `sakila.failover_lab_order` |

## 실습 3. Python 주문 생성 및 복제 검증

### 주문 생성 및 로그 기록

1. 원본에 테스트 주문을 저장할 테이블을 준비했습니다.
2. [주문 생성기](generate_orders.py)를 실행하여 주문 5건을 입력했습니다. 실행마다 `run_id`를 하나 생성하고, 주문마다 고유한 `order_id`를 부여했습니다.
3. 각 주문을 INSERT한 뒤 개별적으로 커밋했습니다. 다음 주문을 넣기 전에는 1초씩 기다렸습니다.
4. `logs/orders-<run_id>.jsonl` 파일에 INSERT 직전에는 `requested`를, 커밋 성공 직후에는 `committed`를 기록했습니다.

저장소 루트의 PowerShell에서 다음 명령을 실행했습니다.

```powershell
.\.venv\Scripts\python.exe .\03-Failover-and-Verification\generate_orders.py
```

### 검증 결과

파일 로그에서 `requested` 5줄과 `committed` 5줄을 확인했습니다. 원본과 복제본에서 아래 SQL을 각각 실행하여 같은 `run_id`의 주문을 비교했습니다.

```sql
SELECT @@port AS port, order_number, order_id, amount, created_at_utc
FROM sakila.failover_lab_order
WHERE run_id = 'f2c853efe63642cd8386579b893fadd0'
ORDER BY order_number;
```

| 검증 항목 | 관측 결과 |
| --- | --- |
| 파일 로그 | 주문 ID별로 `requested`와 `committed`가 한 줄씩 기록됨. 총 10줄 |
| 원본과 복제본 비교 | 양쪽에서 로그와 동일한 주문 ID 5개 조회. 주문 순번, 금액, 생성 시각 일치 |

### 실습 중 확인한 문제

복제본에서 `sakila.actor`의 기본 키 `202`가 중복되어 복제 적용이 중단되었습니다. 워커 오류 메시지로 충돌한 행을 찾고, `mysqlbinlog`로 실패한 트랜잭션의 변경이 해당 행의 INSERT 한 건뿐임을 확인했습니다. 복제본에 이미 저장된 행과 값이 일치하여 해당 트랜잭션을 건너뛰고 복제를 재개했습니다. 재개 후 주문 테이블과 주문 데이터가 복제본에 반영되는 것을 확인했습니다.
