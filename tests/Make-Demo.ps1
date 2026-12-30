# Builds a made-up profile for trying the window and for the pictures in docs.
param([Parameter(Mandatory)][string]$Root)
$p = Join-Path $Root '1000'
foreach ($d in 'player', 'log', 'goldbank') { [void](New-Item -ItemType Directory -Force (Join-Path $p $d)) }
$u = New-Object Text.UTF8Encoding($false)
[IO.File]::WriteAllText((Join-Path $p 'player\owned.toml'), "start = 1`nclasses = [`"dozer`"]`ncredits = 18250.00`n", $u)
$l = foreach ($r in @('Nugget 30', '4.0000', '38.20'), @('Nugget 30', '3.1500', '41.75'), @('Klondike 125', '20.0000', '164.00'), @('Klondike 125', '12.4000', '131.50'), @('Bonanza 450', '61.8000', '447.30')) { "mod goldwaesche: print: GOLDBANK|2|$($r[0])|$($r[1])|$($r[2])" }
$l += 1..50 | ForEach-Object { "mod goldwaesche: print: GOLDBANK|3|Bonanza 450|60|$_" }
[IO.File]::WriteAllLines((Join-Path $p 'log\run.20270101-200000.1.log'), [string[]]$l, $u)
# a book that is a few days old, some hours of the game's machines and of other mods
[IO.File]::WriteAllText((Join-Path $p 'goldbank\ledger.json'), '{"version":2,"price":1000,"payouts":4,"totalOz":211.4,"since":"2026-12-27","plants":{"Nugget 30":{"oz":31.4,"m3":342,"known":31.4,"money":31400,"seconds":41800},"Klondike 125":{"oz":80,"m3":689,"known":80,"money":80000,"seconds":19800},"Bonanza 450":{"oz":100,"m3":702,"known":100,"money":100000,"seconds":5600}},"runs":{},"base":{"dozer":1.1,"truck":0.4,"liebherr_r956":2.0,"dirtbike":0.9},"rates":{},"paid":[]}', $u)
$b = foreach ($m in @('dozer', 5.32, 3328), @('large_loader', 3.18, 2140), @('liebherr_r956', 6.71, 5120), @('komatsu_pc7000', 1.24, 6480), @('volvo_l350h', 2.06, 1890), @('truck', 3.5, 640), @('bohrschlepper_s3', 0.85, 0), @('brecher_s3', 1.4, 0), @('dirtbike', 0.9, 0)) { "[$($m[0])]`nhours = $($m[1].ToString([Globalization.CultureInfo]::InvariantCulture))`ntonnes = $($m[2])`nrecoveries = 0`n" }
[IO.File]::WriteAllText((Join-Path $p 'player\logbook.toml'), ($b -join "`n"), $u)
