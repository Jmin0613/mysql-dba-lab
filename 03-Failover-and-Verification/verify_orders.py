## 외부 로그와 전환 후 DB 데이터를 주문ID로 비교

## 장애/failover 테스트 뒤 JSONL 로그 파일과 3309 포트 DB(sakila.failober_lab_order)의 실제 데이터를
## 서로 대조하여 유실, 중복, 불일치 여부를 검증하고
## 그 결과를 JSON 리포트로 저장하는 파이썬 검증 스크립트.

import argparse
from collections import Counter, defaultdict
from datetime import datetime, timedelta
from getpass import getpass
import json
from pathlib import Path
import re
import sys

LAB_DIR = Path(__file__).resolve().parent
RESULT_EVENTS = ("committed", "insert_failed", "commit_unknown")
EVENTS = ("requested", *RESULT_EVENTS)
COMPARE_FIELDS = ("order_id", "run_id", "order_number")
ORDER_QUERY = """
              SELECT order_id, run_id, order_number
              FROM sakila.failover_lab_order
              WHERE run_id = %s
              ORDER BY order_number \
              """


def is_order_key(value):
    return isinstance(value, str) and re.fullmatch(r"[0-9a-f]{32}", value) is not None

# JSONL을 주문별로 묶어주는 함수
def read_log(path, run_id):
    orders = defaultdict(list) # orders -> order_id를 key로 쓰는 dict

    with path.open(encoding="utf-8-sig") as log:
        for line_number, line in enumerate(log, 1):
            try:
                event = json.loads(line)
            except json.JSONDecodeError as error:
                raise ValueError(f"{path}:{line_number}: 잘못된 JSON ({error.msg})") from error
            if (
                    not isinstance(event, dict)
                    or event.get("event") not in EVENTS
                    or event.get("run_id") != run_id
                    or not is_order_key(event.get("order_id"))
                    or type(event.get("order_number")) is not int
                    or event["order_number"] <= 0
                    or not isinstance(event.get("timestamp_utc"), str)
                    or (
                    event["event"] in ("insert_failed", "commit_unknown")
                    and not isinstance(event.get("error"), str)
            )
            ):
                raise ValueError(f"{path}:{line_number}: 주문 이벤트의 필수 필드 오류")
            try:
                timestamp = datetime.fromisoformat(event["timestamp_utc"])
                if timestamp.utcoffset() != timedelta(0):
                    raise ValueError
            except ValueError as error:
                raise ValueError(f"{path}:{line_number}: UTC 이벤트 시각 형식 오류") from error
            orders[event["order_id"]].append(event) # 한 줄씩 읽다가, 같은 order_id 만나면 같은 목록에 넣음
    if not orders:
        raise ValueError(f"{path}: 주문 이벤트가 없습니다.")
    return orders

# 같은 order_id로 양쪽을 대조하는 함수
def compare_orders(run_id, log_orders, db_rows, db_evidence):
    db_orders = {row["order_id"]: row for row in db_rows}
    counts = dict.fromkeys(EVENTS, 0)
    issues = {
        "duplicate_events": [],
        "conflicting_result_events": [],
        "requested_without_result": [],
        "committed_missing_in_db": [],
        "error_present_in_db": [],
        "db_without_requested": [],
        "common_value_mismatches": [],
    }
    orders = []

    # log_orders.keys() -> 로그 파일에 기록된 order_id 집합
    # db_orders.keys() -> 3309 DB에 들어있는 order_id 집합
    for order_id in sorted(log_orders.keys() | db_orders.keys()): # 둘 중 한 곳에만 기록된 주문도 놓치지않기 위해 |
        log_events = log_orders.get(order_id, []) # order_id에 해당하는 log 이벤트 리스트 꺼내기
        db_row = db_orders.get(order_id) # # order_id에 해당하는 db 행 꺼내기
        event_counts = Counter(event["event"] for event in log_events)
        for event in event_counts:
            counts[event] += 1
        results = [event for event in RESULT_EVENTS if event in event_counts]
        duplicates = {event: count for event, count in event_counts.items() if count > 1}
        if duplicates: # 같은 이벤트(requested, committed 등)가 한 주문에 2번 이상 찍혔는지 검사
            issues["duplicate_events"].append({"order_id": order_id, "counts": duplicates})
        if len(results) > 1: # 결과 이벤트(committed, insert_failed, commit_unknown) 중 서로 다른 결과가 한 주문에 여러 개 섞였는지 검사
            issues["conflicting_result_events"].append({"order_id": order_id, "events": results})
        if "requested" in event_counts and not results: # 요청(requested)만 남고 결과 이벤트가 없는 상태인지
            issues["requested_without_result"].append(order_id)
        if "committed" in event_counts and db_row is None: # 로그와 db(3309)간의 불일치 검사
            issues["committed_missing_in_db"].append(order_id)
        if db_row is not None:
            if "requested" not in event_counts: # 로그 x, db에만 o
                issues["db_without_requested"].append(order_id)
            error_events = [event for event in results if event != "committed"]
            if error_events: # insert_failed나 commit_unknown 같은 실패/불확실 로그가 있는데 db에는 데이터가 들어간 경우
                issues["error_present_in_db"].append({"order_id": order_id, "events": error_events})
            for field in ("run_id", "order_number"): # 로그에 적힌 run_id나 order_number 값과 DB 행의 값이 서로 다른 경우
                log_values = sorted({event[field] for event in log_events})
                if log_values and log_values != [db_row[field]]:
                    issues["common_value_mismatches"].append(
                        {"order_id": order_id, "field": field, "log": log_values, "db": db_row[field]}
                    )
        orders.append({
            "order_id": order_id,
            "log_order_numbers": sorted({event["order_number"] for event in log_events}),
            "log_events": dict(event_counts),
            "logged_errors": [event["error"] for event in log_events if "error" in event],
            "db_order": db_row,
        })

    return {
        "run_id": run_id,
        "db_port": 3309,
        "db_evidence": db_evidence,
        "compared_fields": list(COMPARE_FIELDS),
        "unique_log_orders": len(log_orders),
        "db_orders": len(db_orders),
        "log_order_counts": counts,
        "issue_counts": {name: len(entries) for name, entries in issues.items()},
        "issues": issues,
        "orders": orders,
    }

# compare_orders로 만든 검증 결과를 JSON파일로 저장하는 함수
def save_report(report, output_dir):
    output_dir.mkdir(parents=True, exist_ok=True)
    path = output_dir / f"verification-{report['run_id']}.json"
    path.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("run_ids", nargs="+", metavar="RUN_ID")
    parser.add_argument("--output-dir", type=Path, default=LAB_DIR / "results" / "live")
    args = parser.parse_args()
    if any(not is_order_key(run_id) for run_id in args.run_ids):
        parser.error("RUN_ID는 소문자 16진수 32자리여야 합니다.")

    from mysql import connector

    try:
        logs = {
            run_id: read_log(LAB_DIR / "logs" / f"orders-{run_id}.jsonl", run_id)
            for run_id in args.run_ids
        }
        # mysql 연결 생성
        username = input("MySQL 사용자명 [root]: ").strip() or "root"
        password = getpass("MySQL 비밀번호: ")

        # 3309 port 접속한 뒤 run_id 별로 주문 조회
        with connector.connect(
                host="127.0.0.1", port=3309, user=username, password=password, connection_timeout=5
        ) as connection:
            with connection.cursor(dictionary=True) as cursor:
                cursor.execute("SELECT @@port AS connected_port")
                if cursor.fetchone()["connected_port"] != 3309:
                    raise ValueError("조회 대상은 MySQL 포트 3309여야 합니다.")
                reports = []
                for run_id, log_orders in logs.items():
                    cursor.execute(ORDER_QUERY, (run_id,))
                    # 불일치 검사
                    reports.append(compare_orders(run_id, log_orders, cursor.fetchall(), "live_mysql"))
        for report in reports:
            # 검증 결과 저장
            path = save_report(report, args.output_dir)
            committed = report["log_order_counts"]["committed"]
            missing = report["issue_counts"]["committed_missing_in_db"]
            print(
                f"{report['run_id']} | DB {report['db_orders']}건 | "
                f"committed {committed}건 중 3309 누락 {missing}건"
            )
            print(f"결과 파일 {path}")
    except (OSError, ValueError, connector.Error) as error:
        print(f"검증 실패: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
