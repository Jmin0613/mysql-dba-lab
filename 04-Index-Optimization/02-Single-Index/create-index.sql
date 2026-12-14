-- 회원별 주문 조회에 사용할 단일 인덱스를 생성함.
CREATE INDEX idx_orders_member_id
    ON index_lab.orders (member_id);