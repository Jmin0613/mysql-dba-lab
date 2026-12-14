-- 회원 417의 취소 주문 조회 실행 계획을 확인함.
EXPLAIN
SELECT order_id, member_id, order_status, ordered_at, amount, memo
FROM index_lab.orders
WHERE member_id = 417
  AND order_status = 'CANCELED';

-- 실제 실행 시 읽은 행 수와 반환한 행 수를 확인함.
EXPLAIN ANALYZE
SELECT order_id, member_id, order_status, ordered_at, amount, memo
FROM index_lab.orders
WHERE member_id = 417
  AND order_status = 'CANCELED';