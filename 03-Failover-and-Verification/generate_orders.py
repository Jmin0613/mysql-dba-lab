# 주문 생성, INSERT, 건별 COMMIT

from datetime import datetime, timezone
from decimal import Decimal
from getpass import getpass
from uuid import uuid4
from pathlib import Path

import mysql.connector
import time
import json

# 접속 정보 입력
username = input("MySQL 사용자명: ").strip() or "root"
password = getpass("MySQL 비밀번호: ")

# 주문 묶음 ID
run_id = uuid4().hex

# 로그 파일 경로와 폴더 생성
log_dir = Path(__file__).resolve().parent / "logs"
log_dir.mkdir(exist_ok=True)
log_path = log_dir / f"orders-{run_id}.jsonl"
print(f"로그 파일: {log_path}")

# 이벤트 실행회차별 로그 기록
def write_log(event, order_number, order_id, **details):
    # 기록할 기본 필드
    record = {
        "timestamp_utc": datetime.now(timezone.utc).isoformat(),
        "event": event,
        "run_id": run_id,
        "order_number": order_number,
        "order_id": order_id,
        **details,
    }
    # 덮어쓰지 않고 이어쓰기 (append)
    with log_path.open("a", encoding="utf-8") as log_file:
        log_file.write(json.dumps(record, ensure_ascii=False) + "\n") # json으로 저장

# mysql 연결 생성
with mysql.connector.connect(
        host="127.0.0.1",
        port=3309,
        database="sakila",
        user=username,
        password=password,
        autocommit=False, # 자동 커밋 비활성화
) as connection:
    with connection.cursor() as cursor:
        # 주문 order_count만큼 생성하여 INSERT
        order_count = 3
        for order_number in range(1, order_count+1):
            order_id = uuid4().hex
            created_at_utc = datetime.now(timezone.utc).replace(tzinfo=None)

            write_log("requested", order_number, order_id) # LOG: 주문 생성 요청 기록

            phase = "insert"
            # INSERT 및 COMMIT
            try:
                cursor.execute(
                    """
                    INSERT INTO failover_lab_order
                        (order_id, run_id, order_number, amount, created_at_utc)
                    VALUES (%s, %s, %s, %s, %s)
                    """,
                    (order_id, run_id, order_number, Decimal("12.50"), created_at_utc),
                )
                phase = "commit" # INSERT 성공시 COMMIT으로 상태 변경
                connection.commit() # 트랜잭션 확정

            # LOG: 예외 발생 시 기록
            except mysql.connector.Error as error:
                event = "insert_failed" if phase == "insert" else "commit_unknown"
                write_log(event, order_number, order_id, error=str(error))
                raise # 밖으로 예외 빼주기

            write_log("committed", order_number, order_id) # LOG: 커밋 완료 기록

            print(f"주문 {order_number}/{order_count} 커밋 완료 | run_id={run_id} | order_id={order_id}")

            # 1초 간격으로 넣어주기
            if order_number < order_count:
                time.sleep(1)
