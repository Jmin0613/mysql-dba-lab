-- amount를 조회하면서 기존 인덱스의 Index lookup과 새 인덱스의 Covering index lookup을 비교

-- 기존 인덱스로 주문을 찾은 뒤 주문 행에서 amount를 읽는지 확인함.
EXPLAIN ANALYZE
SELECT amount
FROM index_lab.orders FORCE INDEX (idx_orders_member_id_order_status)
WHERE member_id = 417
  AND order_status = 'CANCELED';

-- 새 인덱스만으로 amount를 반환하는지 확인함.
EXPLAIN ANALYZE
SELECT amount
FROM index_lab.orders FORCE INDEX (idx_orders_member_status_amount)
WHERE member_id = 417
  AND order_status = 'CANCELED';