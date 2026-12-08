param(
    [string]$SerialPort = "COM3",
    [int]$Baud = 115200,
    [int]$ListenPort = 25363,
    [string]$ListenAddress = "127.0.0.1"
)

$ErrorActionPreference = "Stop"

$script:Serial = $null

function Write-BridgeLog {
    param([string]$Message, [string]$Level = '信息')
    $ts = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"
    Write-Host "[$ts] [$Level] $Message"
}

function Close-GalakuSerial {
    param([switch]$SendStop)

    if ($null -eq $script:Serial) {
        return
    }

    Write-BridgeLog "准备关闭串口 $SerialPort；发送停止命令：$([bool]$SendStop)"

    try {
        if ($script:Serial.IsOpen -and $SendStop) {
            try {
                $script:Serial.Write("STOP`n")
                Write-BridgeLog "串口发送：STOP"
                Start-Sleep -Milliseconds 150
            } catch {
                Write-BridgeLog "关闭时发送 STOP 失败：$($_.Exception.Message)" '警告'
            }
        }
    } finally {
        try {
            if ($script:Serial.IsOpen) {
                $script:Serial.Close()
            }
        } finally {
            $script:Serial.Dispose()
            $script:Serial = $null
            Write-BridgeLog "串口资源已释放：$SerialPort"
        }
    }
}

function Open-GalakuSerial {
    Close-GalakuSerial

    Write-BridgeLog "正在打开串口 $SerialPort，波特率 $Baud，数据格式 8N1，DTR/RTS 关闭"

    $sp = [System.IO.Ports.SerialPort]::new($SerialPort, $Baud, [System.IO.Ports.Parity]::None, 8, [System.IO.Ports.StopBits]::One)
    $sp.DtrEnable = $false
    $sp.RtsEnable = $false
    $sp.ReadTimeout = 200
    $sp.WriteTimeout = 1000
    $sp.NewLine = "`n"
    $sp.Open()

    Write-BridgeLog '串口已打开，等待设备启动 3 秒'

    Start-Sleep -Seconds 3
    try {
        $sp.DiscardInBuffer()
        $sp.DiscardOutBuffer()
        Write-BridgeLog '串口输入和输出缓冲区已清空'
    } catch {
        Write-BridgeLog "清理串口缓冲区失败：$($_.Exception.Message)" '警告'
    }

    $script:Serial = $sp
    Write-BridgeLog '开始发送 PING 检查设备通信'
    Send-GalakuSerialLine -Line "PING" -NoRetry | Out-Null
    Start-Sleep -Milliseconds 800

    $reply = ""
    try {
        $reply = $script:Serial.ReadExisting().Trim()
    } catch {
        Write-BridgeLog "读取启动后的串口数据失败：$($_.Exception.Message)" '警告'
    }

    if ($reply.Length -gt 0) {
        Write-BridgeLog "串口 $SerialPort 启动后剩余数据：$reply"
    } else {
        Write-BridgeLog "串口 $SerialPort 初始化完成；启动后没有额外数据"
    }
}

function Ensure-GalakuSerial {
    if ($null -eq $script:Serial -or -not $script:Serial.IsOpen) {
        Write-BridgeLog "串口未连接，准备重新打开 $SerialPort" '警告'
        Open-GalakuSerial
    }
}

function Select-GalakuProtocolReply {
    param(
        [string]$RawReply,
        [string]$CommandLine
    )

    if ([string]::IsNullOrWhiteSpace($RawReply)) {
        return ""
    }

    $protocolLines = @(
        $RawReply -split "\r?\n" |
            ForEach-Object { $_.Trim() } |
            Where-Object {
                $_.Length -gt 0 -and
                ($_ -match '^(PONG|STATUS\b|OK\b|ERR\b|SERVICES\b)')
            }
    )

    if ($protocolLines.Count -eq 0) {
        return ""
    }

    $verb = (($CommandLine.Trim() -split '\s+', 2)[0]).ToUpperInvariant()
    $expectedPattern = switch ($verb) {
        "PING" { '^PONG$' }
        "STATUS" { '^STATUS\b' }
        "SCAN" { '^OK SCAN\b' }
        "SERVICES" { '^(OK SERVICES\b|SERVICES failed\b|ERR\b)' }
        "SET" { '^OK SET\b' }
        "HIT" { '^OK HIT\b' }
        "STOP" { '^OK STOP\b' }
        default { '^(PONG|STATUS\b|OK\b|ERR\b|SERVICES\b)' }
    }

    $matches = @($protocolLines | Where-Object { $_ -match $expectedPattern })
    if ($matches.Count -gt 0) {
        return $matches[-1]
    }

    return $protocolLines[-1]
}

function Send-GalakuSerialLine {
    param(
        [Parameter(Mandatory = $true)][string]$Line,
        [switch]$NoRetry
    )

    Ensure-GalakuSerial

    $timer = [System.Diagnostics.Stopwatch]::StartNew()

    try {
        $script:Serial.Write("$Line`n")
        Write-BridgeLog "TCP → 串口：$Line"
    } catch {
        if ($NoRetry) {
            throw
        }

        Write-BridgeLog "串口写入失败，正在重连 ${SerialPort} 并重试：$($_.Exception.Message)" '警告'
        Open-GalakuSerial
        $script:Serial.Write("$Line`n")
        Write-BridgeLog "串口重连成功，已重发：$Line"
    }

    Start-Sleep -Milliseconds 900

    $reply = ""
    try {
        $rawReply = $script:Serial.ReadExisting().Trim()
        if ($rawReply.Length -gt 0) {
            Write-BridgeLog "串口原始回复：$rawReply"
            $reply = Select-GalakuProtocolReply -RawReply $rawReply -CommandLine $Line
            if ($reply.Length -gt 0 -and $reply -ne $rawReply) {
                Write-BridgeLog "已从串口输出中选取协议回复：$reply"
            }
        }
    } catch {
        Write-BridgeLog "读取串口回复失败：$($_.Exception.Message)" '警告'
    }

    $timer.Stop()
    if ($reply.Length -eq 0) {
        Write-BridgeLog "命令处理完成，耗时 $($timer.ElapsedMilliseconds) 毫秒；未收到可用协议回复" '警告'
    } else {
        Write-BridgeLog "命令处理完成，耗时 $($timer.ElapsedMilliseconds) 毫秒"
    }

    return $reply
}

Write-BridgeLog "正在启动通信桥：串口 ${SerialPort}，波特率 $Baud，TCP ${ListenAddress}:$ListenPort"
Open-GalakuSerial

$listenIp = [System.Net.IPAddress]::Parse($ListenAddress)
$listener = [System.Net.Sockets.TcpListener]::new($listenIp, $ListenPort)
$listener.Server.SetSocketOption([System.Net.Sockets.SocketOptionLevel]::Socket, [System.Net.Sockets.SocketOptionName]::ReuseAddress, $true)
$listener.Start()
Write-BridgeLog "TCP 服务已启动，正在监听 ${ListenAddress}:$ListenPort；等待客户端连接"

try {
    while ($true) {
        $client = $listener.AcceptTcpClient()
        $remote = $client.Client.RemoteEndPoint
        Write-BridgeLog "客户端已连接：$remote"

        try {
            $stream = $client.GetStream()
            $reader = [System.IO.StreamReader]::new($stream, [System.Text.Encoding]::ASCII, $false, 1024, $true)
            $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
            $writer = [System.IO.StreamWriter]::new($stream, $utf8NoBom, 1024, $false)
            $writer.NewLine = "`n"
            $writer.AutoFlush = $true

            while ($true) {
                $line = $reader.ReadLine()
                if ($null -eq $line) {
                    Write-BridgeLog "客户端已结束发送：$remote"
                    break
                }

                $line = $line.Trim()
                if ($line.Length -eq 0) {
                    continue
                }
                if ($line.Length -gt 64) {
                    Write-BridgeLog "拒绝来自 $remote 的过长命令，长度 $($line.Length)，上限 64 字符" '警告'
                    $writer.WriteLine("ERR command too long")
                    continue
                }

                Write-BridgeLog "收到客户端 $remote 的命令：$line"

                $reply = Send-GalakuSerialLine -Line $line
                if ($reply.Length -gt 0) {
                    $writer.WriteLine($reply)
                    Write-BridgeLog "已向客户端 $remote 返回设备回复：$reply"
                } else {
                    $writer.WriteLine("OK SENT $line")
                    Write-BridgeLog "已向客户端 $remote 返回兜底响应 OK SENT；这不代表设备确认执行" '警告'
                }
            }
        } catch {
            Write-BridgeLog "客户端 ${remote} 通信异常：$($_.Exception.Message)" '错误'
        } finally {
            try {
                $client.Close()
            } catch {
            }
            Write-BridgeLog "客户端已断开：$remote；继续等待连接"
        }
    }
} finally {
    Write-BridgeLog '正在停止 TCP 监听并关闭串口'
    try {
        $listener.Stop()
    } catch {
    }
    Close-GalakuSerial -SendStop
    Write-BridgeLog '通信桥已停止'
}
