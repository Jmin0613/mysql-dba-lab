# python에서 mysql-connector-python이용해
# 3308 port의 sakila db에 접속한 뒤
# 연결 정보와 payment 테이블의 행 개수를 출력하고 연결을 안전하게 닫는
# 테스트 스크립트

# 본격적인 실습 전, 데이터가 잘 들어가고 읽히는지 자동화, 반복 검증하기 위한 기초 연결 확인입니다.

from getpass import getpass

import mysql.connector

# 접속 정보 입력
username = input("MySQL 사용자명: ")
password = getpass("MySQL 비밀번호: ")

# mysql 연결 생성
connection = mysql.connector.connect(
    host="127.0.0.1",
    port=3308,
    user=username,
    password=password,
    database="sakila",
    connection_timeout=5,
)

try:
    cursor = connection.cursor()

    # 쿼리 실행 및 결과 출력
    try:
        cursor.execute("SELECT @@port, DATABASE(), VERSION()")
        print("접속 결과:", cursor.fetchone())

        cursor.execute("SELECT COUNT(*) FROM payment")
        print("payment 행 수:", cursor.fetchone()[0])
    finally:
        cursor.close() # 해제
finally:
    connection.close() # 해제
