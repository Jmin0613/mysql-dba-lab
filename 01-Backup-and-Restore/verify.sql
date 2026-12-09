-- MySQL Sakila DB 백업 및 복원 검증 sql문
-- 검증 방법 : 해당 sql문을 원본(3308)과 복원 서버(3309)에서 각각 실행하여 비교

-- 1. 기본 테이블 16개의 행 수 비교하기.
SELECT @@port AS port, 'actor' AS table_name, COUNT(*) AS row_count FROM sakila.actor
UNION ALL SELECT @@port, 'address', COUNT(*) FROM sakila.address
UNION ALL SELECT @@port, 'category', COUNT(*) FROM sakila.category
UNION ALL SELECT @@port, 'city', COUNT(*) FROM sakila.city
UNION ALL SELECT @@port, 'country', COUNT(*) FROM sakila.country
UNION ALL SELECT @@port, 'customer', COUNT(*) FROM sakila.customer
UNION ALL SELECT @@port, 'film', COUNT(*) FROM sakila.film
UNION ALL SELECT @@port, 'film_actor', COUNT(*) FROM sakila.film_actor
UNION ALL SELECT @@port, 'film_category', COUNT(*) FROM sakila.film_category
UNION ALL SELECT @@port, 'film_text', COUNT(*) FROM sakila.film_text
UNION ALL SELECT @@port, 'inventory', COUNT(*) FROM sakila.inventory
UNION ALL SELECT @@port, 'language', COUNT(*) FROM sakila.language
UNION ALL SELECT @@port, 'payment', COUNT(*) FROM sakila.payment
UNION ALL SELECT @@port, 'rental', COUNT(*) FROM sakila.rental
UNION ALL SELECT @@port, 'staff', COUNT(*) FROM sakila.staff
UNION ALL SELECT @@port, 'store', COUNT(*) FROM sakila.store
ORDER BY table_name;

-- 2. 결제 금액 합계 비교하기. (원본 기준값은 67406.56)
SELECT @@port AS port, SUM(amount) AS payment_total
FROM sakila.payment;

-- 3. payment의 PK 1개와 FK 3개의 컬럼 및 참조 대상 비교하기.
-- (복원할 때 데이터 값뿐 아니라, 그 데이터를 지키는 규칙도 함께 복원됐는지 확인용)
SELECT @@port AS port,
       CONSTRAINT_NAME AS constraint_name,
       COLUMN_NAME AS column_name,
       REFERENCED_TABLE_NAME AS referenced_table,
       REFERENCED_COLUMN_NAME AS referenced_column
FROM information_schema.KEY_COLUMN_USAGE
WHERE TABLE_SCHEMA = 'sakila'
  AND TABLE_NAME = 'payment'
  AND (CONSTRAINT_NAME = 'PRIMARY' OR REFERENCED_TABLE_NAME IS NOT NULL)
ORDER BY CONSTRAINT_NAME, ORDINAL_POSITION;

-- 4. 결제 1번의 금액과 연결된 대여·영화 정보를 비교하기. (원본 기준값은 금액 2.99, 대여 ID 76, 영화 PATIENT SISTER)
-- (특정 결제가 원본과 같은 대여·영화에 연결되는지 확인용)
SELECT @@port AS port,
       p.payment_id,
       p.amount,
       r.rental_id,
       f.title
FROM sakila.payment AS p
         JOIN sakila.rental AS r ON r.rental_id = p.rental_id
         JOIN sakila.inventory AS i ON i.inventory_id = r.inventory_id
         JOIN sakila.film AS f ON f.film_id = i.film_id
WHERE p.payment_id = 1;