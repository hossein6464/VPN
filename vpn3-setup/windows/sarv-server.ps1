#Requires -Version 5.1
<#
.SYNOPSIS
    Shabtab Home multi-protocol VPN server for Windows 10 and 11 (native, no WSL needed).

.DESCRIPTION
    Same server as vpn3-setup/setup-multi.sh on macOS and Linux: one sing-box process, four ways in.
      1. VLESS + REALITY on TCP 443         looks like a normal TLS 1.3 visit to a real website
      2. VLESS + REALITY on a second port   for when 443 is interfered with
      3. Hysteria2 (UDP, obfuscated)        fastest when the carrier lets UDP through
      4. Shadowsocks 2022                   works with older clients

    The server runs as a hidden background task that starts when Windows starts (before anyone
    signs in) and comes back by itself if it ever stops.

    Most people never run this file directly: double-click "Setup Shabtab Home.cmd" instead.

    State lives in C:\ProgramData\Sarv-Server (readable by Administrators only):
      state.env         secrets and ports, same format as on macOS/Linux, so the folder can move
                        between computers and the links stay the same
      server.json       sing-box config, rebuilt from state.env on every setup
      client\           links and profile to send to the person connecting

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File sarv-server.ps1 setup
    powershell -ExecutionPolicy Bypass -File sarv-server.ps1 ddns
    powershell -ExecutionPolicy Bypass -File sarv-server.ps1 updates
    powershell -ExecutionPolicy Bypass -File sarv-server.ps1 setup -ServerHost my.ddns.net
    powershell -ExecutionPolicy Bypass -File sarv-server.ps1 status
    powershell -ExecutionPolicy Bypass -File sarv-server.ps1 links -Show
#>
param(
    [Parameter(Position = 0)]
    [ValidateSet('setup', 'start', 'stop', 'restart', 'status', 'links', 'test', 'uninstall', 'ddns', 'ddns-off', 'updates', 'updates-off')]
    [string]$Command = 'setup',
    # Address clients dial (a dynamic-DNS name is best). Saved for later runs.
    [string]$ServerHost = '',
    # Website REALITY imitates. Saved for later runs.
    [string]$RealitySni = '',
    # Folder with state.env (+ h2-cert.pem, h2-key.pem) from another computer, to keep the same links.
    [string]$ImportFrom = '',
    # DuckDNS name (the part before .duckdns.org) and token, for the ddns command. Asked if missing.
    [string]$DuckDomain = '',
    [string]$DuckToken = '',
    # Public ntfy servers where the updates command leaves the links, separated by spaces.
    [string]$UpdatePlaces = '',
    # Print the links (they contain the secrets).
    [switch]$Show,
    # Answer yes to every question (for unattended runs).
    [switch]$Yes,
    # Where state is kept. Default C:\ProgramData\Sarv-Server. Required off Windows (testing only).
    [string]$StateDir = ''
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'   # Invoke-WebRequest is very slow with the progress bar on 5.1

$SingBoxVersion = '1.14.10'
# SHA-256 of the official release archives from github.com/SagerNet/sing-box/releases
$SingBoxSha256 = @{
    'amd64' = 'd7511909646e200c4e37ca518755d9c111d890eb41db7314e88c92c5f8005a77'
    'arm64' = 'd222b986517aaf285e3ded7caa957dadf6f2a5b589ccad853b02fcf33025e2b4'
}
# The project was called Sarv before it was called Shabtab. Task, folder and firewall names keep the
# old name on purpose: changing them would leave a second copy running on PCs already set up.
$TaskName = 'Sarv VPN Server'
$FirewallGroup = 'Sarv VPN Server'
$IsWin = $env:OS -eq 'Windows_NT'

function Write-Ok($m)   { Write-Host "[OK]  $m" -ForegroundColor Green }
function Write-Warn($m) { Write-Host "[!]   $m" -ForegroundColor Yellow }
function Fail($m)       { throw $m }

if (-not $StateDir) {
    if ($IsWin) { $StateDir = Join-Path $env:ProgramData 'Sarv-Server' }
    else { Fail 'Off Windows this script is for testing only: pass -StateDir. Use setup-multi.sh to run a real server.' }
}
$StateFile  = Join-Path $StateDir 'state.env'
$ServerJson = Join-Path $StateDir 'server.json'
$H2Cert     = Join-Path $StateDir 'h2-cert.pem'
$H2Key      = Join-Path $StateDir 'h2-key.pem'
$LogFile    = Join-Path $StateDir 'sing-box.log'
$PidFile    = Join-Path $StateDir 'sing-box.pid'   # only used off Windows
$ClientDir  = Join-Path $StateDir 'client'
$BinDir     = Join-Path $StateDir 'bin'
$DdnsEnv    = Join-Path $StateDir 'ddns.env'
$DdnsScript = Join-Path $StateDir 'ddns-update.ps1'
$DdnsLast   = Join-Path $StateDir 'ddns.last'
$DdnsTask   = 'Sarv DuckDNS'
$UpdatesEnv    = Join-Path $StateDir 'updates.env'
$UpdatesKey    = Join-Path $StateDir 'updates-key.pem'
$UpdatesScript = Join-Path $StateDir 'updates-send.ps1'
$UpdatesLast   = Join-Path $StateDir 'updates.last'
$UpdatesSent   = Join-Path $StateDir 'updates.sent'
$UpdatesTask   = 'Sarv Link Updates'

if ($IsWin) {
    $SingBox = Join-Path $BinDir 'sing-box.exe'
    $Curl = 'curl.exe'   # "curl" is an alias for Invoke-WebRequest in Windows PowerShell
    $NullDevice = 'NUL'
} else {
    $cmd = Get-Command sing-box -ErrorAction SilentlyContinue
    $SingBox = if ($cmd) { $cmd.Source } else { '' }
    $Curl = 'curl'
    $NullDevice = '/dev/null'
}

# ---------------------------------------------------------------- small helpers

# UTF-8 without BOM and with LF line endings, like the macOS/Linux scripts write.
function Write-TextFile([string]$Path, [string]$Text) {
    [IO.File]::WriteAllText($Path, ($Text -replace "`r`n", "`n"), (New-Object Text.UTF8Encoding $false))
}

# JSON wants forward slashes; Go on Windows accepts them.
function ConvertTo-JsonPath([string]$Path) { $Path -replace '\\', '/' }

function Get-RandomBytes([int]$Count) {
    $b = New-Object byte[] $Count
    [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b)
    return , $b
}
function Get-RandomHex([int]$Bytes) { -join ((Get-RandomBytes $Bytes) | ForEach-Object { $_.ToString('x2') }) }
function Get-Sha256([byte[]]$Data) { [Security.Cryptography.SHA256]::Create().ComputeHash($Data) }
function ConvertTo-Hex([byte[]]$Data) { -join ($Data | ForEach-Object { $_.ToString('x2') }) }

# Same set as the bash urlencode: keep A-Z a-z 0-9 . ~ _ - , escape the rest as %XX.
function ConvertTo-UrlEncoded([string]$s) { [Uri]::EscapeDataString($s) }

function Test-Admin {
    if (-not $IsWin) { return $true }
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    return (New-Object Security.Principal.WindowsPrincipal $id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Confirm-Step([string]$Question) {
    if ($Yes) { return $true }
    $a = Read-Host "$Question [Y/n]"
    return ($a -eq '' -or $a -match '^[Yy]')
}

function Invoke-SingBox {
    # Windows PowerShell 5.1 turns any stderr line into a terminating error under 'Stop'.
    $ErrorActionPreference = 'Continue'
    $out = & $SingBox @args 2>&1
    if ($LASTEXITCODE -ne 0) { Fail "sing-box $($args -join ' ') failed: $out" }
    return $out
}

# ---------------------------------------------------------------- state.env (shared format with bash)

$StateKeys = @('SERVER_HOST', 'REALITY_PORT', 'REALITY_ALT_PORT', 'REALITY_SNI', 'REALITY_PRIVATE_KEY',
    'REALITY_PUBLIC_KEY', 'REALITY_SHORT_ID', 'VLESS_UUID', 'H2_PORT', 'H2_SNI', 'H2_PASSWORD',
    'H2_OBFS_PASSWORD', 'SS_PORT', 'SS_METHOD', 'SS_PASSWORD')
$NumericKeys = @('REALITY_PORT', 'REALITY_ALT_PORT', 'H2_PORT', 'SS_PORT')

function Read-State {
    if (-not (Test-Path $StateFile)) { Fail "No server state found. Run setup first." }
    $s = @{}
    foreach ($line in (Get-Content $StateFile)) {
        if ($line -match '^\s*([A-Z0-9_]+)=(.*)$') {
            $s[$Matches[1]] = $Matches[2].Trim().Trim('"')
        }
    }
    foreach ($k in $StateKeys) {
        if (-not $s.ContainsKey($k)) { Fail "state.env is missing $k" }
    }
    return $s
}

function Write-State($s) {
    $lines = @('# Shabtab Home multi-protocol server state. Generated; keep private.')
    foreach ($k in $StateKeys) {
        if ($NumericKeys -contains $k) { $lines += "$k=$($s[$k])" } else { $lines += "$k=`"$($s[$k])`"" }
    }
    Write-TextFile $StateFile (($lines -join "`n") + "`n")
}

# Makes every state value a script variable ($REALITY_PORT, ...) so the templates below read
# like the ones in render.sh.
function Use-State($s) {
    foreach ($k in $StateKeys) { Set-Variable -Name $k -Value $s[$k] -Scope Script }
}

function New-State {
    Write-Host 'Generating new secrets...'
    $s = @{}
    $kp = Invoke-SingBox generate reality-keypair
    $s.REALITY_PRIVATE_KEY = (($kp | Select-String 'PrivateKey') -split '\s+')[-1]
    $s.REALITY_PUBLIC_KEY  = (($kp | Select-String 'PublicKey') -split '\s+')[-1]
    $s.REALITY_SHORT_ID    = Get-RandomHex 8
    $s.VLESS_UUID          = [guid]::NewGuid().ToString()
    $s.H2_PASSWORD         = Get-RandomHex 16
    $s.H2_OBFS_PASSWORD    = Get-RandomHex 16
    $s.SS_METHOD           = '2022-blake3-aes-128-gcm'
    $s.SS_PASSWORD         = [Convert]::ToBase64String((Get-RandomBytes 16))

    $s.REALITY_PORT = 443
    if (Test-TcpPortBusy 443) {
        Write-Warn 'TCP 443 is already in use on this computer; using 8443 for the main path.'
        $s.REALITY_PORT = 8443
    }
    $used = @($s.REALITY_PORT)
    foreach ($k in 'REALITY_ALT_PORT', 'H2_PORT', 'SS_PORT') {
        do { $p = Get-Random -Minimum 20000 -Maximum 40000 } while ($used -contains $p)
        $s[$k] = $p; $used += $p
    }
    $s.SERVER_HOST = ''
    $s.REALITY_SNI = 'www.speedtest.net'
    $s.H2_SNI      = 'www.bing.com'
    return $s
}

function Test-TcpPortBusy([int]$Port) {
    if (-not $IsWin) { return $false }
    return [bool](Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue)
}

# ---------------------------------------------------------------- certificate pins

function Read-PemDer([string]$Path) {
    $t = [IO.File]::ReadAllText($Path)
    $m = [regex]::Match($t, '-----BEGIN CERTIFICATE-----(.*?)-----END CERTIFICATE-----', 'Singleline')
    if (-not $m.Success) { Fail "No certificate in $Path" }
    return , [Convert]::FromBase64String(($m.Groups[1].Value -replace '\s', ''))
}

# One DER TLV header at offset $i.
function Read-Tlv([byte[]]$b, [int]$i) {
    $len = [int]$b[$i + 1]; $p = $i + 2
    if ($len -band 0x80) {
        $n = $len -band 0x7f; $len = 0
        for ($k = 0; $k -lt $n; $k++) { $len = ($len -shl 8) -bor $b[$p + $k] }
        $p += $n
    }
    return @{ Tag = $b[$i]; Start = $i; Body = $p; End = $p + $len }
}

# SubjectPublicKeyInfo bytes of an X.509 certificate, read straight from the DER so it works on
# Windows PowerShell 5.1 for RSA and EC keys alike.
function Get-SpkiDer([byte[]]$Cert) {
    $outer = Read-Tlv $Cert 0
    $tbs = Read-Tlv $Cert $outer.Body
    $children = @(); $i = $tbs.Body
    while ($i -lt $tbs.End) { $c = Read-Tlv $Cert $i; $children += $c; $i = $c.End }
    # version [0] (optional), serial, signature, issuer, validity, subject, subjectPublicKeyInfo
    $idx = 5; if ($children[0].Tag -eq 0xA0) { $idx = 6 }
    $spki = $children[$idx]
    return , [byte[]]$Cert[$spki.Start..($spki.End - 1)]
}

# Hex SHA-256 of the whole certificate (pinSHA256 in links).
function Get-H2CertPin { ConvertTo-Hex (Get-Sha256 (Read-PemDer $H2Cert)) }
# Base64 SHA-256 of the public key (what sing-box clients and the Shabtab app pin).
function Get-H2PubkeyPin { [Convert]::ToBase64String((Get-Sha256 (Get-SpkiDer (Read-PemDer $H2Cert)))) }

function New-H2Certificate {
    if ((Test-Path $H2Cert) -and (Test-Path $H2Key)) { return }
    $pem = (Invoke-SingBox generate tls-keypair $H2_SNI -m 120) -join "`n"
    $key = [regex]::Match($pem, '-----BEGIN [A-Z ]*PRIVATE KEY-----.*?-----END [A-Z ]*PRIVATE KEY-----', 'Singleline').Value
    $crt = [regex]::Match($pem, '-----BEGIN CERTIFICATE-----.*?-----END CERTIFICATE-----', 'Singleline').Value
    if (-not $key -or -not $crt) { Fail 'Could not create the Hysteria2 certificate' }
    Write-TextFile $H2Key "$key`n"
    Write-TextFile $H2Cert "$crt`n"
}

# ---------------------------------------------------------------- config and client files

function Write-ServerConfig {
    $cert = ConvertTo-JsonPath $H2Cert
    $key = ConvertTo-JsonPath $H2Key
    $output = ''
    if ($IsWin) { $output = ", `"output`": `"$(ConvertTo-JsonPath $LogFile)`"" }
    $json = @"
{
  "log": { "level": "warn", "timestamp": true$output },
  "inbounds": [
    {
      "type": "vless",
      "tag": "reality-main",
      "listen": "::",
      "listen_port": $REALITY_PORT,
      "users": [ { "name": "sarv", "uuid": "$VLESS_UUID", "flow": "xtls-rprx-vision" } ],
      "tls": {
        "enabled": true,
        "server_name": "$REALITY_SNI",
        "reality": {
          "enabled": true,
          "handshake": { "server": "$REALITY_SNI", "server_port": 443 },
          "private_key": "$REALITY_PRIVATE_KEY",
          "short_id": [ "$REALITY_SHORT_ID" ]
        }
      }
    },
    {
      "type": "vless",
      "tag": "reality-alt",
      "listen": "::",
      "listen_port": $REALITY_ALT_PORT,
      "users": [ { "name": "sarv", "uuid": "$VLESS_UUID", "flow": "xtls-rprx-vision" } ],
      "tls": {
        "enabled": true,
        "server_name": "$REALITY_SNI",
        "reality": {
          "enabled": true,
          "handshake": { "server": "$REALITY_SNI", "server_port": 443 },
          "private_key": "$REALITY_PRIVATE_KEY",
          "short_id": [ "$REALITY_SHORT_ID" ]
        }
      }
    },
    {
      "type": "hysteria2",
      "tag": "hysteria2",
      "listen": "::",
      "listen_port": $H2_PORT,
      "obfs": { "type": "salamander", "password": "$H2_OBFS_PASSWORD" },
      "users": [ { "name": "sarv", "password": "$H2_PASSWORD" } ],
      "tls": {
        "enabled": true,
        "alpn": [ "h3" ],
        "certificate_path": "$cert",
        "key_path": "$key"
      }
    },
    {
      "type": "shadowsocks",
      "tag": "ss2022",
      "listen": "::",
      "listen_port": $SS_PORT,
      "method": "$SS_METHOD",
      "password": "$SS_PASSWORD"
    }
  ],
  "outbounds": [ { "type": "direct", "tag": "direct" } ],
  "route": {
    "rules": [
      { "ip_is_private": true, "action": "reject" }
    ]
  }
}

"@
    Write-TextFile $ServerJson $json
    Invoke-SingBox check -c $ServerJson | Out-Null
}

# Outbound list shared by the client profile and the loopback test (same as render.sh).
function Get-ClientOutbounds([string]$HostName) {
    $pin = Get-H2PubkeyPin
    return @"
    {
      "type": "vless", "tag": "reality-main",
      "server": "$HostName", "server_port": $REALITY_PORT,
      "uuid": "$VLESS_UUID", "flow": "xtls-rprx-vision",
      "tls": {
        "enabled": true, "server_name": "$REALITY_SNI",
        "utls": { "enabled": true, "fingerprint": "chrome" },
        "reality": { "enabled": true, "public_key": "$REALITY_PUBLIC_KEY", "short_id": "$REALITY_SHORT_ID" }
      }
    },
    {
      "type": "vless", "tag": "reality-alt",
      "server": "$HostName", "server_port": $REALITY_ALT_PORT,
      "uuid": "$VLESS_UUID", "flow": "xtls-rprx-vision",
      "tls": {
        "enabled": true, "server_name": "$REALITY_SNI",
        "utls": { "enabled": true, "fingerprint": "chrome" },
        "reality": { "enabled": true, "public_key": "$REALITY_PUBLIC_KEY", "short_id": "$REALITY_SHORT_ID" }
      }
    },
    {
      "type": "hysteria2", "tag": "hysteria2",
      "server": "$HostName", "server_port": $H2_PORT,
      "password": "$H2_PASSWORD",
      "obfs": { "type": "salamander", "password": "$H2_OBFS_PASSWORD" },
      "tls": {
        "enabled": true, "server_name": "$H2_SNI", "alpn": [ "h3" ],
        "certificate_public_key_sha256": [ "$pin" ]
      }
    },
    {
      "type": "shadowsocks", "tag": "ss2022",
      "server": "$HostName", "server_port": $SS_PORT,
      "method": "$SS_METHOD", "password": "$SS_PASSWORD"
    }
"@
}

function Write-ClientBundle([string]$HostName, [string]$Name = 'Sarv') {
    New-Item -ItemType Directory -Force -Path $ClientDir | Out-Null
    $q = "encryption=none&flow=xtls-rprx-vision&security=reality&sni=$REALITY_SNI&fp=chrome&pbk=$REALITY_PUBLIC_KEY&sid=$REALITY_SHORT_ID&type=tcp&headerType=none"
    $script:LinkReality = "vless://$VLESS_UUID@${HostName}:$REALITY_PORT`?$q#$Name-1-Reality"
    $script:LinkRealityAlt = "vless://$VLESS_UUID@${HostName}:$REALITY_ALT_PORT`?$q#$Name-2-Reality-alt"
    $script:LinkH2 = "hysteria2://$(ConvertTo-UrlEncoded $H2_PASSWORD)@${HostName}:$H2_PORT/?obfs=salamander&obfs-password=$(ConvertTo-UrlEncoded $H2_OBFS_PASSWORD)&sni=$H2_SNI&insecure=1&pinSHA256=$(Get-H2CertPin)&pinPubSHA256=$(ConvertTo-UrlEncoded (Get-H2PubkeyPin))#$Name-3-Hysteria2"
    # SIP002 for 2022 ciphers: percent-encoded "method:password", not base64.
    $script:LinkSs = "ss://${SS_METHOD}:$(ConvertTo-UrlEncoded $SS_PASSWORD)@${HostName}:$SS_PORT#$Name-4-Shadowsocks"

    $links = "$LinkReality`n$LinkRealityAlt`n$LinkH2`n$LinkSs`n"
    # Link updates: a fifth line that tells the Shabtab app where to look for newer links. Other apps,
    # and older app versions, skip it.
    $feed = Get-UpdatesLink
    if ($feed) { $links += "$feed`n" }
    Write-TextFile (Join-Path $ClientDir 'links.txt') $links
    Write-TextFile (Join-Path $ClientDir 'subscription.txt') ([Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($links)))

    $clientProfile = @"
{
  "log": { "level": "warn" },
  "dns": {
    "servers": [
      { "type": "https", "tag": "dns-remote", "server": "1.1.1.1", "detour": "auto" },
      { "type": "local", "tag": "dns-local" }
    ],
    "final": "dns-remote",
    "strategy": "ipv4_only"
  },
  "inbounds": [
    {
      "type": "tun", "tag": "tun-in",
      "address": [ "172.19.0.1/30", "fdfe:dcba:9876::1/126" ],
      "mtu": 1400, "auto_route": true, "strict_route": true, "stack": "mixed"
    }
  ],
  "outbounds": [
    {
      "type": "urltest", "tag": "auto",
      "outbounds": [ "reality-main", "reality-alt", "hysteria2", "ss2022" ],
      "url": "https://www.gstatic.com/generate_204",
      "interval": "3m", "tolerance": 150, "interrupt_exist_connections": false
    },
    {
      "type": "selector", "tag": "manual",
      "outbounds": [ "auto", "reality-main", "reality-alt", "hysteria2", "ss2022" ],
      "default": "auto"
    },
$(Get-ClientOutbounds $HostName),
    { "type": "direct", "tag": "direct" }
  ],
  "route": {
    "rules": [
      { "action": "sniff" },
      { "protocol": "dns", "action": "hijack-dns" },
      { "ip_is_private": true, "outbound": "direct" }
    ],
    "final": "manual",
    "auto_detect_interface": true,
    "default_domain_resolver": "dns-local"
  }
}

"@
    $clientProfilePath = Join-Path $ClientDir 'sing-box-client.json'
    Write-TextFile $clientProfilePath $clientProfile
    $ErrorActionPreference = 'Continue'
    & $SingBox check -c $clientProfilePath 2>&1 | Out-Null
    $ErrorActionPreference = 'Stop'
    if ($LASTEXITCODE -ne 0) { Write-Warn "Client profile failed validation: $clientProfilePath" }
}

function Get-PublicHost {
    if ($SERVER_HOST) { return $SERVER_HOST }
    foreach ($u in 'https://api.ipify.org', 'https://ifconfig.me/ip') {
        try {
            $ip = (Invoke-RestMethod -Uri $u -TimeoutSec 6 -UseBasicParsing).ToString().Trim()
            if ($ip -match '^\d{1,3}(\.\d{1,3}){3}$') { return $ip }
        } catch { }
    }
    return 'YOUR_PUBLIC_IP'
}

function Get-LocalIp {
    if (-not $IsWin) { return 'YOUR_LOCAL_IP' }
    $c = Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq 'Up' } | Select-Object -First 1
    if ($c) { return $c.IPv4Address[0].IPAddress }
    return 'YOUR_LOCAL_IP'
}

function Write-ClientSummary([string]$HostName) {
    Write-Host "Address clients dial: $HostName"
    Write-Host ''
    Write-Host "Forward these ports on your router to this computer ($(Get-LocalIp)):"
    Write-Host "  TCP $REALITY_PORT        VLESS + REALITY (main, the strongest path)"
    Write-Host "  TCP $REALITY_ALT_PORT      VLESS + REALITY (alternate port)"
    Write-Host "  UDP $H2_PORT      Hysteria2 (fast when the carrier lets UDP through)"
    Write-Host "  TCP+UDP $SS_PORT  Shadowsocks 2022"
    Write-Host ''
    Write-Host 'Send to the person connecting (over Signal/WhatsApp, never SMS):'
    Write-Host "  $ClientDir\links.txt             the links, one per path"
    Write-Host "  $ClientDir\subscription.txt      the same links as one pasteable block"
    Write-Host "  $ClientDir\sing-box-client.json  one profile with automatic failover"
    Write-Host ''
    Write-Host 'These files contain the server secrets. Do not post them anywhere public.'
}

# ---------------------------------------------------------------- Windows plumbing

function Install-SingBox {
    if (-not $IsWin) {
        if (-not $SingBox) { Fail 'sing-box is not installed' }
        return
    }
    if (Test-Path $SingBox) {
        $v = (& $SingBox version 2>$null | Select-Object -First 1)
        if ($v -match [regex]::Escape($SingBoxVersion)) { return }
    }
    $arch = 'amd64'
    if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64' -or $env:PROCESSOR_ARCHITEW6432 -eq 'ARM64') { $arch = 'arm64' }
    $name = "sing-box-$SingBoxVersion-windows-$arch"
    $url = "https://github.com/SagerNet/sing-box/releases/download/v$SingBoxVersion/$name.zip"
    Write-Host "Downloading sing-box $SingBoxVersion ($arch)..."
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ("sarv-" + [guid]::NewGuid().ToString())
    New-Item -ItemType Directory -Path $tmp | Out-Null
    try {
        $zip = Join-Path $tmp "$name.zip"
        Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing
        $hash = (Get-FileHash -Algorithm SHA256 $zip).Hash.ToLower()
        if ($hash -ne $SingBoxSha256[$arch]) { Fail "Downloaded sing-box does not match the expected checksum (got $hash). Not installing it." }
        Expand-Archive -Path $zip -DestinationPath $tmp -Force
        Stop-Server -Quiet
        New-Item -ItemType Directory -Force -Path $BinDir | Out-Null
        Copy-Item (Join-Path $tmp "$name\sing-box.exe") $SingBox -Force
        Copy-Item (Join-Path $tmp "$name\LICENSE") (Join-Path $BinDir 'LICENSE-sing-box.txt') -Force
    } finally {
        Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
    }
    Write-Ok "sing-box $SingBoxVersion installed"
}

# Administrators and SYSTEM only: the folder holds the private keys.
function Protect-StateDir {
    New-Item -ItemType Directory -Force -Path $StateDir | Out-Null
    if ($IsWin) {
        & icacls $StateDir /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' | Out-Null
        if ($LASTEXITCODE -ne 0) { Fail "Could not restrict access to $StateDir" }
    }
}

function Import-State {
    $src = $ImportFrom
    if (-not $src -and $IsWin -and -not (Test-Path $StateFile)) {
        $guess = Join-Path $env:USERPROFILE '.sarv-server'
        if (Test-Path (Join-Path $guess 'state.env')) { $src = $guess }
    }
    if (-not $src) { return }
    if (-not (Test-Path (Join-Path $src 'state.env'))) { Fail "No state.env in $src" }
    if ((Test-Path $StateFile) -and -not (Confirm-Step "Replace this computer's server secrets with the ones in $src")) { return }
    foreach ($f in 'state.env', 'h2-cert.pem', 'h2-key.pem', 'updates.env', 'updates-key.pem') {
        $p = Join-Path $src $f
        if (Test-Path $p) {
            # Normalize line endings: a state.env edited in Notepad must still work on Linux/macOS.
            Write-TextFile (Join-Path $StateDir $f) ([IO.File]::ReadAllText($p))
        }
    }
    Write-Ok "Imported the server secrets from $src (the old links keep working)"
}

function Set-Firewall {
    if (-not $IsWin) { return }
    Get-NetFirewallRule -Group $FirewallGroup -ErrorAction SilentlyContinue | Remove-NetFirewallRule
    $tcp = @("$REALITY_PORT", "$REALITY_ALT_PORT", "$SS_PORT")
    $udp = @("$H2_PORT", "$SS_PORT")
    New-NetFirewallRule -DisplayName "$FirewallGroup (TCP)" -Group $FirewallGroup -Direction Inbound -Action Allow `
        -Protocol TCP -LocalPort $tcp -Program $SingBox -Profile Any | Out-Null
    New-NetFirewallRule -DisplayName "$FirewallGroup (UDP)" -Group $FirewallGroup -Direction Inbound -Action Allow `
        -Protocol UDP -LocalPort $udp -Program $SingBox -Profile Any | Out-Null
    Write-Ok "Windows Firewall allows TCP $($tcp -join ', ') and UDP $($udp -join ', ')"
}

# A hidden task that runs as SYSTEM at boot (no sign-in needed). The second trigger re-runs it
# every 5 minutes; with IgnoreNew that does nothing while it runs and restarts it if it stopped.
function Register-ServerTask {
    $action = New-ScheduledTaskAction -Execute $SingBox -Argument "run -c `"$ServerJson`" -D `"$StateDir`" --disable-color" -WorkingDirectory $StateDir
    $boot = New-ScheduledTaskTrigger -AtStartup
    $watch = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 5)
    $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable `
        -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew `
        -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1)
    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger @($boot, $watch) -Principal $principal `
        -Settings $settings -Description 'Shabtab Home multi-protocol VPN server (sing-box). Managed by sarv-server.ps1.' -Force | Out-Null
    Write-Ok 'Starts automatically when Windows starts, and restarts itself if it stops'
}

function Get-ServerProcess {
    if ($IsWin) {
        return Get-Process -Name 'sing-box' -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $SingBox } | Select-Object -First 1
    }
    if (Test-Path $PidFile) {
        return Get-Process -Id ([int](Get-Content $PidFile)) -ErrorAction SilentlyContinue
    }
    return $null
}

function Start-Server {
    if (Get-ServerProcess) { Write-Ok 'Server is already running'; return }
    if ((Test-Path $LogFile) -and (Get-Item $LogFile).Length -gt 5MB) { Move-Item $LogFile "$LogFile.old" -Force }
    if ($IsWin) {
        if (-not (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue)) { Fail 'Not set up yet. Run setup first.' }
        Start-ScheduledTask -TaskName $TaskName
    } else {
        $p = Start-Process -FilePath $SingBox -ArgumentList @('run', '-c', $ServerJson, '-D', $StateDir, '--disable-color') `
            -RedirectStandardError $LogFile -RedirectStandardOutput "$LogFile.out" -PassThru -NoNewWindow
        Set-Content -Path $PidFile -Value $p.Id
    }
    Start-Sleep -Seconds 3
    $proc = Get-ServerProcess
    if (-not $proc) {
        Write-Host 'Last log lines:'
        if (Test-Path $LogFile) { Get-Content $LogFile -Tail 15 }
        Fail 'Server failed to start.'
    }
    Write-Ok "Server started (PID $($proc.Id)): REALITY tcp/$REALITY_PORT + tcp/$REALITY_ALT_PORT, Hysteria2 udp/$H2_PORT, Shadowsocks $SS_PORT"
}

function Stop-Server([switch]$Quiet) {
    if ($IsWin -and (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue)) {
        Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    }
    $proc = Get-ServerProcess
    if ($proc) {
        Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 1
    }
    if (-not $IsWin) { Remove-Item $PidFile -ErrorAction SilentlyContinue }
    if (-not $Quiet) {
        if ($proc) { Write-Ok "Server stopped (PID $($proc.Id))" } else { Write-Host 'Server was not running' }
        if ($IsWin) { Write-Host 'It starts again when Windows restarts, and within 5 minutes otherwise. To turn it off for good: uninstall' }
    }
}

function Set-KeepAwake {
    if (-not $IsWin) { return }
    if (-not (Confirm-Step 'A sleeping PC cannot carry traffic. Never sleep while plugged in?')) { return }
    & powercfg /change standby-timeout-ac 0
    & powercfg /change hibernate-timeout-ac 0
    Write-Ok 'This PC no longer sleeps while plugged in (the screen still turns off)'
}

# The camouflage site must answer TLS on 443, or REALITY has nothing to imitate.
function Test-Sni([string]$Name) {
    try {
        $tcp = New-Object Net.Sockets.TcpClient
        $tcp.Connect($Name, 443)
        $ssl = New-Object Net.Security.SslStream($tcp.GetStream(), $false)
        $ssl.AuthenticateAsClient($Name)
        $ssl.Dispose(); $tcp.Dispose()
        return $true
    } catch { return $false }
}

# ---------------------------------------------------------------- DuckDNS (links that survive IP changes)

# The updater the scheduled task runs every 5 minutes. Kept next to ddns.env, readable by
# Administrators and SYSTEM only, because ddns.env holds the token.
$DdnsUpdater = @'
# Shabtab Home: keeps the DuckDNS name pointing at this home's public IPv4.
# Generated by sarv-server.ps1; runs every 5 minutes. Settings are in ddns.env next to it.
$d = Split-Path -Parent $MyInvocation.MyCommand.Path
$c = @{}
foreach ($l in Get-Content (Join-Path $d 'ddns.env')) { if ($l -match '^([A-Z_]+)="?([^"]*)"?$') { $c[$Matches[1]] = $Matches[2] } }
$url = 'https://www.duckdns.org/update'
if ($c.DUCKDNS_URL) { $url = $c.DUCKDNS_URL }
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$now = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
$ip = ''
foreach ($u in 'https://api.ipify.org', 'https://ifconfig.me/ip') {
    try { $ip = (Invoke-RestMethod -Uri $u -TimeoutSec 10 -UseBasicParsing).ToString().Trim() } catch { }
    if ($ip -match '^\d{1,3}(\.\d{1,3}){3}$') { break }
}
$ok = $false
if ($ip -notmatch '^\d{1,3}(\.\d{1,3}){3}$') {
    $line = "$now - could not detect the public IP (no internet?)"
} else {
    try { $r = (Invoke-RestMethod -Uri "$url`?domains=$($c.DUCKDNS_DOMAIN)&token=$($c.DUCKDNS_TOKEN)&ip=$ip" -TimeoutSec 15 -UseBasicParsing).ToString().Trim() }
    catch { $r = $_.Exception.Message }
    $line = "$now $ip $r"
    $ok = ($r -eq 'OK')
}
[IO.File]::WriteAllText((Join-Path $d 'ddns.last'), "$line`n", (New-Object Text.UTF8Encoding $false))
if ($ok) { exit 0 } else { exit 1 }
'@

function Invoke-DdnsUpdate {
    & $DdnsScript
    return ($LASTEXITCODE -eq 0)
}

function Register-DdnsTask {
    $action = New-ScheduledTaskAction -Execute 'powershell.exe' `
        -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$DdnsScript`""
    $boot = New-ScheduledTaskTrigger -AtStartup
    $every = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 5)
    $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable `
        -ExecutionTimeLimit (New-TimeSpan -Minutes 2) -MultipleInstances IgnoreNew
    Register-ScheduledTask -TaskName $DdnsTask -Action $action -Trigger @($boot, $every) -Principal $principal `
        -Settings $settings -Description 'Keeps the Sarv DuckDNS name pointing at this home. Managed by sarv-server.ps1.' -Force | Out-Null
}

function Invoke-DdnsSetup {
    $s = Read-State
    $name = $DuckDomain
    if (-not $name) {
        Write-Host 'Your DuckDNS name: the part before .duckdns.org (sign in at https://www.duckdns.org and add one).'
        $name = Read-Host 'Name'
    }
    $name = (($name.Trim().ToLower() -replace '^https?://', '') -replace '\.duckdns\.org/?$', '')
    if ($name -notmatch '^[a-z0-9]([a-z0-9-]*[a-z0-9])?$') {
        Fail "`"$name`" is not a DuckDNS name. Use only the part before .duckdns.org, e.g. myhome"
    }
    $token = $DuckToken
    if (-not $token) {
        Write-Host 'Your DuckDNS token: shown at the top of https://www.duckdns.org after you sign in.'
        $sec = Read-Host 'Token (hidden while you type)' -AsSecureString
        $token = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec))
    }
    $token = $token.Trim()
    if ($token -notmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') {
        Fail 'That does not look like a DuckDNS token (it is like a1b2c3d4-...-...).'
    }

    $envText = "DUCKDNS_DOMAIN=`"$name`"`nDUCKDNS_TOKEN=`"$token`"`n"
    if ($env:DUCKDNS_URL) { $envText += "DUCKDNS_URL=`"$($env:DUCKDNS_URL)`"`n" }   # testing only
    Write-TextFile $DdnsEnv $envText
    Write-TextFile $DdnsScript $DdnsUpdater

    Write-Host "Updating $name.duckdns.org..."
    if (-not (Invoke-DdnsUpdate)) {
        $result = ''
        if (Test-Path $DdnsLast) { $result = (Get-Content $DdnsLast -Raw).Trim() }
        Remove-Item $DdnsEnv, $DdnsScript -ErrorAction SilentlyContinue
        if ($result -match ' KO$') { Fail 'DuckDNS refused the update. Check that the name is yours and the token is right.' }
        Fail "Could not reach DuckDNS: $result"
    }
    Write-Ok "$name.duckdns.org now points at $(((Get-Content $DdnsLast -Raw).Trim() -split ' ')[2])"
    if ($IsWin) { Register-DdnsTask }
    Write-Ok 'It is updated every 5 minutes and when Windows starts.'

    if ($s.SERVER_HOST -ne "$name.duckdns.org") {
        $s.SERVER_HOST = "$name.duckdns.org"
        Write-State $s
        Use-State $s
        Write-ClientBundle $SERVER_HOST
        Write-Host ''
        Write-Warn "The links now use $name.duckdns.org instead of the IP address."
        Write-Host '      Send the new links once ("Show Shabtab Links.cmd"). After that they keep working'
        Write-Host '      when your home IP changes.'
    }
}

function Invoke-DdnsOff {
    if ($IsWin) { Unregister-ScheduledTask -TaskName $DdnsTask -Confirm:$false -ErrorAction SilentlyContinue }
    Remove-Item $DdnsEnv, $DdnsScript, $DdnsLast -ErrorAction SilentlyContinue
    if (-not (Test-Path $StateFile)) { Write-Ok 'DuckDNS updates are off.'; return }
    $s = Read-State
    if ($s.SERVER_HOST -like '*.duckdns.org') {
        $s.SERVER_HOST = ''
        Write-State $s
        Use-State $s
        Write-ClientBundle (Get-PublicHost)
        Write-Ok 'DuckDNS updates are off; the links use the raw IP address again. Send the new links.'
    } else {
        Write-Ok 'DuckDNS updates are off.'
    }
}

# ---------------------------------------------------------------- link updates (same as updates-multi.sh)

# The message format is shared with updates-multi.sh and the Shabtab app (UpdateFeed.kt,
# FeedCrypto.kt): change them together.
#   SARV1.<public key>.<encrypted links>.<signature>   each part base64
# RSA-2048 signature (SHA-256, PKCS#1 v1.5) over the first three parts; AES-256-CBC in OpenSSL's
# "Salted__" layout with PBKDF2-SHA256, 10000 rounds.

# Reading and writing RSA keys by hand: Windows PowerShell 5.1 cannot load PEM keys. Used by this
# script and by the sender below.
$RsaHelpers = @'
function Join-Der([byte]$Tag, [byte[]]$Body) {
    $n = $Body.Length
    if ($n -lt 0x80) { $head = [byte[]]@($Tag, $n) }
    elseif ($n -lt 0x100) { $head = [byte[]]@($Tag, 0x81, $n) }
    else { $head = [byte[]]@($Tag, 0x82, ($n -shr 8), ($n -band 0xff)) }
    return , [byte[]]($head + $Body)
}
function Join-DerInt([byte[]]$Value) {
    $i = 0; while ($i -lt $Value.Length - 1 -and $Value[$i] -eq 0) { $i++ }
    $v = [byte[]]$Value[$i..($Value.Length - 1)]
    if ($v[0] -band 0x80) { $v = [byte[]](@([byte]0) + $v) }
    return , (Join-Der 0x02 $v)
}
# SubjectPublicKeyInfo, byte for byte what "openssl rsa -pubout -outform DER" writes.
function Get-RsaSpki($P) {
    $pkcs1 = Join-Der 0x30 ([byte[]]((Join-DerInt $P.Modulus) + (Join-DerInt $P.Exponent)))
    $alg = [byte[]]@(0x30, 0x0d, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01, 0x05, 0x00)
    return , (Join-Der 0x30 ([byte[]]($alg + (Join-Der 0x03 ([byte[]](@([byte]0) + $pkcs1))))))
}
function New-Rsa([int]$Bits) {
    if ($env:OS -eq 'Windows_NT') { return New-Object Security.Cryptography.RSACng $Bits }
    return [Security.Cryptography.RSA]::Create($Bits)
}
'@
. ([scriptblock]::Create($RsaHelpers))

$UpdatesSender = $RsaHelpers + "`n" + @'
# Shabtab Home: leaves this server's current links, signed and encrypted, where the app looks for them.
# Generated by sarv-server.ps1; runs every 5 minutes and sends only after a change or every 3 hours
# (the places forget messages after about 12). "now" as the first argument sends regardless.
$force = ($args.Count -gt 0 -and $args[0] -eq 'now')
$d = Split-Path -Parent $MyInvocation.MyCommand.Path
$utf8 = New-Object Text.UTF8Encoding $false
function Stop-With([string]$Text, [int]$Code) {
    [IO.File]::WriteAllText((Join-Path $d 'updates.last'), "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $Text`n", $utf8)
    exit $Code
}
function Get-Hex([string]$Text) {
    -join ([Security.Cryptography.SHA256]::Create().ComputeHash($utf8.GetBytes($Text)) | ForEach-Object { $_.ToString('x2') })
}
function Read-Settings([string]$File) {
    $h = @{}
    foreach ($l in Get-Content (Join-Path $d $File)) { if ($l -match '^([A-Z0-9_]+)="?([^"]*)"?$') { $h[$Matches[1]] = $Matches[2] } }
    return $h
}
function Read-RsaKey([string]$Path) {
    $m = [regex]::Match([IO.File]::ReadAllText($Path), '-----BEGIN (RSA )?PRIVATE KEY-----(.*?)-----END', 'Singleline')
    $b = [Convert]::FromBase64String(($m.Groups[2].Value -replace '\s', ''))
    $script:pos = 0
    function Read-Item {
        $tag = $b[$script:pos]; $len = [int]$b[$script:pos + 1]; $script:pos += 2
        if ($len -band 0x80) {
            $n = $len -band 0x7f; $len = 0
            for ($k = 0; $k -lt $n; $k++) { $len = ($len -shl 8) -bor $b[$script:pos + $k] }
            $script:pos += $n
        }
        return @{ Tag = $tag; Body = $script:pos; End = $script:pos + $len }
    }
    [void](Read-Item)                                                  # the outer sequence
    $v = Read-Item; $script:pos = $v.End                               # version
    if (-not $m.Groups[1].Success) {                                   # PKCS#8 wraps the same key
        $a = Read-Item; $script:pos = $a.End; [void](Read-Item); [void](Read-Item)
        $v = Read-Item; $script:pos = $v.End
    }
    $ints = @()
    for ($i = 0; $i -lt 8; $i++) {
        $t = Read-Item; $script:pos = $t.End
        $s = $t.Body; while ($s -lt $t.End - 1 -and $b[$s] -eq 0) { $s++ }
        $ints += , [byte[]]$b[$s..($t.End - 1)]
    }
    # .NET wants every part at its full length.
    $size = $ints[0].Length; $half = $size / 2
    $lens = @($size, $ints[1].Length, $size, $half, $half, $half, $half, $half)
    for ($i = 0; $i -lt 8; $i++) {
        if ($ints[$i].Length -lt $lens[$i]) { $ints[$i] = [byte[]]((New-Object byte[] ($lens[$i] - $ints[$i].Length)) + $ints[$i]) }
    }
    $p = New-Object Security.Cryptography.RSAParameters
    $p.Modulus = $ints[0]; $p.Exponent = $ints[1]; $p.D = $ints[2]; $p.P = $ints[3]; $p.Q = $ints[4]
    $p.DP = $ints[5]; $p.DQ = $ints[6]; $p.InverseQ = $ints[7]
    return $p
}
function New-Message([string]$Plain) {
    $key = Read-RsaKey (Join-Path $d 'updates-key.pem')
    $salt = New-Object byte[] 8
    [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($salt)
    $kdf = New-Object Security.Cryptography.Rfc2898DeriveBytes ($utf8.GetBytes($c.UPDATES_SECRET), $salt, 10000, [Security.Cryptography.HashAlgorithmName]::SHA256)
    $aes = [Security.Cryptography.Aes]::Create()
    $aes.Mode = 'CBC'; $aes.Padding = 'PKCS7'
    $aes.Key = $kdf.GetBytes(32); $aes.IV = $kdf.GetBytes(16)
    $in = $utf8.GetBytes($Plain)
    $ct = $aes.CreateEncryptor().TransformFinalBlock($in, 0, $in.Length)
    $body = [Convert]::ToBase64String([byte[]]([Text.Encoding]::ASCII.GetBytes('Salted__') + $salt + $ct))
    $head = "SARV1.$([Convert]::ToBase64String((Get-RsaSpki $key))).$body"
    $rsa = New-Rsa 2048
    $rsa.ImportParameters($key)
    $sig = $rsa.SignData($utf8.GetBytes($head), [Security.Cryptography.HashAlgorithmName]::SHA256, [Security.Cryptography.RSASignaturePadding]::Pkcs1)
    return "$head.$([Convert]::ToBase64String($sig))"
}

[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$ProgressPreference = 'SilentlyContinue'
$c = Read-Settings 'updates.env'
$linksFile = Join-Path $d 'client/links.txt'
if (-not (Test-Path $linksFile)) { Stop-With 'no links yet; run setup first' 1 }
$ip = ''
foreach ($u in 'https://api.ipify.org', 'https://ifconfig.me/ip') {
    try { $ip = (Invoke-RestMethod -Uri $u -TimeoutSec 10 -UseBasicParsing).ToString().Trim() } catch { }
    if ($ip -match '^\d{1,3}(\.\d{1,3}){3}$') { break }
}
if ($ip -notmatch '^\d{1,3}(\.\d{1,3}){3}$') { Stop-With 'could not detect the public IP (no internet?)' 1 }

$links = ([IO.File]::ReadAllText($linksFile) -replace "`r", '').TrimEnd("`n")
# Links made with the raw address go stale when it changes; put in the one of this moment.
if (-not (Read-Settings 'state.env').SERVER_HOST) {
    $m = [regex]::Match($links, '(?m)^vless://[^@\n]*@([0-9.]+):')
    if ($m.Success) { $links = $links.Replace("@$($m.Groups[1].Value):", "@${ip}:") }
}
$hash = Get-Hex "$ip`n$links"
$now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
$topic = 'sarv-' + (Get-Hex "sarv-topic:$($c.UPDATES_SECRET)").Substring(0, 32)

# One "place hash time" line per place: which links it has, and since when.
$sentFile = Join-Path $d 'updates.sent'
$sent = @{}
if (Test-Path $sentFile) {
    foreach ($l in Get-Content $sentFile) { $f = $l -split ' '; if ($f.Count -eq 3) { $sent[$f[0]] = $f } }
}
$places = @($c.UPDATES_PLACES -split '\s+' | Where-Object { $_ })
$message = ''
foreach ($place in $places) {
    $f = $sent[$place]
    if (-not $force -and $f) {
        $age = $now - [long]$f[2]
        if ($f[1] -eq 'failed' -and $age -lt 1800) { continue }
        if ($f[1] -eq $hash -and $age -lt 10800) { continue }
    }
    if (-not $message) {
        try { $message = New-Message "SARV-LINKS 1`ntime=$now`nip=$ip`n$links`n" }
        catch { Stop-With "could not sign or encrypt the links: $($_.Exception.Message)" 1 }
        if ($message.Length -gt 4000) { Stop-With "the links are too long to send ($($message.Length) characters)" 1 }
    }
    try {
        Invoke-RestMethod -Method Post -Uri "https://$place/$topic" -Body $message -Headers @{ Firebase = 'no' } `
            -ContentType 'text/plain' -TimeoutSec 15 -UseBasicParsing | Out-Null
        $sent[$place] = @($place, $hash, "$now")
    } catch { $sent[$place] = @($place, 'failed', "$now") }
}
[IO.File]::WriteAllText($sentFile, ((($places | Where-Object { $sent[$_] } | ForEach-Object { $sent[$_] -join ' ' }) -join "`n") + "`n"), $utf8)
$good = @($places | Where-Object { $sent[$_] -and $sent[$_][1] -eq $hash }).Count
if ($good -gt 0) { $code = 0 } else { $code = 1 }
Stop-With "current links are at $good of $($places.Count) places" $code
'@

$UpdatesDefaultPlaces = 'ntfy.sh ntfy.adminforge.de ntfy.hostux.net ntfy.tedomum.fr'

function Read-UpdatesEnv {
    $h = @{}
    if (Test-Path $UpdatesEnv) {
        foreach ($l in Get-Content $UpdatesEnv) { if ($l -match '^([A-Z0-9_]+)="?([^"]*)"?$') { $h[$Matches[1]] = $Matches[2] } }
    }
    return $h
}

function Write-UpdatesEnv($h) {
    Write-TextFile $UpdatesEnv ("# Shabtab Home link updates. Generated; keep private.`nUPDATES_ON=$($h.UPDATES_ON)`n" +
        "UPDATES_SECRET=`"$($h.UPDATES_SECRET)`"`nUPDATES_PUB_SHA256=`"$($h.UPDATES_PUB_SHA256)`"`nUPDATES_PLACES=`"$($h.UPDATES_PLACES)`"`n")
}

# The sarv:// line for the client links; empty while link updates are off.
function Get-UpdatesLink {
    $h = Read-UpdatesEnv
    if ($h.UPDATES_ON -ne '1') { return '' }
    return "sarv://updates?v=1&k=$($h.UPDATES_SECRET)&p=$($h.UPDATES_PUB_SHA256)&s=$($h.UPDATES_PLACES -replace ' ', ',')"
}

# Makes the signing key, saves it as PEM and returns the hex SHA-256 of its public half.
function New-UpdatesKey {
    $rsa = New-Rsa 2048
    $p = $rsa.ExportParameters($true)
    $body = Join-DerInt ([byte[]]@(0))
    foreach ($part in $p.Modulus, $p.Exponent, $p.D, $p.P, $p.Q, $p.DP, $p.DQ, $p.InverseQ) { $body = [byte[]]($body + (Join-DerInt $part)) }
    $b64 = [Convert]::ToBase64String((Join-Der 0x30 $body))
    $lines = for ($i = 0; $i -lt $b64.Length; $i += 64) { $b64.Substring($i, [Math]::Min(64, $b64.Length - $i)) }
    Write-TextFile $UpdatesKey ("-----BEGIN RSA PRIVATE KEY-----`n" + ($lines -join "`n") + "`n-----END RSA PRIVATE KEY-----`n")
    return ConvertTo-Hex (Get-Sha256 (Get-RsaSpki $p))
}

function Register-UpdatesTask {
    $action = New-ScheduledTaskAction -Execute 'powershell.exe' `
        -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$UpdatesScript`""
    $boot = New-ScheduledTaskTrigger -AtStartup
    $every = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 5)
    $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable `
        -ExecutionTimeLimit (New-TimeSpan -Minutes 4) -MultipleInstances IgnoreNew
    Register-ScheduledTask -TaskName $UpdatesTask -Action $action -Trigger @($boot, $every) -Principal $principal `
        -Settings $settings -Description 'Leaves the current links, encrypted, where the app looks for them. Managed by sarv-server.ps1.' -Force | Out-Null
}

function Write-UpdatesPlaces($h) {
    $lines = @()
    if (Test-Path $UpdatesSent) { $lines = @(Get-Content $UpdatesSent) }
    foreach ($place in ($h.UPDATES_PLACES -split ' ')) {
        $l = $lines | Where-Object { $_ -like "$place *" } | Select-Object -Last 1
        if (-not $l) { Write-Host "      ${place}: nothing sent yet" }
        elseif ($l -like '* failed *') { Write-Host "      ${place}: did not accept the last message (tried again every 30 minutes)" }
        else { Write-Host "      ${place}: ok" }
    }
}

function Invoke-UpdatesOn {
    Use-State (Read-State)
    $linksFile = Join-Path $ClientDir 'links.txt'
    if (-not (Test-Path $linksFile)) { Fail 'No links yet. Run setup first.' }
    $h = Read-UpdatesEnv
    $first = $true
    if ($h.UPDATES_SECRET -and (Test-Path $UpdatesKey)) {
        if (Select-String -Path $linksFile -Pattern '^sarv://' -Quiet) { $first = $false }
    } else {
        $h = @{ UPDATES_SECRET = (Get-RandomHex 32); UPDATES_PUB_SHA256 = (New-UpdatesKey); UPDATES_PLACES = $UpdatesDefaultPlaces }
    }
    if ($UpdatePlaces) { $h.UPDATES_PLACES = ($UpdatePlaces.Trim() -replace '\s+', ' ') }
    foreach ($place in ($h.UPDATES_PLACES -split ' ')) {
        if ($place -notmatch '^[A-Za-z0-9.-]+(:[0-9]+)?$') { Fail "`"$place`" is not a server name. Use names like ntfy.sh, separated by spaces" }
    }
    $h.UPDATES_ON = '1'
    Write-UpdatesEnv $h
    Write-TextFile $UpdatesScript $UpdatesSender
    Write-ClientBundle (Get-PublicHost)

    Write-Host "Leaving the encrypted links at: $($h.UPDATES_PLACES)"
    & $UpdatesScript now
    if ($LASTEXITCODE -ne 0) { Fail ((Get-Content $UpdatesLast -Raw).Trim()) }
    Write-UpdatesPlaces $h
    if ($IsWin) { Register-UpdatesTask }
    Write-Ok 'Link updates are on. Changes reach the app by themselves.'
    if ($first) {
        Write-Host ''
        Write-Warn 'Send the links once more ("Show Shabtab Links.cmd").'
        Write-Host '      Send all the lines. The last one (sarv://...) tells the app where to look from now on.'
        Write-Host '      It needs Shabtab 1.2.0 or newer.'
    }
}

function Invoke-UpdatesOff {
    if ($IsWin) { Unregister-ScheduledTask -TaskName $UpdatesTask -Confirm:$false -ErrorAction SilentlyContinue }
    Remove-Item $UpdatesScript, $UpdatesLast, $UpdatesSent -ErrorAction SilentlyContinue
    $h = Read-UpdatesEnv
    if ($h.UPDATES_SECRET) {
        $h.UPDATES_ON = '0'
        Write-UpdatesEnv $h
        Use-State (Read-State)
        Write-ClientBundle (Get-PublicHost)
    }
    Write-Ok 'Link updates are off. The app keeps the links it has.'
}

# ---------------------------------------------------------------- desktop shortcut

function Get-ShortcutPath { Join-Path ([Environment]::GetFolderPath('CommonDesktopDirectory')) 'Shabtab Home.lnk' }

# An icon on the desktop that opens the status window. Nice to have, so a failure is only a warning.
function New-DesktopShortcut {
    try {
        $lnk = (New-Object -ComObject WScript.Shell).CreateShortcut((Get-ShortcutPath))
        $lnk.TargetPath = Join-Path $PSScriptRoot 'Shabtab Home Status.cmd'
        $lnk.WorkingDirectory = $PSScriptRoot
        $lnk.IconLocation = Join-Path $PSScriptRoot 'shabtab-home.ico'
        $lnk.Description = 'Is the Shabtab Home server running, and who is connected?'
        $lnk.Save()
        Write-Ok 'Put "Shabtab Home" on the desktop (opens the status)'
    } catch { Write-Warn "Could not make the desktop shortcut: $($_.Exception.Message)" }
}

# ---------------------------------------------------------------- commands

function Invoke-Setup {
    Write-Host '=== Shabtab Home server setup ===' -ForegroundColor Cyan
    Protect-StateDir
    Install-SingBox
    Import-State

    $isNew = -not (Test-Path $StateFile)
    if ($isNew) { $s = New-State } else { $s = Read-State; Write-Host "Using the existing secrets in $StateFile" }
    if ($ServerHost) { $s.SERVER_HOST = $ServerHost }
    if ($RealitySni) { $s.REALITY_SNI = $RealitySni }
    Write-State $s
    Use-State $s

    if (-not (Test-Sni $REALITY_SNI)) {
        Write-Warn "$REALITY_SNI did not answer a TLS connection from here. If clients cannot connect, pick another site: -RealitySni www.example.com"
    }

    New-H2Certificate
    Write-ServerConfig
    Set-Firewall
    if ($IsWin) { Register-ServerTask }
    Stop-Server -Quiet
    Start-Server

    $h = Get-PublicHost
    Write-ClientBundle $h
    Set-KeepAwake
    if ($IsWin) { New-DesktopShortcut }

    Write-Host ''
    Write-Host '==========================================' -ForegroundColor Green
    Write-Host '  SERVER IS READY' -ForegroundColor Green
    Write-Host '==========================================' -ForegroundColor Green
    Write-Host ''
    Write-ClientSummary $h
    Write-Host ''
    Write-Host 'Check all four paths on this PC:   double-click "Test Shabtab Home.cmd"'
    Write-Host 'See who is connected:              double-click "Shabtab Home Status.cmd"'
}

function Invoke-Status {
    Write-Host '=== Shabtab Home server ===' -ForegroundColor Cyan
    if (-not (Test-Path $StateFile)) { Write-Host 'Not set up. Run setup first.'; return }
    Use-State (Read-State)
    $proc = Get-ServerProcess
    if ($proc) { Write-Ok "RUNNING (PID $($proc.Id), started $($proc.StartTime))" }
    else { Write-Host '[X]   NOT running. Start it: "Shabtab Home Start.cmd", or wait up to 5 minutes' -ForegroundColor Red }
    if ($IsWin) {
        $t = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
        if ($t) { Write-Host "      Start at boot: on (task '$TaskName', $($t.State))" } else { Write-Warn 'Start at boot: off (run setup)' }
    }

    $h = Get-PublicHost
    Write-Host ''
    Write-Host "Public address: $h    Local address: $(Get-LocalIp)"
    if (Test-Path $DdnsEnv) {
        $dn = ''
        foreach ($l in Get-Content $DdnsEnv) { if ($l -match '^DUCKDNS_DOMAIN="?([^"]*)"?$') { $dn = $Matches[1] } }
        $last = 'never'
        if (Test-Path $DdnsLast) { $last = (Get-Content $DdnsLast -Raw).Trim() }
        Write-Host "Dynamic DNS: $dn.duckdns.org   last update: $last"
        if ($IsWin -and -not (Get-ScheduledTask -TaskName $DdnsTask -ErrorAction SilentlyContinue)) {
            Write-Warn 'The DuckDNS updater task is missing. Run "Set Up DuckDNS.cmd" again.'
        }
    } else {
        Write-Host 'Dynamic DNS: off (links break when your home IP changes; see "Set Up DuckDNS.cmd")'
    }
    $updates = Read-UpdatesEnv
    if ($updates.UPDATES_ON -eq '1') {
        $last = 'never'
        if (Test-Path $UpdatesLast) { $last = (Get-Content $UpdatesLast -Raw).Trim() }
        Write-Host "Link updates: on   last check: $last"
        if ($IsWin -and -not (Get-ScheduledTask -TaskName $UpdatesTask -ErrorAction SilentlyContinue)) {
            Write-Warn 'The link updates task is missing. Run "Turn On Link Updates.cmd" again.'
        }
    } else {
        Write-Host 'Link updates: off (new links must be sent by hand; see "Turn On Link Updates.cmd")'
    }
    $linksFile = Join-Path $ClientDir 'links.txt'
    if ((Test-Path $linksFile) -and -not (Select-String -Path $linksFile -SimpleMatch "@${h}:" -Quiet)) {
        Write-Warn 'The public address changed since the links were made. Run links and send the new ones.'
    }
    Write-Host ''
    Write-Host '=== Paths ==='
    Write-Host "  1. VLESS+REALITY   tcp/$REALITY_PORT   (camouflage: $REALITY_SNI)"
    Write-Host "  2. VLESS+REALITY   tcp/$REALITY_ALT_PORT"
    Write-Host "  3. Hysteria2       udp/$H2_PORT"
    Write-Host "  4. Shadowsocks     tcp+udp/$SS_PORT   ($SS_METHOD)"

    if ($proc -and $IsWin) {
        Write-Host ''
        Write-Host '=== Connected clients (TCP) ==='
        $names = @{ "$REALITY_PORT" = 'REALITY'; "$REALITY_ALT_PORT" = 'REALITY-alt'; "$SS_PORT" = 'Shadowsocks' }
        $conns = Get-NetTCPConnection -State Established -OwningProcess $proc.Id -ErrorAction SilentlyContinue |
            Where-Object { $names.ContainsKey("$($_.LocalPort)") }
        if ($conns) {
            $conns | Group-Object { "$($_.RemoteAddress) via $($names["$($_.LocalPort)"])" } | Sort-Object Name |
                ForEach-Object { Write-Host ('  {0,-40} {1} connection(s)' -f $_.Name, $_.Count) }
        } else { Write-Host '  none over TCP right now' }
        Write-Host '  (Hysteria2 uses UDP and is not listed here)'
    }
    Write-Host ''
    Write-Host '=== Recent log ==='
    if (Test-Path $LogFile) { Get-Content $LogFile -Tail 8 } else { Write-Host '  (empty)' }
    Write-Host ''
    Write-Host "Client files: $ClientDir"
}

function Invoke-Links {
    Use-State (Read-State)
    $h = $ServerHost
    if (-not $h) { $h = Get-PublicHost }
    if ($h -eq 'YOUR_PUBLIC_IP') { Write-Warn 'Could not detect the public IP; links contain a placeholder.' }
    Write-ClientBundle $h
    Write-ClientSummary $h
    if ($Show) {
        Write-Host ''
        Get-Content (Join-Path $ClientDir 'links.txt')
    }
}

# Same check as test-multi.sh: a temporary client reaches the server over loopback through each
# path and fetches a page; then the home network must be unreachable through it.
function Invoke-Test {
    Use-State (Read-State)
    if (-not (Get-ServerProcess)) { Fail 'Server is not running.' }
    $work = Join-Path ([IO.Path]::GetTempPath()) ("sarv-test-" + [guid]::NewGuid().ToString())
    New-Item -ItemType Directory -Path $work | Out-Null
    $base = Get-Random -Minimum 31000 -Maximum 32000
    $tags = @('reality-main', 'reality-alt', 'hysteria2', 'ss2022')
    $inbounds = @(); $rules = @()
    for ($i = 0; $i -lt $tags.Count; $i++) {
        $inbounds += "  { `"type`": `"mixed`", `"tag`": `"in-$($tags[$i])`", `"listen`": `"127.0.0.1`", `"listen_port`": $($base + $i) }"
        $rules += "  { `"inbound`": `"in-$($tags[$i])`", `"outbound`": `"$($tags[$i])`" }"
    }
    $cfg = "{ `"log`": { `"level`": `"error`" }, `"inbounds`": [`n$($inbounds -join ",`n")`n], `"outbounds`": [`n$(Get-ClientOutbounds '127.0.0.1')`n], `"route`": { `"rules`": [`n$($rules -join ",`n")`n] } }`n"
    $cfgPath = Join-Path $work 'client.json'
    Write-TextFile $cfgPath $cfg
    $client = $null
    $failed = 0
    try {
        Invoke-SingBox check -c $cfgPath | Out-Null
        $client = Start-Process -FilePath $SingBox -ArgumentList @('run', '-c', $cfgPath, '-D', $work) -PassThru `
            -RedirectStandardError (Join-Path $work 'client.log') -RedirectStandardOutput (Join-Path $work 'client.out') -NoNewWindow
        Start-Sleep -Seconds 2
        Write-Host '=== Loopback test through each path ==='
        for ($i = 0; $i -lt $tags.Count; $i++) {
            $code = & $Curl -s -o $NullDevice -w '%{http_code}' --max-time 15 -x "socks5h://127.0.0.1:$($base + $i)" https://www.gstatic.com/generate_204
            if ($code -eq '204') { Write-Ok $tags[$i] } else { Write-Host "[X]   $($tags[$i]) (HTTP $code)" -ForegroundColor Red; $failed++ }
        }
        $gw = $null
        if ($IsWin) {
            $gw = (Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object RouteMetric | Select-Object -First 1).NextHop
        }
        if ($gw -and $gw -ne '0.0.0.0') {
            $code = & $Curl -s -o $NullDevice -w '%{http_code}' --max-time 6 -x "socks5h://127.0.0.1:$base" "http://$gw/"
            if ($code -eq '000') { Write-Ok "home network ($gw) is not reachable through the VPN" }
            else { Write-Host "[X]   home network ($gw) answered through the VPN (HTTP $code)" -ForegroundColor Red; $failed++ }
        }
        if ($failed -gt 0) {
            Write-Host '--- client log ---'; Get-Content (Join-Path $work 'client.log') -Tail 20 -ErrorAction SilentlyContinue
            Write-Host '--- server log ---'; Get-Content $LogFile -Tail 20 -ErrorAction SilentlyContinue
            Fail "$failed check(s) failed"
        }
        Write-Host ''
        Write-Host 'All paths work locally. Next: forward the ports on the router, then test from outside.'
    } finally {
        if ($client) { Stop-Process -Id $client.Id -Force -ErrorAction SilentlyContinue; Start-Sleep -Milliseconds 500 }
        Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue
    }
}

function Invoke-Uninstall {
    Stop-Server -Quiet
    if ($IsWin) {
        Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
        Unregister-ScheduledTask -TaskName $DdnsTask -Confirm:$false -ErrorAction SilentlyContinue
        Unregister-ScheduledTask -TaskName $UpdatesTask -Confirm:$false -ErrorAction SilentlyContinue
        Get-NetFirewallRule -Group $FirewallGroup -ErrorAction SilentlyContinue | Remove-NetFirewallRule
        Remove-Item (Get-ShortcutPath) -ErrorAction SilentlyContinue
    }
    Write-Ok 'Server stopped, start-at-boot, DuckDNS and link updates removed, firewall rules removed'
    Write-Host "The secrets are kept in $StateDir so the same links work if you set it up again."
    Write-Host 'Delete that folder to remove them for good.'
}

# ---------------------------------------------------------------- main

try {
    if (-not (Test-Admin)) { Fail 'Run this as Administrator (the .cmd files do that for you).' }
    switch ($Command) {
        'setup'     { Invoke-Setup }
        'start'     { Use-State (Read-State); Write-ServerConfig; Start-Server }
        'stop'      { Stop-Server }
        'restart'   { Use-State (Read-State); Stop-Server -Quiet; Write-ServerConfig; Start-Server }
        'status'    { Invoke-Status }
        'links'     { Invoke-Links }
        'test'      { Invoke-Test }
        'uninstall' { Invoke-Uninstall }
        'ddns'      { Invoke-DdnsSetup }
        'ddns-off'  { Invoke-DdnsOff }
        'updates'     { Invoke-UpdatesOn }
        'updates-off' { Invoke-UpdatesOff }
    }
} catch {
    Write-Host ''
    Write-Host "[X]   $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
