param(
    [string]$BridgeAddress = '127.0.0.1',
    [int]$BridgePort = 25363,
    [string]$StateFile = (Join-Path $env:USERPROFILE 'Zomboid\Lua\pzesphit-state.txt'),
    [string]$HitFile = (Join-Path $env:USERPROFILE 'Zomboid\Lua\pzesphit-hit.txt')
)

$ErrorActionPreference = 'Stop'
$lastSend = [System.Diagnostics.Stopwatch]::StartNew()
$lastSend.Reset()
$lastWarning = [DateTime]::MinValue
$stateMaxAgeMs = 500

function Log([string]$message) {
    Write-Host "[$(Get-Date -Format 'HH:mm:ss.fff')] $message"
}

function Get-ActiveState {
    try {
        if (-not (Test-Path -LiteralPath $StateFile)) { return $false }
        $file = [System.IO.File]::Open($StateFile, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
        try {
            $reader = [System.IO.StreamReader]::new($file, [System.Text.Encoding]::UTF8)
            try { $line = $reader.ReadLine() } finally { $reader.Dispose() }
        } finally { $file.Dispose() }
        if ($null -eq $line -or $line -notmatch '^(\d+),([01]),([01])$') { return $false }
        $timestamp = [long]$Matches[1]
        $age = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() - $timestamp
        return $age -ge 0 -and $age -le $stateMaxAgeMs -and ($Matches[2] -eq '1' -or $Matches[3] -eq '1')
    } catch {
        return $false
    }
}

Log "等待游戏状态：$StateFile"
Log "目标桥接地址：${BridgeAddress}:$BridgePort；不积压旧通知"

while ($true) {
    if ((-not $lastSend.IsRunning -or $lastSend.ElapsedMilliseconds -ge 100) -and (Get-ActiveState)) {
        $client = [System.Net.Sockets.TcpClient]::new()
        try {
            $connect = $client.BeginConnect($BridgeAddress, $BridgePort, $null, $null)
            if (-not $connect.AsyncWaitHandle.WaitOne(500)) { throw '连接超时' }
            $client.EndConnect($connect)
            if (Get-ActiveState) {
                $client.ReceiveTimeout = 3000
                $stream = $client.GetStream()
                $bytes = [System.Text.Encoding]::ASCII.GetBytes("HIT 1`n")
                $stream.Write($bytes, 0, $bytes.Length)
                $stream.Flush()
                $lastSend.Restart()
                Log '已发送 HIT 1'
                try {
                    [System.IO.File]::WriteAllText($HitFile, [string][DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds())
                } catch { Log "写入头顶提示失败：$($_.Exception.Message)" }
                $reader = [System.IO.StreamReader]::new($stream, [System.Text.Encoding]::UTF8)
                try {
                    $reply = $reader.ReadLine()
                    if ($null -ne $reply) { Log "桥接回复：$reply" }
                } catch { Log "已发送，但未收到桥接回复：$($_.Exception.Message)" }
            }
        } catch {
            if (([DateTime]::UtcNow - $lastWarning).TotalSeconds -ge 5) {
                Log "连接或发送失败：$($_.Exception.Message)"
                $lastWarning = [DateTime]::UtcNow
            }
            Start-Sleep -Milliseconds 500
        } finally { $client.Dispose() }
    }
    Start-Sleep -Milliseconds 20
}
