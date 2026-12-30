# Gold Bank, the part that touches files. No window code in here, so it can be read and tested on its own.
#
# What it reads:   <profile>\log\run.*.log        the game's own run logs, for receipt lines of the Paydirt mod
#                  <profile>\player\owned.toml    for the one line "credits = <number>"
# What it writes:  <profile>\player\owned.toml    that one line, after a backup copy
#                  <profile>\goldbank\            the ledger (which receipts are paid) and the backups
# It never goes online, never starts another program and never touches the game itself.

Set-StrictMode -Version 2
$script:Inv = [Globalization.CultureInfo]::InvariantCulture
$script:Utf8 = New-Object Text.UTF8Encoding($false)
$script:MaxOz = 200.0          # no mat in the mod holds more, so a bigger receipt is not one of ours
$script:MinPrice = 50
$script:MaxPrice = 10000
$script:DefaultPrice = 1000

# Every player profile below %APPDATA%\Dirt Town that has an account file, the last used one first.
function Get-GoldProfiles([string]$Root) {
    if (-not (Test-Path -LiteralPath $Root)) { return @() }
    @(Get-ChildItem -LiteralPath $Root -Directory |
        Where-Object { $_.Name -match '^\d+$' -and (Test-Path -LiteralPath (Join-Path $_.FullName 'player\owned.toml')) } |
        Sort-Object { (Get-Item -LiteralPath (Join-Path $_.FullName 'player\owned.toml')).LastWriteTimeUtc } -Descending |
        ForEach-Object { $_.FullName })
}

function Test-GameRunning { [bool](Get-Process -Name 'dirttown' -ErrorAction SilentlyContinue) }

# The account line. Throws unless the file holds exactly one, so an unknown file format is never written to.
function Read-Account([string]$Profile) {
    $path = Join-Path $Profile 'player\owned.toml'
    $text = [IO.File]::ReadAllText($path, $script:Utf8)
    $found = [regex]::Matches($text, '(?m)^credits[ \t]*=[ \t]*(-?\d+(?:\.\d+)?)[ \t]*(?=\r?$)')
    if ($found.Count -ne 1) { throw 'ACCOUNT_FORMAT' }
    [pscustomobject]@{
        Path = $path; Text = $text; At = $found[0].Groups[1].Index; Length = $found[0].Groups[1].Length
        Credits = [decimal]::Parse($found[0].Groups[1].Value, $script:Inv)
    }
}

# Receipts, oldest first. A receipt's id is its log's name and its number in that log. Two forms:
#   GOLDBANK|1|plant|ounces            and            GOLDBANK|2|plant|ounces|m3 washed since the rinse before
# M3 is 0 where the plant did not know it.
function Get-Receipts([string]$Profile) {
    $dir = Join-Path $Profile 'log'
    if (-not (Test-Path -LiteralPath $dir)) { return @() }
    $rx = New-Object regex('^mod goldwaesche: print: GOLDBANK\|(?:1\|([^|]{1,40})\|(\d{1,3}\.\d{4})|2\|([^|]{1,40})\|(\d{1,3}\.\d{4})\|(\d{1,5}\.\d{2}))\s*$')
    $list = New-Object Collections.ArrayList
    foreach ($log in (Get-ChildItem -LiteralPath $dir -Filter 'run.*.log' | Sort-Object Name)) {
        $n = 0
        $stream = New-Object IO.FileStream($log.FullName, 'Open', 'Read', 'ReadWrite, Delete')
        $reader = New-Object IO.StreamReader($stream, $script:Utf8)
        try {
            while ($null -ne ($line = $reader.ReadLine())) {
                if (-not $line.StartsWith('mod goldwaesche: print: GOLDBANK|')) { continue }
                $m = $rx.Match($line)
                if (-not $m.Success) { continue }
                $n++
                $g = $(if ($m.Groups[1].Success) { 1 } else { 3 })
                $oz = [double]::Parse($m.Groups[$g + 1].Value, $script:Inv)
                $m3 = $(if ($g -eq 3) { [double]::Parse($m.Groups[5].Value, $script:Inv) } else { 0.0 })
                if ($oz -le 0 -or $oz -gt $script:MaxOz) { continue }
                [void]$list.Add([pscustomobject]@{ Id = "$($log.Name)#$n"; Plant = $m.Groups[$g].Value; Oz = $oz; M3 = $m3; When = $log.LastWriteTime })
            }
        } finally { $reader.Dispose() }
    }
    $list.ToArray()
}

# The ledger. A damaged one stops everything: starting a new one would pay old receipts again.
function Read-Ledger([string]$Profile) {
    $path = Join-Path $Profile 'goldbank\ledger.json'
    $ledger = [pscustomobject]@{ Path = $path; Price = $script:DefaultPrice; Payouts = 0; TotalOz = 0.0; Paid = @() }
    if (Test-Path -LiteralPath $path) {
        try {
            $j = [IO.File]::ReadAllText($path, $script:Utf8) | ConvertFrom-Json
            $ledger.Price = [Math]::Min($script:MaxPrice, [Math]::Max($script:MinPrice, [int]$j.price))
            $ledger.Payouts = [int]$j.payouts
            $ledger.TotalOz = [double]$j.totalOz
            $ledger.Paid = @($j.paid | Where-Object { $_ })
        } catch { throw 'LEDGER_DAMAGED' }
    }
    $ledger
}

function Write-FileSafely([string]$Path, [string]$Text) {
    $tmp = "$Path.goldbank.tmp"
    [IO.File]::WriteAllText($tmp, $Text, $script:Utf8)
    if (Test-Path -LiteralPath $Path) { [IO.File]::Replace($tmp, $Path, [NullString]::Value) } else { [IO.File]::Move($tmp, $Path) }
}

function Save-Ledger($Ledger) {
    [void][IO.Directory]::CreateDirectory((Split-Path $Ledger.Path))
    $json = [ordered]@{ version = 1; price = $Ledger.Price; payouts = $Ledger.Payouts; totalOz = [Math]::Round($Ledger.TotalOz, 4); paid = @($Ledger.Paid) } | ConvertTo-Json
    Write-FileSafely $Ledger.Path $json
}

function Get-Open([string]$Profile, $Ledger) {
    $paid = New-Object 'Collections.Generic.HashSet[string]'
    foreach ($id in $Ledger.Paid) { [void]$paid.Add([string]$id) }
    @(Get-Receipts $Profile | Where-Object { -not $paid.Contains($_.Id) })
}

function Get-Worth($Receipt, [int]$Price) { [Math]::Round([decimal]$Receipt.Oz * $Price, 2) }

# What was washed: ounces, the m3 of paydirt they came from and the average, ounces per 100 m3. The average leaves out
# receipts without m3 and is $null where none has any.
function Get-Yield($Receipts) {
    $oz = 0.0; $m3 = 0.0; $known = 0.0
    foreach ($r in $Receipts) { $oz += $r.Oz; if ($r.M3 -gt 0) { $m3 += $r.M3; $known += $r.Oz } }
    [pscustomobject]@{ Oz = $oz; M3 = $m3; Per100 = $(if ($m3 -gt 0) { $known / $m3 * 100 } else { $null }) }
}

# Pays the given receipts: backup, account line, check, ledger. If the ledger cannot be written, the account goes back.
function Invoke-Payout([string]$Profile, $Receipts, [scriptblock]$GameRunning = { Test-GameRunning }) {
    if (& $GameRunning) { throw 'GAME_RUNNING' }
    $ledger = Read-Ledger $Profile
    $open = New-Object 'Collections.Generic.HashSet[string]'
    foreach ($r in (Get-Open $Profile $ledger)) { [void]$open.Add($r.Id) }
    $pay = @($Receipts | Where-Object { $open.Contains($_.Id) })      # anything paid since the window read it drops out
    if ($pay.Count -eq 0) { throw 'NOTHING_OPEN' }
    $sum = [decimal]0; $oz = 0.0
    foreach ($r in $pay) { $sum += (Get-Worth $r $ledger.Price); $oz += $r.Oz }

    $account = Read-Account $Profile
    $after = $account.Credits + $sum
    $backups = Join-Path $Profile 'goldbank\backups'
    [void][IO.Directory]::CreateDirectory($backups)
    $backup = Join-Path $backups ('owned.{0}.toml' -f (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
    [IO.File]::Copy($account.Path, $backup, $false)

    if (& $GameRunning) { throw 'GAME_RUNNING' }
    $text = $account.Text.Remove($account.At, $account.Length).Insert($account.At, $after.ToString('0.00', $script:Inv))
    try {
        Write-FileSafely $account.Path $text
        if ((Read-Account $Profile).Credits -ne [Math]::Round($after, 2)) { throw 'CHECK_FAILED' }
        $ledger.Paid = @($ledger.Paid) + @($pay | ForEach-Object { $_.Id })
        $ledger.Payouts++
        $ledger.TotalOz += $oz
        Save-Ledger $ledger
    } catch {
        [IO.File]::Copy($backup, $account.Path, $true)
        throw
    }
    [pscustomobject]@{ Sum = $sum; Oz = $oz; Before = $account.Credits; After = $after; Backup = $backup; Number = $ledger.Payouts; Count = $pay.Count }
}
