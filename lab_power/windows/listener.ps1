$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Any, 8080)
$listener.Server.SetSocketOption([System.Net.Sockets.SocketOptionLevel]::Socket, [System.Net.Sockets.SocketOptionName]::ReuseAddress, $true)
$listener.Start()

while ($true) {
    if ($listener.Pending()) {
        $client = $null
        try {
            $client = $listener.AcceptTcpClient()
            $stream = $client.GetStream()
            $reader = [System.IO.StreamReader]::new($stream)
            $line = $reader.ReadLine()

            $writer = [System.IO.StreamWriter]::new($stream)
            $writer.AutoFlush = $true

            if ($line -like "GET /ping*") {
                $writer.Write("HTTP/1.1 200 OK`r`nContent-Length: 2`r`nContent-Type: text/plain`r`nConnection: close`r`n`r`nOK")
                $writer.Flush()
            }
            elseif ($line -like "GET /shutdown*") {
                $writer.Write("HTTP/1.1 200 OK`r`nContent-Length: 2`r`nContent-Type: text/plain`r`nConnection: close`r`n`r`nOK")
                $writer.Flush()
                Start-Sleep -Milliseconds 150
                Start-Process shutdown.exe -ArgumentList "/s /t 0 /f" -NoNewWindow
            }
            else {
                $writer.Write("HTTP/1.1 404 Not Found`r`nContent-Length: 0`r`nConnection: close`r`n`r`n")
                $writer.Flush()
            }
        }
        catch {
            # Keep listener loop alive if a client disconnects early
        }
        finally {
            if ($null -ne $client) {
                $client.Close()
            }
        }
    }
    Start-Sleep -Milliseconds 100
}
