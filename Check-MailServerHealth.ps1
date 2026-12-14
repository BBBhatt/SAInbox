<#
.SYNOPSIS
    One command that says whether a Windows mail server is healthy.

.DESCRIPTION
    Checks, in order: the service, the three mail ports, the database, the disk that holds
    the mail, and the tail of the log. Prints PASS / WARN / FAIL for each, and exits 1 if
    anything failed - so Task Scheduler can mail the output when it is not all green.

    Windows PowerShell 5.1, no modules, no internet access.

.PARAMETER ServiceName
    The Windows service name. SAInboxMailServer for SAInbox.

.PARAMETER LogPath
    Full path to the service log. Skipped if empty.

.PARAMETER DataDrive
    The drive that holds the mail store, for example E: or E:\Mail. Skipped if empty.

.PARAMETER SqlServer
    Instance name, for example .\SQLEXPRESS or SERVER\SQLEXPRESS,1433. Skipped if empty.

.PARAMETER Database
    Database name, EmailHub for SAInbox.

.PARAMETER SqlUser / SqlPassword
    SQL authentication. Leave empty to try the current Windows account.

.PARAMETER Ports
    Ports to test. Default 110, 143, 587.

.EXAMPLE
    .\Check-MailServerHealth.ps1 -ServiceName SAInboxMailServer -DataDrive E: `
        -SqlServer '.\SQLEXPRESS' -Database EmailHub -SqlUser sa -SqlPassword 'secret'
#>

[CmdletBinding()]
param(
    [string] $ServiceName = "SAInboxMailServer",
    [string] $LogPath,
    [string] $DataDrive,
    [string] $SqlServer,
    [string] $Database = "EmailHub",
    [string] $SqlUser,
    [string] $SqlPassword,
    [int[]]  $Ports = @(110, 143, 587),
    [int]    $LogTailLines = 200
)

$ErrorActionPreference = "Continue"
$failed = 0
$warned = 0

function Say {
    param([string] $State, [string] $What, [string] $Detail)

    $colour = "Green"
    if ($State -eq "WARN") { $colour = "Yellow" }
    if ($State -eq "FAIL") { $colour = "Red" }

    Write-Host ("{0,-5} {1,-34} {2}" -f $State, $What, $Detail) -ForegroundColor $colour
}

# ---------------------------------------------------------------- the service
try {
    $svc = Get-Service -Name $ServiceName -ErrorAction Stop

    if ($svc.Status -eq "Running") {
        Say "PASS" "service $ServiceName" "running"
    }
    else {
        Say "FAIL" "service $ServiceName" "$($svc.Status)"
        $failed++
    }
}
catch {
    Say "FAIL" "service $ServiceName" "not installed"
    $failed++
}

# ---------------------------------------------------------------- the ports
foreach ($port in $Ports) {
    $listening = $false

    try {
        $conns = Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction Stop
        if ($conns) { $listening = $true }
    }
    catch {
        # Get-NetTCPConnection is missing on older builds; fall back to netstat
        $line = netstat -an | Select-String -Pattern ":$port\s" | Select-String -Pattern "LISTEN"
        if ($line) { $listening = $true }
    }

    if ($listening) {
        Say "PASS" "port $port" "listening"
    }
    else {
        Say "FAIL" "port $port" "nothing is listening"
        $failed++
    }
}

# ---------------------------------------------------------------- the database
if ($SqlServer) {
    try {
        if ($SqlUser) {
            $connString = "Server=$SqlServer;Database=master;User ID=$SqlUser;Password=$SqlPassword;TrustServerCertificate=True;Connection Timeout=10"
        }
        else {
            $connString = "Server=$SqlServer;Database=master;Integrated Security=True;TrustServerCertificate=True;Connection Timeout=10"
        }

        $connection = New-Object System.Data.SqlClient.SqlConnection $connString
        $connection.Open()

        $command = $connection.CreateCommand()
        $command.CommandText = @"
SELECT
    (SELECT SUM(size) * 8.0 / 1024 FROM sys.master_files WHERE database_id = DB_ID('$Database')) AS SizeMb,
    (SELECT COUNT(*) FROM sys.databases WHERE name = '$Database') AS Exists_
"@

        $reader = $command.ExecuteReader()
        $sizeMb = 0
        $exists = 0

        if ($reader.Read()) {
            $exists = [int] $reader["Exists_"]
            if ($reader["SizeMb"] -ne [DBNull]::Value) { $sizeMb = [double] $reader["SizeMb"] }
        }

        $reader.Close()
        $connection.Close()

        if ($exists -eq 0) {
            Say "FAIL" "database $Database" "not found on $SqlServer"
            $failed++
        }
        else {
            # SQL Server Express stops growing at 10 GB; warn at 80% of that
            $percent = [math]::Round(($sizeMb / 10240) * 100, 0)
            $state = "PASS"

            if ($percent -ge 90) { $state = "FAIL"; $failed++ }
            elseif ($percent -ge 80) { $state = "WARN"; $warned++ }

            Say $state "database $Database" ("reachable, {0:N0} MB, {1}% of the 10 GB Express limit" -f $sizeMb, $percent)
        }
    }
    catch {
        Say "FAIL" "database $Database" $_.Exception.Message
        $failed++
    }
}

# ---------------------------------------------------------------- the disk
if ($DataDrive) {
    try {
        $driveLetter = $DataDrive.Substring(0, 2)
        $disk = Get-PSDrive -Name $driveLetter.TrimEnd(":") -ErrorAction Stop

        $freeGb = [math]::Round($disk.Free / 1GB, 0)
        $usedGb = [math]::Round($disk.Used / 1GB, 0)
        $totalGb = $freeGb + $usedGb

        $state = "PASS"
        if ($freeGb -lt 5) { $state = "FAIL"; $failed++ }
        elseif ($freeGb -lt 20) { $state = "WARN"; $warned++ }

        Say $state "drive $driveLetter" ("{0:N0} GB free of {1:N0} GB" -f $freeGb, $totalGb)
    }
    catch {
        Say "WARN" "drive $DataDrive" "could not be read"
        $warned++
    }
}

# ---------------------------------------------------------------- the log
if ($LogPath -and (Test-Path -LiteralPath $LogPath)) {
    try {
        $lines = Get-Content -LiteralPath $LogPath -Tail $LogTailLines -ErrorAction Stop
        $errors = @($lines | Where-Object { $_ -match "\bERROR\b|\bFATAL\b|\bException\b" })
        $last = ($lines | Select-Object -Last 1)

        if ($errors.Count -gt 0) {
            Say "WARN" "log" ("{0} errors in the last {1} lines" -f $errors.Count, $LogTailLines)
            Write-Host ("      last error: {0}" -f $errors[-1]) -ForegroundColor DarkYellow
            $warned++
        }
        else {
            Say "PASS" "log" "no errors in the last $LogTailLines lines"
        }

        if ($last) { Write-Host ("      last line : {0}" -f $last.Trim()) -ForegroundColor DarkGray }
    }
    catch {
        Say "WARN" "log" "could not be read"
        $warned++
    }
}
elseif ($LogPath) {
    Say "WARN" "log" "not found at $LogPath"
    $warned++
}

# ---------------------------------------------------------------- the verdict
Write-Host ""

if ($failed -gt 0) {
    Write-Host ("RESULT: {0} failed, {1} warnings - mail is not being delivered properly." -f $failed, $warned) -ForegroundColor Red
    exit 1
}

if ($warned -gt 0) {
    Write-Host ("RESULT: all checks passed, {0} warnings worth a look." -f $warned) -ForegroundColor Yellow
    exit 0
}

Write-Host "RESULT: all checks passed." -ForegroundColor Green
exit 0
