-- 보조 인덱스 없는 실행 계획 확인

-- 보조 인덱스 생성 전 인덱스 구성을 확인함.
SHOW INDEX FROM index_lab.orders;

-- 회원 417의 주문 조회 실행 계획을 확인함.
EXPLAIN
SELECT order_id, member_id, order_status, ordered_at, amount, memo
FROM index_lab.orders
WHERE member_id = 417;

-- 실제 실행 시 읽은 행 수와 반환한 행 수를 확인함.
EXPLAIN ANALYZE
SELECT order_id, member_id, order_status, ordered_at, amount, memo
FROM index_lab.orders
WHERE member_id = 417;