-- 취소 주문의 결제 금액을 인덱스만으로 조회할 수 있도록 복합 인덱스를 생성함.
CREATE INDEX idx_orders_member_status_amount
    ON index_lab.orders (member_id, order_status, amount);