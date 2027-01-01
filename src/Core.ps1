# Gold Bank, the part that touches files. No window code in here, so it can be read and tested on its own.
#
# What it reads:   <profile>\log\run.*.log        the game's own run logs, for receipt lines of The Gold Nugget mod
#                  <profile>\player\owned.toml    for the one line "credits = <number>"
#                  <profile>\player\logbook.toml  the game's own logbook: hours and tonnes of every machine driven
# What it writes:  <profile>\player\owned.toml    that one line, after a backup copy
#                  <profile>\goldbank\            the ledger (receipts paid, totals, running costs) and the backups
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

# The mod's lines in one run log. Read once and kept until the file changes. Three forms:
#   GOLDBANK|1|plant|ounces     GOLDBANK|2|plant|ounces|m3 washed since the rinse before     GOLDBANK|3|plant|seconds run|line number
$script:LogCache = @{}
function Read-Log($File) {
    $key = "$($File.Length) $($File.LastWriteTimeUtc.Ticks)"
    $old = $script:LogCache[$File.FullName]
    if ($old -and $old.Key -eq $key) { return $old }
    $gold = New-Object regex('^mod goldwaesche: print: GOLDBANK\|(?:1\|([^|]{1,40})\|(\d{1,3}\.\d{4})|2\|([^|]{1,40})\|(\d{1,3}\.\d{4})\|(\d{1,5}\.\d{2}))\s*$')
    $run = New-Object regex('^mod goldwaesche: print: GOLDBANK\|3\|([^|]{1,40})\|(\d{1,3})\|\d{1,6}\s*$')
    $receipts = New-Object Collections.ArrayList; $runs = New-Object Collections.ArrayList
    $n = 0
    $stream = New-Object IO.FileStream($File.FullName, 'Open', 'Read', 'ReadWrite, Delete')
    $reader = New-Object IO.StreamReader($stream, $script:Utf8)
    try {
        while ($null -ne ($line = $reader.ReadLine())) {
            if (-not $line.StartsWith('mod goldwaesche: print: GOLDBANK|')) { continue }
            $m = $run.Match($line)
            if ($m.Success) { [void]$runs.Add([pscustomobject]@{ Plant = $m.Groups[1].Value; Seconds = [int]$m.Groups[2].Value }); continue }
            $m = $gold.Match($line)
            if (-not $m.Success) { continue }
            $n++
            $g = $(if ($m.Groups[1].Success) { 1 } else { 3 })
            $oz = [double]::Parse($m.Groups[$g + 1].Value, $script:Inv)
            $m3 = $(if ($g -eq 3) { [double]::Parse($m.Groups[5].Value, $script:Inv) } else { 0.0 })
            if ($oz -le 0 -or $oz -gt $script:MaxOz) { continue }
            [void]$receipts.Add([pscustomobject]@{ Id = "$($File.Name)#$n"; Plant = $m.Groups[$g].Value; Oz = $oz; M3 = $m3; When = $File.LastWriteTime })
        }
    } finally { $reader.Dispose() }
    $script:LogCache[$File.FullName] = [pscustomobject]@{ Key = $key; Name = $File.Name; Receipts = $receipts.ToArray(); Runs = $runs.ToArray() }
    $script:LogCache[$File.FullName]
}
function Get-Logs([string]$Profile) {
    $dir = Join-Path $Profile 'log'
    if (-not (Test-Path -LiteralPath $dir)) { return @() }
    @(Get-ChildItem -LiteralPath $dir -Filter 'run.*.log' | Sort-Object Name | ForEach-Object { Read-Log $_ })
}
# Receipts, oldest first. A receipt's id is its log's name and its number in that log. M3 is 0 where the plant did not know it.
function Get-Receipts([string]$Profile) { @(Get-Logs $Profile | ForEach-Object { $_.Receipts }) }

# The ledger. A damaged one stops everything: starting a new one would pay old receipts again.
function Read-Ledger([string]$Profile) {
    $path = Join-Path $Profile 'goldbank\ledger.json'
    $ledger = [pscustomobject]@{ Path = $path; Price = $script:DefaultPrice; Payouts = 0; TotalOz = 0.0; Paid = @()
        Since = ''; Plants = @{}; Runs = @{}; Base = $null; Rates = @{}
        Charged = @{}; Spent = @{}; Owed = [decimal]0 }             # hours already charged, money charged for them, costs waiting for the next gold
    if (Test-Path -LiteralPath $path) {
        try {
            $j = [IO.File]::ReadAllText($path, $script:Utf8) | ConvertFrom-Json
            $ledger.Price = [Math]::Min($script:MaxPrice, [Math]::Max($script:MinPrice, [int]$j.price))
            $ledger.Payouts = [int]$j.payouts
            $ledger.TotalOz = [double]$j.totalOz
            $ledger.Paid = @($j.paid | Where-Object { $_ })
            if ($j.version -ge 2) {
                $ledger.Since = [string]$j.since
                foreach ($q in $j.plants.PSObject.Properties) {
                    $v = $q.Value; $ledger.Plants[$q.Name] = @{ Oz = [double]$v.oz; M3 = [double]$v.m3; Known = [double]$v.known; Money = [decimal]$v.money; Seconds = [double]$v.seconds } }
                foreach ($q in $j.runs.PSObject.Properties) { $ledger.Runs[$q.Name] = [int]$q.Value }
                if ($j.base) { $ledger.Base = @{}; foreach ($q in $j.base.PSObject.Properties) { $ledger.Base[$q.Name] = [double]$q.Value } }
                foreach ($q in $j.rates.PSObject.Properties) { $ledger.Rates[$q.Name] = [int]$q.Value }
                if ($j.PSObject.Properties['charged']) {
                    foreach ($q in $j.charged.PSObject.Properties) { $ledger.Charged[$q.Name] = [double]$q.Value }
                    foreach ($q in $j.spent.PSObject.Properties) { $ledger.Spent[$q.Name] = [decimal]$q.Value }
                    $ledger.Owed = [decimal]$j.owed
                }
            }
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
    $plants = [ordered]@{}
    foreach ($n in ($Ledger.Plants.Keys | Sort-Object)) {
        $v = $Ledger.Plants[$n]
        $plants[$n] = [ordered]@{ oz = [Math]::Round($v.Oz, 4); m3 = [Math]::Round($v.M3, 2); known = [Math]::Round($v.Known, 4); money = $v.Money; seconds = $v.Seconds }
    }
    $json = [ordered]@{ version = 2; price = $Ledger.Price; payouts = $Ledger.Payouts; totalOz = [Math]::Round($Ledger.TotalOz, 4); since = $Ledger.Since
        plants = $plants; runs = $Ledger.Runs; base = $Ledger.Base; rates = $Ledger.Rates; charged = $Ledger.Charged; spent = $Ledger.Spent; owed = $Ledger.Owed; paid = @($Ledger.Paid) } | ConvertTo-Json -Depth 5
    Write-FileSafely $Ledger.Path $json
}

function Get-Open([string]$Profile, $Ledger) {
    $paid = New-Object 'Collections.Generic.HashSet[string]'
    foreach ($id in $Ledger.Paid) { [void]$paid.Add([string]$id) }
    @(Get-Receipts $Profile | Where-Object { -not $paid.Contains($_.Id) })
}

function Get-Worth($Receipt, [int]$Price) { [Math]::Round([decimal]$Receipt.Oz * $Price, 2) }

# What was washed: ounces, the m3 of gravel they came from and the average, ounces per 100 m3. The average leaves out
# receipts without m3 and is $null where none has any.
function Get-Yield($Receipts) {
    $oz = 0.0; $m3 = 0.0; $known = 0.0
    foreach ($r in $Receipts) { $oz += $r.Oz; if ($r.M3 -gt 0) { $m3 += $r.M3; $known += $r.Oz } }
    [pscustomobject]@{ Oz = $oz; M3 = $m3; Per100 = $(if ($m3 -gt 0) { $known / $m3 * 100 } else { $null }) }
}

# ---------------------------------------------------------------- the operations book
function Get-PlantEntry($Ledger, [string]$Name) {
    if (-not $Ledger.Plants.ContainsKey($Name)) { $Ledger.Plants[$Name] = @{ Oz = 0.0; M3 = 0.0; Known = 0.0; Money = [decimal]0; Seconds = 0.0 } }
    $Ledger.Plants[$Name]
}

# The game's logbook: hours in the seat with the engine running and tonnes moved, one entry a machine, mods included.
function Get-Logbook([string]$Profile) {
    $path = Join-Path $Profile 'player\logbook.toml'; $book = @{}
    if (-not (Test-Path -LiteralPath $path)) { return $book }
    $id = $null
    foreach ($line in [IO.File]::ReadAllLines($path, $script:Utf8)) {
        if ($line -match '^\[([A-Za-z0-9_]{1,40})\]\s*$') { $id = $Matches[1]; $book[$id] = @{ Hours = 0.0; Tonnes = 0.0 } }
        elseif ($id -and $line -match '^(hours|tonnes)\s*=\s*(\d+(?:\.\d+)?)\s*$') { $book[$id][$(if ($Matches[1] -eq 'hours') { 'Hours' } else { 'Tonnes' })] = [double]::Parse($Matches[2], $script:Inv) }
    }
    $book
}

# Brings the ledger up to date in memory and says whether anything changed. The book starts the first time it is opened:
# hours driven before that have no gold to set against and are left out.
function Update-Book([string]$Profile, $Ledger) {
    $changed = $false
    if ($null -eq $Ledger.Base) {
        $Ledger.Base = @{}; $Ledger.Since = (Get-Date).ToString('yyyy-MM-dd', $script:Inv); $changed = $true
        $now = Get-Logbook $Profile
        foreach ($id in $now.Keys) { $Ledger.Base[$id] = $now[$id].Hours }
    }
    $logs = Get-Logs $Profile
    foreach ($log in $logs) {
        $seen = $(if ($Ledger.Runs.ContainsKey($log.Name)) { $Ledger.Runs[$log.Name] } else { 0 })
        if ($log.Runs.Count -le $seen) { continue }
        for ($i = $seen; $i -lt $log.Runs.Count; $i++) { (Get-PlantEntry $Ledger $log.Runs[$i].Plant).Seconds += $log.Runs[$i].Seconds }
        $Ledger.Runs[$log.Name] = $log.Runs.Count; $changed = $true
    }
    $changed
}

$script:PlantRates = @{ 'Nugget 30' = 400; 'Klondike 125' = 1500; 'Bonanza 450' = 5000 }
$script:MachineRates = @{ dirtbike = 20; snowmobile = 20; truck = 100; bohrschlepper_s3 = 250; brecher_s3 = 600 }
$script:OwnNames = @{ bohrschlepper_s3 = 'Prospektor 12'; brecher_s3 = 'Balls Breaker 80' }
$script:MaxRate = 50000
function Get-Rate($Ledger, [string]$Id, [bool]$Plant) {
    if ($Ledger.Rates.ContainsKey($Id)) { return $Ledger.Rates[$Id] }
    $known = $(if ($Plant) { $script:PlantRates } else { $script:MachineRates })
    if ($known.ContainsKey($Id)) { $known[$Id] } else { 400 }
}
# The logbook only has ids: "komatsu_pc7000" is shown as "Komatsu PC7000".
function Get-MachineName([string]$Id) {
    if ($script:OwnNames.ContainsKey($Id)) { return $script:OwnNames[$Id] }
    (@($Id.Split('_') | Where-Object { $_ } | ForEach-Object { if ($_ -match '\d') { $_.ToUpperInvariant() } else { $_.Substring(0, 1).ToUpperInvariant() + $_.Substring(1) } }) -join ' ')
}

# What a plant or machine cost so far: hours already charged at the rate of that time, the rest at today's.
function Get-Cost($Ledger, [string]$Id, [double]$Hours, [int]$Rate) {
    $before = $(if ($Ledger.Charged.ContainsKey($Id)) { $Ledger.Charged[$Id] } else { 0.0 })
    $new = [Math]::Round([decimal][Math]::Max(0.0, $Hours - $before) * $Rate, 2)
    [pscustomobject]@{ New = $new; All = $new + $(if ($Ledger.Spent.ContainsKey($Id)) { $Ledger.Spent[$Id] } else { [decimal]0 }) }
}

# Everything mined, paid or not, and what running the plants and machines cost at so much an hour.
function Get-Book([string]$Profile, $Ledger, $Open) {
    $oz = 0.0; $m3 = 0.0; $known = 0.0; $income = [decimal]0; $cost = [decimal]0; $new = [decimal]0
    $rows = New-Object Collections.ArrayList
    $names = @(@($Ledger.Plants.Keys) + @($Open | ForEach-Object { $_.Plant }) | Where-Object { $_ } | Sort-Object -Unique)
    foreach ($n in $names) {
        $v = $(if ($Ledger.Plants.ContainsKey($n)) { $Ledger.Plants[$n].Clone() } else { @{ Oz = 0.0; M3 = 0.0; Known = 0.0; Money = [decimal]0; Seconds = 0.0 } })
        foreach ($r in $Open) { if ($r.Plant -eq $n) { $v.Oz += $r.Oz; $v.Money += Get-Worth $r $Ledger.Price; if ($r.M3 -gt 0) { $v.M3 += $r.M3; $v.Known += $r.Oz } } }
        $rate = Get-Rate $Ledger $n $true; $c = Get-Cost $Ledger $n ($v.Seconds / 3600) $rate
        $oz += $v.Oz; $m3 += $v.M3; $known += $v.Known; $income += $v.Money; $cost += $c.All; $new += $c.New
        [void]$rows.Add([pscustomobject]@{ Id = $n; Name = $n; Plant = $true; Hours = $v.Seconds / 3600; AllHours = $v.Seconds / 3600; Oz = $v.Oz; Tonnes = 0.0; Rate = $rate; Cost = $c.All; New = $c.New })
    }
    $log = Get-Logbook $Profile
    foreach ($id in $log.Keys) {
        $h = $log[$id].Hours - $(if ($Ledger.Base -and $Ledger.Base.ContainsKey($id)) { $Ledger.Base[$id] } else { 0 })
        if ($h -lt 0) { $h = 0 }                                      # the game's logbook was started afresh
        $rate = Get-Rate $Ledger $id $false; $c = Get-Cost $Ledger $id $h $rate; $cost += $c.All; $new += $c.New
        [void]$rows.Add([pscustomobject]@{ Id = $id; Name = Get-MachineName $id; Plant = $false; Hours = $h; AllHours = $log[$id].Hours; Oz = 0.0; Tonnes = $log[$id].Tonnes; Rate = $rate; Cost = $c.All; New = $c.New })
    }
    [pscustomobject]@{ Oz = $oz; M3 = $m3; Per100 = $(if ($m3 -gt 0) { $known / $m3 * 100 } else { $null }); Income = $income; Cost = $cost; Profit = $income - $cost; Due = $new + $Ledger.Owed; Since = $Ledger.Since
        Rows = @($rows | Sort-Object @{ e = 'Plant'; Descending = $true }, @{ e = 'Hours'; Descending = $true }, @{ e = 'AllHours'; Descending = $true }, Name) }
}

# Gold less running costs. Costs are taken off the gold only: the account never goes down, what is left waits.
function Get-Settlement([decimal]$Gold, [decimal]$Due) {
    $taken = [Math]::Min($Gold, $Due)
    [pscustomobject]@{ Gold = $Gold; Taken = $taken; Net = $Gold - $taken; Left = $Due - $taken }
}

# Pays the given receipts: backup, account line, check, ledger. If the ledger cannot be written, the account goes back.
function Invoke-Payout([string]$Profile, $Receipts, [scriptblock]$GameRunning = { Test-GameRunning }) {
    if (& $GameRunning) { throw 'GAME_RUNNING' }
    $ledger = Read-Ledger $Profile
    [void](Update-Book $Profile $ledger)
    $open = New-Object 'Collections.Generic.HashSet[string]'
    foreach ($r in (Get-Open $Profile $ledger)) { [void]$open.Add($r.Id) }
    $pay = @($Receipts | Where-Object { $open.Contains($_.Id) })      # anything paid since the window read it drops out
    if ($pay.Count -eq 0) { throw 'NOTHING_OPEN' }
    $sum = [decimal]0; $oz = 0.0
    foreach ($r in $pay) { $sum += (Get-Worth $r $ledger.Price); $oz += $r.Oz }

    $book = Get-Book $Profile $ledger $pay
    $deal = Get-Settlement $sum $book.Due

    $account = Read-Account $Profile
    $after = $account.Credits + $deal.Net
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
        foreach ($r in $pay) {
            $e = Get-PlantEntry $ledger $r.Plant
            $e.Oz += $r.Oz; $e.Money += Get-Worth $r $ledger.Price
            if ($r.M3 -gt 0) { $e.M3 += $r.M3; $e.Known += $r.Oz }
        }
        foreach ($row in $book.Rows) {
            if ($row.New -gt 0 -or $row.Hours -gt 0) { $ledger.Charged[$row.Id] = [Math]::Round($row.Hours, 6); $ledger.Spent[$row.Id] = $row.Cost }
        }
        $ledger.Owed = $deal.Left
        Save-Ledger $ledger
    } catch {
        [IO.File]::Copy($backup, $account.Path, $true)
        throw
    }
    [pscustomobject]@{ Sum = $deal.Net; Gold = $sum; Costs = $deal.Taken; Left = $deal.Left; Oz = $oz; Before = $account.Credits; After = $after; Backup = $backup; Number = $ledger.Payouts; Count = $pay.Count }
}
