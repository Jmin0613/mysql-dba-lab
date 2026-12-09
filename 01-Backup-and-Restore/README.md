# 01. MySQL 백업·복원

Sakila의 백업을 생성하고, 별도의 MySQL 인스턴스에 복원했습니다. 두 인스턴스에서 같은 SQL문을 실행하여 테이블별 행 수, 결제 테이블의 키 정의, 결제·대여·영화의 연결 관계를 비교했습니다.

## 실습 환경

| 항목 | 구성 |
| --- | --- |
| 운영체제와 DBMS | Windows, MySQL 8.0.46 |
| 도구 | 서버 실행은 PowerShell, 백업·복원·검증은 MySQL Workbench |
| 원본 인스턴스 | `127.0.0.1:3308`, 데이터 디렉터리 `source-data` |
| 복원 인스턴스 | `127.0.0.1:3309`, 데이터 디렉터리 `replica-data` |
| 데이터 | [MySQL 공식 Sakila 샘플](https://dev.mysql.com/doc/index-other.html) |

## 백업·복원 절차

### 백업 및 복원 절차

1. 원본 인스턴스(3308)에 Sakila를 적재하고, 복원 후 비교할 기준값을 조회했습니다.
2. MySQL Workbench의 **Data Export**로 스키마 구조와 데이터를 백업했습니다. Workbench가 내부에서 `mysqldump`를 실행해 `sakila-source-backup.sql` 파일을 생성했습니다.
3. 포트와 데이터 디렉터리가 분리된 복원 인스턴스(3309)에 접속해, **Data Import**로 백업 파일을 복원했습니다.
4. 원본과 복원 인스턴스에서 같은 [검증 SQL](verify.sql)을 실행해 테이블별 행 수, 결제 테이블의 PK·FK, 결제·대여·영화 조회 결과를 비교했습니다.

<details>
<summary> 백업 완료 로그 보기 </summary>

![백업 완료 로그](../docs/backup-restore-images/export-completed.png)
</details>

<details>
<summary> 복원 완료 로그 보기 </summary>

![복원 완료 로그](../docs/backup-restore-images/import-completed.png)
</details>

## 검증 결과

## 검증 결과

| 검증 항목 | 원본(3308)과 복원본(3309) 비교 결과 | 증빙 |
| --- | --- | --- |
| 1. 기본 테이블별 행 수 | 16개 테이블 모두 일치. 영화 1,000건, 재고 4,581건, 대여 16,044건, 결제 16,044건 | [행 수 비교](../docs/backup-restore-images/row-count-comparison.png) |
| 2. 결제 금액 합계 | 양쪽 모두 `67,406.56`으로 일치 | [결제 합계 비교](../docs/backup-restore-images/payment-total-comparison.png) |
| 3. 결제 테이블의 키 정의 | `payment_id` 기본 키 1개와 외래 키 3개의 컬럼 및 참조 대상 일치 | [PK·FK 비교](../docs/backup-restore-images/payment-key-comparison.png) |
| 4. 결제·대여·영화 조인 | 결제 ID `1`, 금액 `2.99`, 대여 ID `76`, 영화 `PATIENT SISTER` 일치 | [조인 결과 비교](../docs/backup-restore-images/payment-join-comparison.png) |

<details>
<summary> 1. 기본 테이블별 행 수 비교 </summary>

![기본 테이블별 행 수 비교](../docs/backup-restore-images/row-count-comparison.png)
</details>

<details>
<summary> 2. 결제 금액 합계 비교 </summary>

![결제 금액 합계 비교](../docs/backup-restore-images/payment-total-comparison.png)
</details>

<details>
<summary> 3. 결제 테이블 PK, FK 비교 </summary>

![결제 테이블 PK·FK 비교](../docs/backup-restore-images/payment-key-comparison.png)
</details>

<details>
<summary> 4. 특정 결제와 연결된 대여·영화 정보를 비교 </summary>

![결제·대여·영화 조인 결과 비교](../docs/backup-restore-images/payment-join-comparison.png)
</details>


### 실습 상세 기록 
[Workbench 화면과 상세 실습 기록 ↗](https://jijbab-bodmbodm-1356.tistory.com/256)