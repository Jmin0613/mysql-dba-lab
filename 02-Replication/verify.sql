-- MySQL Workbench에서 단계별로 실행함.
-- Source는 3308, Replica는 3309으로, 두 인스턴스는 복제가 구성된 상태여야 함.
-- UPDATE와 DELETE를 실행할 때까지 같은 Source 연결을 사용함.
-- 첫 실행은 테스트 이름이 없는 Sakila를 기준으로 함.
-- 실습을 다시 실행할 때는 LAB_TEST, LAB_UPDATED, PAUSE_TEST를 아직 사용하지 않은 이름으로 바꿔야 함.

-- [Replica 3309] 초기 적재 확인. 실습에서는 200건과 67406.56을 확인
SELECT @@port AS port,
       (SELECT COUNT(*) FROM sakila.actor) AS actor_count,
       (SELECT SUM(amount) FROM sakila.payment) AS total_amount;

-- [Replica 3309] 복제 상태 확인
SHOW REPLICA STATUS;

-- [Source 3308] INSERT 후 테스트 행의 키를 같은 세션에 기록하기
INSERT INTO sakila.actor (first_name, last_name)
VALUES ('REPLICA', 'LAB_TEST');

SET @test_actor_id = LAST_INSERT_ID();
COMMIT;

-- [양쪽] INSERT 후 LAB_TEST, UPDATE 후 LAB_UPDATED, DELETE 후 빈 결과를 확인하기
SELECT @@port AS port, actor_id, first_name, last_name
FROM sakila.actor
WHERE first_name = 'REPLICA'
  AND last_name IN ('LAB_TEST', 'LAB_UPDATED');

-- [Source 3308] UPDATE. 실행 후 위 조회로 양쪽 결과를 비교하기
UPDATE sakila.actor
SET last_name = 'LAB_UPDATED'
WHERE actor_id = @test_actor_id
  AND first_name = 'REPLICA'
  AND last_name = 'LAB_TEST';

COMMIT;

-- [Source 3308] DELETE.
DELETE FROM sakila.actor
WHERE actor_id = @test_actor_id
  AND first_name = 'REPLICA'
  AND last_name = 'LAB_UPDATED';

COMMIT;

-- [양쪽] 테스트 행이 삭제됐는지 확인하기
SELECT @@port AS port, COUNT(*) AS remaining_rows
FROM sakila.actor
WHERE first_name = 'REPLICA'
  AND last_name IN ('LAB_TEST', 'LAB_UPDATED');

-- [Replica 3309] 중단. 수신과 적용 스레드가 모두 No인지 확인하기
STOP REPLICA;
SHOW REPLICA STATUS;

-- [Source 3308] 복제가 중단된 동안 테스트 행을 추가하기
INSERT INTO sakila.actor (first_name, last_name)
VALUES ('REPLICA', 'PAUSE_TEST');

COMMIT;

-- [양쪽] 중단 중에는 Source 1건, Replica 0건을 확인하기
SELECT @@port AS port, COUNT(*) AS matching_rows
FROM sakila.actor
WHERE first_name = 'REPLICA'
  AND last_name = 'PAUSE_TEST';

-- [Replica 3309] 재개. 수신과 적용 스레드가 모두 Yes인지 확인하기
START REPLICA;
SHOW REPLICA STATUS;

-- [양쪽] 재개 후에는 양쪽 모두 1건으로 일치하는지 확인하기
SELECT @@port AS port, COUNT(*) AS matching_rows
FROM sakila.actor
WHERE first_name = 'REPLICA'
  AND last_name = 'PAUSE_TEST';
