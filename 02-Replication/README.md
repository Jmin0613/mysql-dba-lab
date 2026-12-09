# 02. MySQL 복제 구성·동기화 검증

Sakila를 사용하여 MySQL Source와 Replica 간 파일·위치 기반 복제를 구성했습니다. Source에서 커밋한 INSERT·UPDATE·DELETE가 Replica에 반영되는지 확인하고, 복제를 중단한 동안의 변경이 재개 후 적용되는지 검증했습니다.

## 실습 환경

| 항목 | 구성 |
| --- | --- |
| 운영체제와 DBMS | Windows, MySQL Community Server 8.0.46 |
| Source | `127.0.0.1:3308`, `server_id=3308`, 데이터 디렉터리 `source-data` |
| Replica | `127.0.0.1:3309`, `server_id=3309`, 데이터 디렉터리 `replica-data` |
| 도구 | PowerShell에서 인스턴스 실행 및 덤프 생성, MySQL Workbench에서 복원·설정·검증 |
| 복제 방식 | Source 바이너리 로그 활성화, `ROW` 형식, 양쪽 GTID 비활성화 |
| 데이터 | [MySQL 공식 Sakila 샘플](https://dev.mysql.com/doc/index-other.html) |

## 복제 구성

### 1. 초기 데이터와 복제 시작점 확보

[실습 1](../01-Backup-and-Restore/README.md)의 백업 파일에는 복제 시작 좌표가 기록되어 있지 않았습니다. Source에서 `mysqldump`의 `--single-transaction --source-data=2` 옵션을 사용하여 새 덤프 `sakila-replication-base.sql`을 생성했습니다. 이 옵션 조합으로 Sakila의 InnoDB 데이터를 일관된 시점 기준으로 추출하고, 그에 대응하는 로그 좌표를 덤프 주석에 남겼습니다.

| 확인 항목 | 실습 결과 |
| --- | --- |
| Source 바이너리 로그 파일 | `binlog.000002` |
| 복제 시작 위치 | `157` |
| Replica 초기 적재 확인 | Workbench Data Import 완료 후 배우 200건, 결제 금액 합계 `67,406.56` 조회 |

### 2. Replica 연결

1. Source에 복제 전용 계정 `sakila_repl`을 만들고 `REPLICATION SLAVE` 권한을 부여했습니다.
2. 초기 데이터를 복원한 3309에서 `CHANGE REPLICATION SOURCE TO`로 Source 주소와 복제 계정, 덤프에 기록된 로그 좌표를 지정했습니다. 같은 PC에서 기본 인증 방식으로 접속할 수 있도록 `GET_SOURCE_PUBLIC_KEY=1`을 사용했습니다.
3. 3309에서 `START REPLICA`를 실행했습니다. `SHOW REPLICA STATUS`에서 수신·적용 스레드가 모두 `Yes`이고, `Last_IO_Errno`와 `Last_SQL_Errno`가 모두 `0`임을 확인했습니다. 첫 상태 확인에서 읽은 위치와 적용한 위치가 모두 `binlog.000002`의 `1065`였습니다.

## 검증 결과

데이터 변경은 Source에서 실행하고 커밋했습니다. 두 서버에서 같은 [검증 SQL](verify.sql)을 실행하여 결과를 비교했습니다.

| 검증 항목 | 관측 결과 | 증빙 |
| --- | --- | --- |
| 초기 데이터 적재 | Replica에서 배우 200건, 결제 금액 합계 `67,406.56` 조회 | [초기 데이터 조회](../docs/replication-images/initial-data-verified.png) |
| INSERT | 양쪽에서 `actor_id=201`, `REPLICA LAB_TEST` 조회 | [INSERT 비교](../docs/replication-images/insert-comparison.png) |
| UPDATE | 동일한 행의 `last_name`이 양쪽에서 `LAB_UPDATED`로 변경 | [UPDATE 비교](../docs/replication-images/update-comparison.png) |
| DELETE | `actor_id=201`의 조회 건수가 양쪽에서 0건 | [DELETE 비교](../docs/replication-images/delete-comparison.png) |
| 복제 중단 | 3309에서 `STOP REPLICA` 실행 후 3308에 `PAUSE_TEST`를 추가했습니다. Source에서 1건, Replica에서 0건이 조회되었습니다. | [중단 중 비교](../docs/replication-images/replication-paused.png) |
| 복제 재개 | 3309에서 `START REPLICA`를 실행한 뒤 Replica의 조회 결과가 0건에서 1건으로 바뀌었습니다. | [재개 후 조회](../docs/replication-images/replication-resumed.png) |

<details>
<summary>INSERT·UPDATE·DELETE 비교 화면</summary>

![INSERT 후 양쪽에서 조회한 배우 행](../docs/replication-images/insert-comparison.png)

![UPDATE 후 양쪽에서 조회한 변경된 이름](../docs/replication-images/update-comparison.png)

![DELETE 후 양쪽에서 조회한 잔여 행 수](../docs/replication-images/delete-comparison.png)

</details>

<details>
<summary>복제 중단·재개 비교 화면</summary>

![복제 중단 중 Source 1건, Replica 0건](../docs/replication-images/replication-paused.png)

![복제 재개 후 Replica 1건](../docs/replication-images/replication-resumed.png)

</details>

## 실습 중 확인한 문제

- 첫 INSERT 직후에는 Source 세션에서 행이 조회되었고 Replica에서는 0건이었습니다. INSERT를 실행한 Source 세션에서 `COMMIT`한 뒤 동일한 행이 Replica에서 조회되었습니다.
- Workbench 편집기에서 `SHOW REPLICA STATUS`에 문법 경고가 표시되었습니다. 실행 결과에서 복제 상태가 정상적으로 반환되는 것을 확인했습니다. [MySQL Workbench 이슈 #104894](https://bugs.mysql.com/bug.php?id=104894)
