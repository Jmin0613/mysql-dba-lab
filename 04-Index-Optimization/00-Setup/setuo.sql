-- MySQL Workbench의 로컬 MySQL 연결(3306)에서 실행함.

-- 인덱스 실습용 스키마와 주문 테이블 생성
CREATE SCHEMA index_lab DEFAULT CHARACTER SET utf8mb4;

-- 기준 측정에 사용할 주문 테이블. 초기에는 기본 키만 생성함.
CREATE TABLE index_lab.orders (
                                  order_id BIGINT UNSIGNED NOT NULL,
                                  member_id INT UNSIGNED NOT NULL,
                                  order_status VARCHAR(16) NOT NULL,
                                  ordered_at DATETIME NOT NULL,
                                  amount DECIMAL(12, 2) NOT NULL,
                                  memo VARCHAR(120) NOT NULL,
                                  PRIMARY KEY (order_id)
) ENGINE = InnoDB;