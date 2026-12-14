-- member_id, order_status를 조회해서 기존 복합 인덱스가 이 쿼리를 커버하는지 확인.

-- 회원 417의 취소 주문을 인덱스만으로 조회할 수 있는지 확인함.
EXPLAIN
SELECT member_id, order_status
FROM index_lab.orders
WHERE member_id = 417
  AND order_status = 'CANCELED';

-- 실제 실행에서 커버링 인덱스 조회 여부와 반환 행 수를 확인함.
EXPLAIN ANALYZE
SELECT member_id, order_status
FROM index_lab.orders
WHERE member_id = 417
  AND order_status = 'CANCELED';