-- 1. 측정 대상: 기존 복합 인덱스로 취소 주문을 찾은 뒤 주문 행에서 amount를 읽음.
-- MySQL은 이 SELECT의 실행 시간을 Performance Schema에 기록함.
SELECT amount
FROM index_lab.orders FORCE INDEX (idx_orders_member_id_order_status)
WHERE member_id = 417
  AND order_status = 'CANCELED';

-- 2. 측정 기록 조회: 현재 연결에서 위 SELECT를 실행한 최신 기록을 읽음.
-- EVENT_ID로 새 실행인지 확인하고, ROWS_SENT로 반환 행 수를 확인함.
-- TIMER_WAIT을 1,000,000으로 나누어 피코초를 마이크로초(µs)로 변환함.
SELECT e.EVENT_ID,
       e.SQL_TEXT,
       e.ROWS_SENT,
       ROUND(e.TIMER_WAIT / 1000000, 3) AS duration_us
FROM performance_schema.events_statements_history AS e
JOIN performance_schema.threads AS t ON t.THREAD_ID = e.THREAD_ID
WHERE t.PROCESSLIST_ID = CONNECTION_ID()
  AND e.SQL_TEXT LIKE 'SELECT amount%'
  AND LOCATE('FORCE INDEX (idx_orders_member_id_order_status)', e.SQL_TEXT) > 0
ORDER BY e.EVENT_ID DESC
LIMIT 1;
