-- 회원과 주문 상태를 함께 조건으로 사용하는 조회를 위한 복합 인덱스를 생성함.
CREATE INDEX idx_orders_member_id_order_status
    ON index_lab.orders (member_id, order_status);