# 3. MySQL 장애 전환 및 검증

[실습 2](../02-Replication/README.md)에서 구성한 MySQL 원본과 복제본을 사용합니다. 정상 상태에서 주문 입력과 복제를 검증한 뒤, 주문 생성 중 원본 서버를 강제 종료했습니다. 복제본에 반영된 주문을 파일 로그와 비교하고, 복제본을 수동으로 승격하여 새 주문의 저장을 검증했습니다.

## 실습 환경

| 항목 | 구성 |
| --- | --- |
| 운영체제와 DBMS | Windows, MySQL Community Server 8.0.46 |
| 원본(Source) | `127.0.0.1:3308` |
| 복제본(Replica) | `127.0.0.1:3309` |
| 도구 | 주문 생성은 Python, 원본 프로세스 종료는 PowerShell, 조회와 비교는 MySQL Workbench |
| 테스트 테이블 | `sakila.failover_lab_order` |

---

## 실습 3. Python 주문 생성 및 복제 검증

### 주문 생성 및 로그 기록

1. 원본에 테스트 주문을 저장할 테이블을 준비했습니다.
2. 이 단계에서는 [주문 생성기](generate_orders.py)의 생성 횟수를 5건으로 설정했습니다. 실행마다 `run_id`를 하나 생성하고, 주문마다 고유한 `order_id`를 부여했습니다.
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

---

## 실습 4. 원본 서버 장애 재현

### 장애 재현 절차

1. 복제본(3309)에서 `SHOW REPLICA STATUS`를 실행했습니다. 수신·적용 스레드는 모두 `Yes`, 최근 I/O·SQL 오류 번호는 모두 `0`이었고, 두 스레드의 원본 로그 위치는 `binlog.000004:157`로 같았습니다.
2. 중단 시점을 잡을 수 있도록 주문 생성기의 `order_count`를 `60`으로 설정하고, 주문 사이 1초 간격을 유지했습니다.
3. 별도 PowerShell 창에서 `3308` 포트를 수신 중인 PID를 조회했습니다. 프로세스가 `mysqld.exe`이고 명령줄에 `--port=3308`과 `source-data`가 있는지 확인했습니다.
4. 주문 4건의 커밋 완료 응답을 확인한 뒤, 종료용 PowerShell 창에서 `$stopSource`를 호출했습니다. 스크립트는 포트와 명령줄을 다시 확인하고, 확인한 PID만 `Stop-Process -Force`로 종료했습니다. 명령 직전·직후와 프로세스 종료 확인 시각을 UTC로 기록했습니다.

주문 생성기를 실행하기 전에 저장소 루트의 종료용 PowerShell 창에서 `stop_source.ps1`을 불러왔습니다. 스크립트의 PID `13768`은 이번 실습에서 조회한 값입니다. 재현할 때는 현재 `3308`의 PID를 확인하고 스크립트에 적힌 값을 갱신합니다.

```powershell
. '.\03-Failover-and-Verification\stop_source.ps1'
```

별도 창에서 주문 생성기를 실행하고 커밋 완료 메시지를 확인한 뒤, 스크립트를 불러온 창에서 아래 명령을 실행했습니다.

```powershell
& $stopSource
```

### 장애 후 복제 상태

| 확인 항목 | 관측 결과 |
| --- | --- |
| 수신 스레드 | `Connecting`. 원본 `3308`에 재접속하는 동안 `Last_IO_Errno=2003` 기록 |
| 적용 스레드 | `Yes`, `Last_SQL_Errno=0`. 수신한 릴레이 로그를 모두 적용한 뒤 대기 |
| 수신·적용 위치 | 두 위치 모두 `binlog.000004:25501` |

### 주문 검증 결과

원본 프로세스의 종료를 `2026-12-10 11:56:51.4332065 UTC`에 확인했습니다. 약 0.19초 뒤 5번 주문 요청이 기록되었고, INSERT 실행 중 연결 오류(`2013`)가 발생했습니다. 생성기는 `insert_failed`를 기록하고 종료했습니다.

복제본에서 장애 재현에 사용한 `run_id`의 주문을 조회하고, JSONL 기록과 `order_id`를 비교했습니다.

```sql
SELECT order_number, order_id, created_at_utc
FROM sakila.failover_lab_order
WHERE run_id = 'bc16848694714b01820e7255dc56c62d'
ORDER BY order_number;
```

| 검증 항목 | 관측 결과 |
| --- | --- |
| 파일 로그 | `requested` 5건, `committed` 4건, `insert_failed` 1건. `commit_unknown`과 결과 미기록 주문은 0건 |
| 커밋 완료 응답을 받은 주문 | 1~4번 주문 모두 복제본에서 조회되었으며, 주문 ID 4개가 파일 로그와 일치 |
| INSERT 연결 오류가 발생한 주문 | 5번 주문의 ID는 복제본에서 조회되지 않음 |

이번 실행에서 커밋 완료 응답을 받은 주문 4건이 모두 복제본에 반영된 것을 확인했습니다. 복제본에서 주문이 조회되지 않은 경우, 이전 원본에 반영되었는지는 이 조회만으로 판단할 수 없습니다. 원본은 중단 상태로 두고 복제본은 실행 상태에서 다음 실습을 준비했습니다.

### 실습 중 확인한 문제

장애 재현 전 두 인스턴스를 재시작한 뒤, `sakila.failover_lab_order`의 기본 키 중복 오류(`1062`)로 복제 적용이 중단되었습니다. `mysqlbinlog`로 `binlog.000003`의 `1034`부터 `4994`까지 확인한 결과, 해당 구간에 주문 INSERT 트랜잭션 10건이 있었습니다. 복제본에서 주문 ID, 실행 ID, 주문 순번, 금액, 생성 시각을 대조하여 10건 모두 일치하는 것을 확인했습니다. 마지막 주문의 커밋 직후인 `4994`에서 복제를 재개한 뒤, 수신·적용 스레드가 모두 정상 동작하는 것을 확인했습니다.

## 실습 5. 복제본 수동 승격 및 주문 생성기 접속 전환

### 수동 승격 절차

1. PowerShell에서 `3308` 포트를 수신하는 TCP 리스너와 원본으로 식별되는 `mysqld.exe` 프로세스가 모두 없는 것을 확인했습니다.
2. MySQL Workbench에서 `3309`에 접속해 `SHOW REPLICA STATUS`를 실행했습니다. 수신 스레드는 `Connecting`이었고, 원본 재접속 오류 `2003`이 기록되어 있었습니다. 적용 스레드는 `Yes`, `Last_SQL_Errno=0`이었으며, 수신한 릴레이 로그를 모두 적용한 뒤 대기하고 있었습니다. 수신·적용 위치는 모두 `binlog.000004:25501`이었습니다.
3. `3309`에서 `STOP REPLICA`를 실행했습니다. `SHOW REPLICA STATUS`에서 수신·적용 스레드가 모두 `No`로 바뀌었으며, 원본 연결 정보(`127.0.0.1:3308`)와 로그 위치가 유지된 것을 확인했습니다.
4. `3309`의 `read_only`와 `super_read_only`가 모두 `OFF`여서 기존 값을 유지했습니다. `SHOW GRANTS`에서 주문 생성기에 사용할 `root@localhost`에 `INSERT`와 `SELECT` 권한이 있는 것을 확인했습니다.

수신 위치와 적용 위치가 일치한 것은 복제본이 받은 로그를 끝까지 적용했다는 근거입니다. 비동기 복제에서는 원본에서 커밋된 모든 로그가 복제본에 전달되었는지 이 결과만으로 확인할 수 없습니다.

### 주문 생성기 접속 전환

[주문 생성기](generate_orders.py)의 접속 포트를 `3308`에서 `3309`로 변경하고, `order_count`를 `3`으로 설정했습니다. 저장소 루트의 PowerShell에서 생성기를 다시 실행하여 새 `run_id`로 주문 3건을 생성하고 건별로 커밋했습니다.

```powershell
.\.venv\Scripts\python.exe .\03-Failover-and-Verification\generate_orders.py
```

### 검증 결과

Workbench의 `3309` 연결에서 새 `run_id`로 주문을 조회하고 JSONL에 기록된 `order_id`와 비교했습니다.

```sql
SELECT @@port AS connected_port,
       run_id, order_number, order_id, amount, created_at_utc
FROM sakila.failover_lab_order
WHERE run_id = '25a5acc62d364b57bf413cb48ca11ef0'
ORDER BY order_number;
```

| 검증 항목 | 관측 결과 |
| --- | --- |
| 파일 로그 | `requested` 3건, `committed` 3건. 주문별로 두 이벤트의 `order_id` 일치 |
| 전환 후 조회 | `connected_port=3309`에서 주문 1~3번 조회. 주문 ID 3개가 파일 로그와 일치 |

| 실행 | `run_id` | JSONL 경로 |
| --- | --- | --- |
| 실습 4. 원본 장애 재현 | `bc16848694714b01820e7255dc56c62d` | `logs/orders-bc16848694714b01820e7255dc56c62d.jsonl` |
| 실습 5. 접속 전환 후 실행 | `25a5acc62d364b57bf413cb48ca11ef0` | `logs/orders-25a5acc62d364b57bf413cb48ca11ef0.jsonl` |

### 작업 시각과 경과 시간

첫 커밋 시각은 주문 생성기가 성공 응답을 받은 직후 JSONL에 남긴 첫 `committed` 이벤트를 기준으로 했습니다.

| 확인 항목 | 시각(UTC) |
| --- | --- |
| 원본 프로세스 종료 확인 | `2026-12-10 11:56:51.4332065` |
| 실습 5 시작 | `2026-12-10 13:18:12.3989889` |
| 복제 스레드 중지 상태 확인 | `2026-12-10 13:38:37.087544` |
| 전환 후 첫 커밋 성공 응답 기록 | `2026-12-10 14:15:11.932363` |

| 측정 구간 | 경과 시간 |
| --- | --- |
| 원본 프로세스 종료 확인부터 첫 커밋까지 | 2시간 18분 20.499초 |
| 실습 5 시작부터 첫 커밋까지 | 56분 59.533초 |

두 값은 수동 실습에서 관측한 경과 시간입니다. 전체 구간에는 실습 사이의 준비·대기 시간이 포함되며, 실습 5 구간에는 작업 중 결과를 확인하고 기록한 시간이 포함됩니다.
