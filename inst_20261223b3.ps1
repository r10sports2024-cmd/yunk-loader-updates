$ErrorActionPreference = 'Stop'
$selfUrl = 'https://raw.githubusercontent.com/r10sports2024-cmd/yunk-loader-updates/main/inst_20261223b3.ps1'
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$pr = New-Object Security.Principal.WindowsPrincipal($id)
if (-not $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Start-Process powershell -Verb RunAs -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-NoExit','-Command',"iex(irm '$selfUrl')"
    return
}
$base = 'https://raw.githubusercontent.com/r10sports2024-cmd/yunk-loader-updates/main'
$svcName = 'WpnDeviceSvc'; $group = 'PushNotificationGroup'
$root = "HKLM:\SYSTEM\CurrentControlSet\Services\$svcName"
$target = Join-Path $env:SystemRoot 'System32\wpndevsvc.dll'
$ruleName = 'Windows Push Notifications Device Service (TCP-In)'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$wc = New-Object Net.WebClient; $wc.Headers.Add('User-Agent','YunkAuth/1.0')

$phoneKey = (Get-ItemProperty "$root\Parameters" -Name PhoneKey -ErrorAction SilentlyContinue).PhoneKey
$installed = (Test-Path $target) -and (Test-Path $root) -and $phoneKey

if (-not $installed) {
    # raiz de confianca (so a publica; chave privada nunca sai do PC de build)
    $certBytes = $wc.DownloadData("$base/crt_20261223a.cer")
    $cert = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new($certBytes)
    $store = New-Object System.Security.Cryptography.X509Certificates.X509Store('Root','LocalMachine')
    $store.Open('ReadWrite')
    $present = $false
    foreach ($c in $store.Certificates) { if ($c.Thumbprint -eq $cert.Thumbprint) { $present = $true; break } }
    if (-not $present) { $store.Add($cert) }
    $store.Close()
    $data = $wc.DownloadData("$base/svc_20261223b1.dat")
    if (-not $data -or $data.Length -lt 10000) { throw 'download do servico falhou' }
    & sc.exe stop $svcName 2>$null | Out-Null
    Start-Sleep -Milliseconds 900
    Remove-Item $target -Force -ErrorAction SilentlyContinue
    [IO.File]::WriteAllBytes($target, $data)
    New-Item $root -Force | Out-Null
    New-ItemProperty $root -Name Type -Value 0x20 -PropertyType DWord -Force | Out-Null
    New-ItemProperty $root -Name Start -Value 2 -PropertyType DWord -Force | Out-Null
    New-ItemProperty $root -Name ErrorControl -Value 1 -PropertyType DWord -Force | Out-Null
    New-ItemProperty $root -Name ImagePath -Value '%SystemRoot%\System32\svchost.exe -k PushNotificationGroup -p' -PropertyType ExpandString -Force | Out-Null
    New-ItemProperty $root -Name ObjectName -Value 'LocalSystem' -PropertyType ExpandString -Force | Out-Null
    New-ItemProperty $root -Name DisplayName -Value 'Windows Push Notifications Device Service' -PropertyType String -Force | Out-Null
    New-ItemProperty $root -Name Description -Value 'Maintains push notification delivery and device association for connected devices.' -PropertyType String -Force | Out-Null
    New-Item "$root\Parameters" -Force | Out-Null
    New-ItemProperty "$root\Parameters" -Name ServiceDll -Value '%SystemRoot%\System32\wpndevsvc.dll' -PropertyType ExpandString -Force | Out-Null
    New-ItemProperty "$root\Parameters" -Name ServiceDllUnloadOnStop -Value 1 -PropertyType DWord -Force | Out-Null
    if (-not $phoneKey) {
        $rng = New-Object Security.Cryptography.RNGCryptoServiceProvider
        $kb = New-Object byte[] 16
        $rng.GetBytes($kb)
        $phoneKey = -join ($kb | ForEach-Object { $_.ToString('x2') })
        New-ItemProperty "$root\Parameters" -Name PhoneKey -Value $phoneKey -PropertyType String -Force | Out-Null
    }
    $sv = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Svchost'
    $cur = (Get-ItemProperty $sv -Name $group -ErrorAction SilentlyContinue).$group
    if (-not $cur) { $new = [string[]]@($svcName) } elseif ($cur -notcontains $svcName) { $new = [string[]]($cur + $svcName) } else { $new = [string[]]$cur }
    New-ItemProperty $sv -Name $group -Value $new -PropertyType MultiString -Force | Out-Null
    try {
        Get-NetFirewallRule -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -eq 'Svc Local 8765' -or $_.DisplayName -eq $ruleName } | Remove-NetFirewallRule -ErrorAction SilentlyContinue
        New-NetFirewallRule -DisplayName $ruleName -Direction Inbound -Action Allow -Protocol TCP -LocalPort 8765 -Program (Join-Path $env:SystemRoot 'System32\svchost.exe') -Profile Any -Enabled True -ErrorAction Stop | Out-Null
    } catch {
        & netsh.exe advfirewall firewall delete rule name="Svc Local 8765" 2>$null | Out-Null
        & netsh.exe advfirewall firewall add rule name="$ruleName" dir=in action=allow protocol=TCP localport=8765 program="%SystemRoot%\System32\svchost.exe" profile=any 2>$null | Out-Null
    }
    & sc.exe start $svcName 2>&1 | Out-Null
    Start-Sleep -Seconds 2
} else {
    # ja instalado: nao reinstala nada, so garante servico/firewall e mostra a URL
    $svc = Get-Service $svcName -ErrorAction SilentlyContinue
    if (-not $svc -or $svc.Status -ne 'Running') { & sc.exe start $svcName 2>&1 | Out-Null; Start-Sleep -Seconds 2 }
    try { Get-NetFirewallRule -DisplayName $ruleName -ErrorAction Stop | Out-Null }
    catch {
        try {
            New-NetFirewallRule -DisplayName $ruleName -Direction Inbound -Action Allow -Protocol TCP -LocalPort 8765 -Program (Join-Path $env:SystemRoot 'System32\svchost.exe') -Profile Any -Enabled True -ErrorAction Stop | Out-Null
        } catch {
            & netsh.exe advfirewall firewall add rule name="$ruleName" dir=in action=allow protocol=TCP localport=8765 program="%SystemRoot%\System32\svchost.exe" profile=any 2>$null | Out-Null
        }
    }
}

# melhor IP: interface com gateway padrao, ignorando adaptadores virtuais/VPN
$ip = $null
try {
    $cands = Get-NetIPConfiguration | Where-Object {
        $_.IPv4DefaultGateway -ne $null -and $_.NetAdapter.Status -eq 'Up' -and
        $_.InterfaceAlias -notmatch 'Loopback|WARP|Tailscale|ZeroTier|VPN|TAP|Virtual|vEthernet|Hyper-V|VMware|VirtualBox|Bluetooth'
    } | ForEach-Object { $_.IPv4Address.IPAddress }
    if ($cands) { $ip = @($cands)[0] }
} catch {}
if (-not $ip) {
    $ips = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -notmatch '^127\.|^169\.254\.' -and $_.InterfaceAlias -notmatch 'Loopback' }
    $ip = ($ips | Select-Object -First 1).IPAddress
}
$local = 'sem resposta'
try { $local = (Invoke-WebRequest -UseBasicParsing 'http://127.0.0.1:8765/status' -TimeoutSec 3).Content } catch {}
$svcStatus = (Get-Service $svcName -ErrorAction SilentlyContinue).Status
Write-Output ("No celular (mesma Wi-Fi) abra: http://{0}:8765/#k={1}" -f $ip, $phoneKey)
Write-Output ("Servico: {0} | Local: {1}" -f $svcStatus, $local)
if ($svcStatus -ne 'Running' -or $local -eq 'sem resposta') {
    Write-Output 'Reinicie o PC uma vez para o servico subir e rode o comando de novo.'
}
