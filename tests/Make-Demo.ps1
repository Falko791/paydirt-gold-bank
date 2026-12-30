# Builds a made-up profile for trying the window and for the pictures in docs.
param([Parameter(Mandatory)][string]$Root)
$p = Join-Path $Root '1000'
foreach ($d in 'player', 'log') { [void](New-Item -ItemType Directory -Force (Join-Path $p $d)) }
$u = New-Object Text.UTF8Encoding($false)
[IO.File]::WriteAllText((Join-Path $p 'player\owned.toml'), "start = 1`nclasses = [`"dozer`"]`ncredits = 18250.00`n", $u)
$l = foreach ($r in @('Nugget 30', '4.0000', '38.20'), @('Nugget 30', '3.1500', '41.75'), @('Klondike 125', '20.0000', '164.00'), @('Klondike 125', '12.4000', '131.50'), @('Bonanza 450', '61.8000', '447.30')) { "mod goldwaesche: print: GOLDBANK|2|$($r[0])|$($r[1])|$($r[2])" }
[IO.File]::WriteAllLines((Join-Path $p 'log\run.20270101-200000.1.log'), [string[]]$l, $u)
