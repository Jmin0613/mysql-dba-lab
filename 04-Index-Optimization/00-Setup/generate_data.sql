-- setup.sql 실행 후, 비어 있는 index_lab.orders에 실행함.
-- 0~499999의 일련번호를 사용하여 회원 1,000명에게 주문을 500건씩 생성함.
-- 회원별 주문 상태는 PAID 250건, SHIPPED 150건, PENDING 75건, CANCELED 25건으로 구성함.

INSERT INTO index_lab.orders (
    order_id, member_id, order_status, ordered_at, amount, memo
)
WITH digits AS (
    SELECT 0 AS digit UNION ALL SELECT 1 UNION ALL SELECT 2
    UNION ALL SELECT 3 UNION ALL SELECT 4 UNION ALL SELECT 5
    UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8
    UNION ALL SELECT 9
),
     order_numbers AS (
         SELECT
             d0.digit + d1.digit * 10 + d2.digit * 100
                 + d3.digit * 1000 + d4.digit * 10000 + d5.digit * 100000 AS n
         FROM digits AS d0
                  CROSS JOIN digits AS d1
                  CROSS JOIN digits AS d2
                  CROSS JOIN digits AS d3
                  CROSS JOIN digits AS d4
                  CROSS JOIN digits AS d5
         WHERE d5.digit < 5
     ),
     order_attributes AS (
         SELECT
             n,
             MOD(n, 1000) + 1 AS member_id,
             MOD(n DIV 1000 + MOD(n, 1000), 100) AS status_bucket
         FROM order_numbers
     )
SELECT
    n + 1,
    member_id,
    CASE
        WHEN status_bucket < 50 THEN 'PAID'
        WHEN status_bucket < 80 THEN 'SHIPPED'
        WHEN status_bucket < 95 THEN 'PENDING'
        ELSE 'CANCELED'
        END,
    TIMESTAMPADD(MINUTE, n, '2025-01-01 00:00:00'),
    (1000 + MOD(n * 73, 99000)) / 100.00,
    RPAD(CONCAT('Synthetic order ', n + 1, ' '), 100, '.')
FROM order_attributes
ORDER BY n;