# Deploy-ZabbixAgent.ps1
# Run from DC-01 (Elevated PowerShell) to silently install Zabbix Agent 2 across domain servers

$ZabbixServer = "192.168.10.40"
$MsiSource    = "C:\Installers\zabbix_agent2-8.0.0-windows-amd64-openssl.msi"
$Servers      = @("SRV-02", "VPN-01", "RDS-01", "PKI-01")

foreach ($Server in $Servers) {
    Write-Host "Deploying to $Server..." -ForegroundColor Cyan

    # Copy MSI to remote server
    $RemoteDir = "\\$Server\C$\Temp"
    if (-not (Test-Path $RemoteDir)) { New-Item -Path $RemoteDir -ItemType Directory | Out-Null }
    Copy-Item -Path $MsiSource -Destination $RemoteDir -Force

    # Silent install via WinRM and verify service status
    Invoke-Command -ComputerName $Server -ScriptBlock {
        param($ZbxIP, $HostName)
        $MsiPath = "C:\Temp\zabbix_agent2-8.0.0-windows-amd64-openssl.msi"
        Start-Process msiexec.exe -ArgumentList "/i `"$MsiPath`" /qn SERVER=$ZbxIP SERVERACTIVE=$ZbxIP HOSTNAME=$HostName" -Wait
        Get-Service -Name "Zabbix Agent 2" | Select-Object MachineName, Status
    } -ArgumentList $ZabbixServer, $Server
}
