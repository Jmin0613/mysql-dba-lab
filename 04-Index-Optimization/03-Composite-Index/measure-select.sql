-- 일반 SELECT 실행 시간 측정

-- 회원 417의 취소 주문 조회 시간을 측정하고 결과를 CSV로 저장할 때 사용함.
SELECT order_id, member_id, order_status, ordered_at, amount, memo
FROM index_lab.orders
WHERE member_id = 417
  AND order_status = 'CANCELED';