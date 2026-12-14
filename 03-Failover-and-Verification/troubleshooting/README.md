# 주문 중복 키 오류 진단 및 복제 재개

실습 4의 장애 재현을 준비하던 중, 주문 테이블의 중복 키 오류로 복제 적용이 중단되었습니다. Source 바이너리 로그와 Replica의 실제 데이터를 대조하고, 이미 반영된 변경임을 확인한 구간에 한정하여 복제 위치를 조정했습니다.

## 실습 환경

| 항목 | 구성 |
| --- | --- |
| 운영체제와 DBMS | Windows, MySQL Community Server 8.0.46 |
| Source | `127.0.0.1:3308` |
| Replica | `127.0.0.1:3309` |
| 대상 테이블 | `sakila.failover_lab_order` |
| 복제 방식 | 파일·위치 기반 비동기 복제, `ROW` 형식, GTID 비활성화 |
| 도구 | MySQL Workbench, PowerShell, `mysqlbinlog` |

## 문제 상황

두 인스턴스를 재시작한 뒤 Replica에서 `SHOW REPLICA STATUS`를 확인했습니다. 수신 스레드는 실행 중이었으나, 적용 스레드는 중복 키 오류(`1062`)로 중단되어 있었습니다.

| 확인 항목 | 당시 출력 |
| --- | --- |
| `Replica_IO_Running` | `Yes` |
| `Replica_SQL_Running` | `No` |
| `Last_IO_Errno` | `0` |
| `Last_SQL_Errno` | `1062` |
| 실패한 작업 | Worker 1의 `ANONYMOUS` 트랜잭션 적용 |
| 오류에 표시된 로그 위치 | `binlog.000003`, `end_log_pos 1399` |
| 적용 진행 위치 | `Relay_Source_Log_File=binlog.000003`, `Exec_Source_Log_Pos=1034` |

수신 위치는 `binlog.000004:157`까지 진행되어 있었지만, 적용은 이전 파일인 `binlog.000003`에서 중단되어 있었습니다. 로그 수신과 데이터 적용 상태를 구분하여 확인했습니다.

[오류 발생 당시 Replica 상태 원문](./duplicate-key-error-replica-status-before-recovery.txt)

## 조치 전 판단

중복 키 오류가 발생했다는 이유만으로 변경을 건너뛰면 필요한 데이터가 누락될 수 있습니다. 동일한 키의 행이 있다는 사실뿐 아니라, 로그에 기록된 값과 Replica에 저장된 값도 일치하는지 확인한 뒤 조치했습니다.

또한 복제 재개 위치는 행 변경 이벤트의 끝이 아니라, 확인한 트랜잭션의 커밋이 끝난 위치를 기준으로 정했습니다.

## 바이너리 로그와 데이터 대조

### 1. Source 바이너리 로그 확인

PowerShell에서 아래 명령으로 Source의 바이너리 로그를 해석했습니다.

```powershell
& 'C:\Program Files\MySQL\MySQL Server 8.0\bin\mysqlbinlog.exe' --no-defaults --base64-output=DECODE-ROWS -vv --start-position=1034 'C:\Users\jumin\mysql_workspace\source-data\binlog.000003'
```

당시 출력은 위치 `1034`부터 파일 끝까지이며, 마지막 트랜잭션의 커밋 종료 위치는 `4994`였습니다. 해당 구간에는 실습 3에서 주문 생성기를 두 번 실행하여 입력한 주문 INSERT 트랜잭션이 각각 5건씩, 총 10건 있었습니다.

| 생성 내역 | 실행 ID(`run_id`) | 주문 번호 | 트랜잭션 수 |
| --- | --- | --- | ---: |
| 주문 생성기 실행 A | `4e189470f0454fdea6cae4d5f9501b80` | 1~5 | 5건 |
| 주문 생성기 실행 B | `f2c853efe63642cd8386579b893fadd0` | 1~5 | 5건 |
| 합계 | 두 실행 | 각 1~5 | 10건 |

각 트랜잭션에는 주문 한 건의 INSERT와 COMMIT이 기록되어 있었습니다.

[Replica 데이터 대조에 사용한 Source 바이너리 로그 원문](./source-binlog-000003-pos-1034-4994.txt)

### 2. Replica의 실제 행과 비교

Replica에서 두 실행의 주문을 조회하여 바이너리 로그에 기록된 값과 대조했습니다.

```sql
SELECT order_id, run_id, order_number, amount, created_at_utc
FROM sakila.failover_lab_order
WHERE run_id IN (
                 '4e189470f0454fdea6cae4d5f9501b80',
                 'f2c853efe63642cd8386579b893fadd0'
    )
ORDER BY run_id, order_number;
```

| 비교 항목 | 당시 대조 결과 |
| --- | --- |
| 주문 ID와 실행 ID | 로그의 주문 10건이 Replica에 존재하며 값 일치 |
| 주문 순번 | 실행별 1~5 일치 |
| 금액 | 10건 모두 로그에 기록된 `12.50`과 일치 |
| 생성 시각 | 각 주문의 로그 값과 일치 |

해당 구간의 주문 10건이 Replica에 이미 같은 값으로 저장되어 있음을 확인했습니다. 대조한 5개 컬럼은 `order_id`, `run_id`, `order_number`, `amount`, `created_at_utc`입니다.

[대조 대상 주문의 Replica 조회 결과 원문](./duplicate-key-error-replica-order-rows.txt)

## 복제 위치 조정 및 재개

검증한 구간의 마지막 트랜잭션에서 다음 기록을 확인했습니다.

```text
# at 4963
#261210 18:13:10 server id 3308  end_log_pos 4994 ... Xid = 200
COMMIT/*!*/;
```

`4994`는 마지막 주문의 커밋 이벤트가 끝난 위치입니다. 주문 10건의 값이 모두 일치함을 확인한 뒤, Replica의 복제 시작점을 `binlog.000003:4994`로 조정하고 복제를 재개했습니다.

## 조치 후 확인

복제 재개 후 Replica에서 `SHOW REPLICA STATUS`를 실행했습니다. 수신·적용 스레드가 모두 실행 중이고, 각 오류 번호가 `0`이며 오류 메시지가 비어 있음을 확인했습니다.

아래는 당시 저장한 출력 중 핵심 항목입니다.

```text
Replica_IO_Running: Yes
Replica_SQL_Running: Yes
Last_IO_Errno: 0
Last_SQL_Errno: 0
Last_IO_Error:
Last_SQL_Error:
```

[복제 재개 후 Replica 상태 원문](./duplicate-key-error-replica-status-after-recovery.txt)

해당 조회 시점의 복제 상태를 확인한 뒤, Source 장애 재현 실습을 이어갔습니다.

## 결과 및 확인 범위

| 항목 | 결과 |
| --- | --- |
| 오류 진단 | 중복 키 오류로 복제 적용이 중단된 상태 확인 |
| 로그 확인 | `binlog.000003`의 `1034`~`4994` 구간에 주문 INSERT 트랜잭션 10건 확인 |
| 데이터 대조 | Replica의 주문 10건과 로그에 기록된 값 일치 확인 |
| 복제 재개 | 마지막 커밋 직후 위치인 `4994`에서 재개 |
| 재개 후 상태 | IO·SQL 스레드 모두 `Yes`, 각 오류 번호 `0`, 오류 메시지 비어 있음 |

중복이 발생한 최초 원인은 확정하지 못했습니다. 재시작 후 오류를 발견했지만, 재시작 자체가 복제 위치를 되돌렸다고 단정하지 않았습니다.

이번 위치 조정은 데이터 일치를 확인한 구간에 한정한 대응입니다. 다른 변경이 포함되거나 값이 다른 경우에도 동일하게 적용할 수 있는 일반적인 해결 방법으로 사용하지 않았습니다.

## 기록 자료

- [오류 발생 당시 Replica 상태](./duplicate-key-error-replica-status-before-recovery.txt)
- [Source 바이너리 로그 확인 구간](./source-binlog-000003-pos-1034-4994.txt)
- [대조 대상 주문의 Replica 조회 결과](./duplicate-key-error-replica-order-rows.txt)
- [복제 재개 후 Replica 상태](./duplicate-key-error-replica-status-after-recovery.txt)

오류 당시 복제 상태, 바이너리 로그, 대조 대상 주문의 Replica 조회 결과, 복제 재개 후 상태를 텍스트로 보존했습니다. 바이너리 로그와 Replica 조회 결과를 함께 확인하여 주문 10건의 5개 컬럼 값을 대조할 수 있습니다.