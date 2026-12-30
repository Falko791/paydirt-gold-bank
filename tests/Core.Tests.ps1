# Tests for src\Core.ps1 on a made-up profile in the temp folder. Your real profile is never touched.
# Run: powershell -NoProfile -ExecutionPolicy Bypass -File tests\Core.Tests.ps1
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\src\Core.ps1')
$script:bad = 0
function Check($what, [bool]$ok) { if ($ok) { "  ok    $what" } else { $script:bad++; "  FAIL  $what" } }
function Fails([scriptblock]$b) { try { & $b | Out-Null; '' } catch { $_.Exception.Message } }
$no = { $false }; $yes = { $true }

$root = Join-Path ([IO.Path]::GetTempPath()) ('goldbank-test-' + [guid]::NewGuid().ToString('N'))
$p = Join-Path $root '1000'
foreach ($d in 'player', 'log') { [void](New-Item -ItemType Directory -Force (Join-Path $p $d)) }
$owned = Join-Path $p 'player\owned.toml'
$start = "# What the player owns, gr" + [char]0xFC + "n`nstart = 1`nclasses = [`"dozer`"]`ncredits = -1234.50`n"
[IO.File]::WriteAllText($owned, $start, $Utf8)
$log = Join-Path $p 'log\run.20270101-120000.1.log'
[IO.File]::WriteAllLines($log, [string[]]@(
    'Dirt Town', 'mod goldwaesche: print: GOLDBANK|1|Nugget 30|4.0000', 'mod goldwaesche: print: GOLDBANK|1|Nugget 30|4.0000',
    'mod other: print: GOLDBANK|1|Nugget 30|50.0000', 'mod goldwaesche: print: GOLDBANK|1|Bonanza 450|999.0000',
    'mod goldwaesche: print: GOLDBANK|2|Nugget 30|4.0000', 'mod goldwaesche: print: GOLDBANK|4|Nugget 30|4.0000|1.00', 'mod goldwaesche: toast: GOLDBANK|1|Nugget 30|4.0000'), $Utf8)
try {
    $before = [Threading.Thread]::CurrentThread.CurrentCulture
    [Threading.Thread]::CurrentThread.CurrentCulture = 'de-DE'          # a comma for decimals must not matter
    Check 'finds the profile' (@(Get-GoldProfiles $root).Count -eq 1)
    Check 'a missing root gives none' (@(Get-GoldProfiles (Join-Path $root 'none')).Count -eq 0)
    $r = @(Get-Receipts $p)
    Check 'two equal receipts are two; foreign mods, other formats and oversized ones are not' ($r.Count -eq 2)
    Check 'refuses while the game runs' ((Fails { Invoke-Payout $p $r $yes }) -eq 'GAME_RUNNING')
    Check 'and wrote nothing' ([IO.File]::ReadAllText($owned, $Utf8) -ceq $start)
    $x = Invoke-Payout $p $r $no
    Check 'pays 8 oz at 1000' ($x.Sum -eq 8000 -and (Read-Account $p).Credits -eq 6765.50)
    Check 'changes only the credits line' ([IO.File]::ReadAllText($owned, $Utf8) -ceq $start.Replace('-1234.50', '6765.50'))
    Check 'backup is the old file' ([IO.File]::ReadAllText($x.Backup, $Utf8) -ceq $start)
    Check 'nothing is paid twice' ((Fails { Invoke-Payout $p $r $no }) -eq 'NOTHING_OPEN' -and (Read-Account $p).Credits -eq 6765.50)
    [IO.File]::AppendAllText($log, "mod goldwaesche: print: GOLDBANK|2|Klondike 125|0.3333|2.50`n", $Utf8)
    $y = Get-Yield $r
    Check 'old receipts have no average' ($y.Oz -eq 8 -and $y.M3 -eq 0 -and $null -eq $y.Per100)
    $l = Read-Ledger $p; $l.Price = 150; Save-Ledger $l
    $o = Get-Open $p (Read-Ledger $p)
    Check 'a new receipt has its m3; the average is oz per 100 m3' ($o[0].Plant -eq 'Klondike 125' -and $o[0].M3 -eq 2.5 -and [Math]::Abs((Get-Yield $o).Per100 - 13.332) -lt 1e-9)
    Check 'receipts without m3 stay out of the average' ([Math]::Abs((Get-Yield (@($o) + @($r))).Per100 - 13.332) -lt 1e-9)
    $x = Invoke-Payout $p $o $no
    Check 'a later receipt pays at the new price, rounded to cents' ($x.Sum -eq 50 -and $x.Count -eq 1 -and $x.Number -eq 2)

    # the operations book
    $lb = Join-Path $p 'player\logbook.toml'
    function Hours($d, $k) { [IO.File]::WriteAllText($lb, "# x`n`n[dozer]`nhours = $d`ntonnes = 12.5`nrecoveries = 0`n`n[komatsu_pc7000]`nhours = $k`ntonnes = 90.0000`nrecoveries = 1`n", $Utf8) }
    $l = Read-Ledger $p
    Check 'totals are kept over payouts' ([Math]::Abs($l.Plants['Nugget 30'].Oz - 8) -lt 1e-9 -and $l.Plants['Klondike 125'].M3 -eq 2.5 -and $l.Plants['Nugget 30'].Money -eq 8000)
    $l.Base = $null; Hours '2.000000' '1.500000'
    Check 'the book starts at the hours of today' ((Update-Book $p $l) -and $l.Base['dozer'] -eq 2 -and $l.Since -match '^\d{4}-\d\d-\d\d$')
    Save-Ledger $l
    Hours '3.500000' '1.750000'
    [IO.File]::AppendAllText($log, "mod goldwaesche: print: GOLDBANK|3|Nugget 30|60|1`nmod goldwaesche: print: GOLDBANK|3|Nugget 30|60|2`nmod goldwaesche: print: GOLDBANK|2|Nugget 30|2.0000|20.00`n", $Utf8)
    $l = Read-Ledger $p; [void](Update-Book $p $l); Save-Ledger $l
    $l = Read-Ledger $p
    Check 'run minutes count once' ($l.Plants['Nugget 30'].Seconds -eq 120 -and -not (Update-Book $p $l) -and $l.Plants['Nugget 30'].Seconds -eq 120)
    $l.Rates['Nugget 30'] = 3000; $l.Rates['komatsu_pc7000'] = 1000; $l.Price = 1000
    $b = Get-Book $p $l (Get-Open $p $l)
    $k = $b.Rows | Where-Object Id -eq 'komatsu_pc7000'
    Check 'other mods: hours since the start, all hours, tonnes, name' ($k.Hours -eq 0.25 -and $k.AllHours -eq 1.75 -and $k.Tonnes -eq 90 -and $k.Name -ceq 'Komatsu PC7000')
    Check 'costs: 100 plant + 600 dozer + 250 Komatsu' ($b.Cost -eq 950)
    Check 'mined includes what is not paid yet; profit is income less costs' ([Math]::Abs($b.Oz - 10.3333) -lt 1e-9 -and $b.Income -eq 10050 -and $b.Profit -eq 9100)
    Check 'plants come first' ($b.Rows[0].Plant)
    Save-Ledger $l; $was = (Read-Account $p).Credits
    $x = Invoke-Payout $p (Get-Open $p $l) $no
    Check 'cash in: 2000 of gold less 950 of costs' ($x.Gold -eq 2000 -and $x.Costs -eq 950 -and $x.Sum -eq 1050 -and (Read-Account $p).Credits - $was -eq 1050)
    $l = Read-Ledger $p; $b = Get-Book $p $l @()
    Check 'charged hours are not charged again, the total stays' ($b.Due -eq 0 -and $b.Cost -eq 950)
    $l.Rates['dozer'] = 10000; $b = Get-Book $p $l @()
    Check 'a new rate only counts for new hours' ($b.Due -eq 0 -and $b.Cost -eq 950)
    Hours '3.600000' '1.750000'; Save-Ledger $l
    [IO.File]::AppendAllText($log, "mod goldwaesche: print: GOLDBANK|2|Nugget 30|0.4000|4.00`n", $Utf8)
    $was = (Read-Account $p).Credits; $x = Invoke-Payout $p (Get-Open $p (Read-Ledger $p)) $no
    Check 'costs above the gold: account unchanged, the rest waits' ($x.Sum -eq 0 -and $x.Costs -eq 400 -and $x.Left -eq 600 -and (Read-Account $p).Credits -eq $was)
    [IO.File]::AppendAllText($log, "mod goldwaesche: print: GOLDBANK|2|Nugget 30|1.0000|4.00`n", $Utf8)
    $x = Invoke-Payout $p (Get-Open $p (Read-Ledger $p)) $no
    Check 'and comes off the next gold' ($x.Costs -eq 600 -and $x.Sum -eq 400 -and (Read-Ledger $p).Owed -eq 0)

    [IO.File]::WriteAllText($owned, "start = 1`n", $Utf8)
    [IO.File]::AppendAllText($log, "mod goldwaesche: print: GOLDBANK|1|Nugget 30|1.0000`n", $Utf8)
    Check 'an account file without the line is refused' ((Fails { Invoke-Payout $p (Get-Open $p (Read-Ledger $p)) $no }) -eq 'ACCOUNT_FORMAT')
    [IO.File]::WriteAllText($owned, $start, $Utf8)
    $lock = [IO.File]::Open((Join-Path $p 'goldbank\ledger.json'), 'Open', 'Read', 'Read')
    $open = Get-Open $p (Read-Ledger $p)
    $msg = Fails { Invoke-Payout $p $open $no }
    $lock.Dispose()
    Check 'ledger not writable: the account goes back' ($msg -ne '' -and [IO.File]::ReadAllText($owned, $Utf8) -ceq $start)
    [IO.File]::WriteAllText((Join-Path $p 'goldbank\ledger.json'), '{ broken', $Utf8)
    Check 'a damaged ledger stops everything' ((Fails { Invoke-Payout $p $open $no }) -eq 'LEDGER_DAMAGED')
} finally {
    [Threading.Thread]::CurrentThread.CurrentCulture = $before
    Remove-Item -LiteralPath $root -Recurse -Force
}
if ($script:bad) { "$($script:bad) failed"; exit 1 } else { 'all passed' }
