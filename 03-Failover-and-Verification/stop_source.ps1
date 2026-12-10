# 원본 Source 강제 종료 스크립트 (장애 재현 테스트용)

# port와 process 정보 조회
$stopSource = {
    $listener = Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort 3308 -State Listen -ErrorAction Stop
    $source = Get-CimInstance Win32_Process -Filter 'ProcessId = 13768' -ErrorAction Stop

    # 대상 일치 여부 검증
    if ($listener.OwningProcess -ne 13768 -or
        $source.Name -ne 'mysqld.exe' -or
        $source.CommandLine -notlike '*--port=3308*' -or
        $source.CommandLine -notlike '*\mysql_workspace\source-data*') {
        throw 'Source 프로세스가 처음 확인한 대상과 일치하지 않습니다.'
    }

    # 검증 통과 시
    $process = Get-Process -Id 13768 -ErrorAction Stop
    "중단 명령 직전 UTC = $([DateTime]::UtcNow.ToString('o'))"

    # Stop-Process -Force로 process 종료
    Stop-Process -InputObject $process -Force -ErrorAction Stop
    "중단 명령 직후 UTC = $([DateTime]::UtcNow.ToString('o'))"

    # 5초 안에 종료 확인 안되면 에러 발생
    if (-not $process.WaitForExit(5000)) {
        throw '5초 안에 Source 프로세스 종료를 확인하지 못했습니다.'
    }

    # 강제 종료 완료 확인
    "종료 확인 UTC = $([DateTime]::UtcNow.ToString('o'))"
}