@echo off
:: Check for Administrator privileges and elevate if needed
net session >nul 2>&1
if %errorLevel% neq 0 (
    echo Requesting administrative privileges...
    powershell -Command "Start-Process '%~f0' -Verb RunAs"
    exit /b
)

:: Create target directory and copy listener script
mkdir "C:\LabPower" 2>nul
copy /y "%~dp0listener.ps1" "C:\LabPower\listener.ps1" >nul

:: 1. Disable Windows Fast Startup (helps Wake-on-LAN work reliably from shutdown)
reg add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Power" /v HiberbootEnabled /t REG_DWORD /d 0 /f >nul 2>&1

:: 2. Enable Wake-on-LAN Magic Packet on physical adapters
powershell -Command "Get-NetAdapter -Physical | Enable-NetAdapterPowerManagement -WakeOnMagicPacket -ErrorAction SilentlyContinue"
powershell -Command "Get-NetAdapterAdvancedProperty | Where-Object {$_.DisplayName -like '*Wake*' -or $_.DisplayName -like '*Magic*'} | Set-NetAdapterAdvancedProperty -DisplayValue 'Enabled' -ErrorAction SilentlyContinue"

:: 3. Allow inbound TCP port 8080 through Windows Firewall
netsh advfirewall firewall add rule name="LabPower Listener" dir=in action=allow protocol=TCP localport=8080 profile=any >nul 2>&1

:: 4. Register Scheduled Task at Startup under SYSTEM so it runs before user login
powershell -Command "$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-WindowStyle Hidden -ExecutionPolicy Bypass -File C:\LabPower\listener.ps1'; $trigger = New-ScheduledTaskTrigger -AtStartup; $principal = New-ScheduledTaskPrincipal -UserId 'NT AUTHORITY\SYSTEM' -LogonType ServiceAccount -RunLevel Highest; Register-ScheduledTask -TaskName 'LabPowerListener' -Action $action -Trigger $trigger -Principal $principal -Force" >nul

:: Start task immediately
powershell -Command "Start-ScheduledTask -TaskName 'LabPowerListener'" >nul

echo.
echo ========================================================
echo Setup complete! Listener ^& WoL are configured on Windows.
echo ========================================================
echo.
echo --------------------------------------------------------
echo              DEVICE NETWORK DETAILS
echo --------------------------------------------------------
powershell -Command "$local = (Get-NetAdapter -Physical | Where-Object {$_.Status -eq 'Up'} | Get-NetIPAddress -AddressFamily IPv4 | Where-Object {$_.IPAddress -notmatch '^(169\.254|127\.)'} | Select-Object -ExpandProperty IPAddress -First 1); $vpn = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object {$_.IPAddress -match '^100\.' -or $_.InterfaceAlias -match 'Tailscale|VPN'} | Select-Object -ExpandProperty IPAddress -First 1); if(!$vpn){$vpn='None / Not Connected'}; $mac = (Get-NetAdapter -Physical | Where-Object {$_.Status -eq 'Up'} | Select-Object -ExpandProperty MacAddress -First 1); Write-Host ' Local IP Address : ' $local -ForegroundColor Green; Write-Host ' VPN IP Address   : ' $vpn -ForegroundColor Yellow; Write-Host ' MAC Address      : ' $mac -ForegroundColor Cyan"
echo --------------------------------------------------------
echo Type these details directly into your app.
echo.
pause
