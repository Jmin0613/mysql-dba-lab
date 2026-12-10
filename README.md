# MySQL DBA Lab

MySQL DBA 실습 기록을 정리한 저장소입니다.

---
## 실습 목록

- [01. MySQL 백업·복원](01-Backup-and-Restore/README.md)
- [02. MySQL 복제 구성·동기화 검증](02-Replication/README.md)
- [03. MySQL 장애 전환 및 검증](03-Failover-and-Verification/README.md)

  주문 생성 중 원본 서버를 강제 종료한 뒤, 복제본을 수동으로 승격하고 주문 생성기의 접속 대상을 변경했습니다. JSONL 로그와 승격한 DB의 주문을 비교한 결과, 장애 재현 실행에서 커밋 성공 응답을 받은 4건이 모두 조회되었습니다. 접속 대상 변경 후에는 새 주문 3건의 저장을 확인했습니다.
