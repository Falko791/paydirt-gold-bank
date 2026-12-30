# Gold Bank, the window. Everything that reads or writes files is in Core.ps1.
param(
    [string]$Root = (Join-Path $env:APPDATA 'Dirt Town'),   # where the game keeps its player profiles
    [ValidateSet('', 'en', 'de')][string]$Lang = '',
    [string]$Picture = '',                                  # write a picture of the window to this file and quit
    [switch]$PayFirst,                                      # with -Picture: pay before the picture is taken
    [switch]$ShowBook,                                      # with -Picture: the operations book
    [double]$At = 0                                         # with -Picture: the wash-up scene at this second
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Core.ps1')
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

if (-not $Lang) { $Lang = $(if ((Get-UICulture).TwoLetterISOLanguageName -eq 'de') { 'de' } else { 'en' }) }
$T = @{
    en = @{ sub = 'For the Paydirt mod'; account = 'Your account'; price = 'Price per ounce'; cash = 'Cash in {0}'; none = 'No gold to cash in'
        docket = 'Gold docket'; no = 'No. {0}'; total = 'Total'; oz = '{0} oz'; paid = 'PAID'
        empty = "Nothing waiting.`n`nWash gravel in Dirt Town, stop the plant and rinse the mat. Every rinse writes a receipt, and it shows up here."
        ready = 'Dirt Town is closed. Ready to pay out.'; running = 'Dirt Town is running. Close the game, then cash in.'; done = '{0} added to your account. A backup of the old file was kept.'
        noprofile = 'No Dirt Town profile found. Start the game once, then open the Gold Bank again.'
        ACCOUNT_FORMAT = 'The account file looks different from what I know. Nothing was changed. A newer Gold Bank may be needed.'
        LEDGER_DAMAGED = 'The ledger (goldbank\ledger.json) cannot be read. Nothing was changed, so nothing is paid twice.'
        gold = 'You washed out'; paydirt = 'Paydirt since the last wash-up'; average = 'Average per 100 m3'; added = 'Added to your account'
        nom3 = 'These receipts do not say how much paydirt was washed. New ones do.'; step1 = 'Rinse the mats'; step2 = 'Shake out the sand'; step3 = 'Fill the jar'; skip = 'Click to skip'; next = 'Click to go on'; per = '{0} oz per 100 m3'
        book = 'Operations book'; back = 'Back'; mined = 'Mined in total'; from = 'from {0} m3, {1} oz per 100 m3'; income = 'Gold sold and waiting'; cost = 'Running costs'; profit = 'Profit'
        note = 'Since {0}. Costs come off your gold when you cash in, never off your account. Now due: {1}.'; costs = 'Running costs'; left = '{0} of costs wait for the next gold.'; split = '{0} ({1} gold less {2} costs)'; hname = 'Plant or machine'; hhours = 'Hours'; hrate = 'Per hour'; hcost = 'Cost'
        allhours = '{0} h total'; moved = '{0} t'; cheaper = '{0}: lower hourly rate'; dearer = '{0}: higher hourly rate'; nomachines = 'Nothing has run yet.'
        other = 'That did not work, nothing was changed: {0}'; close = 'Close'; min = 'Minimize'; less = 'Lower price'; more = 'Higher price' }
    de = @{ sub = "F$([char]0xFC)r den Paydirt-Mod"; account = 'Dein Konto'; price = 'Preis je Unze'; cash = '{0} auszahlen'; none = 'Kein Gold zum Auszahlen'
        docket = 'Goldzettel'; no = 'Nr. {0}'; total = 'Summe'; oz = '{0} oz'; paid = 'BEZAHLT'
        empty = "Nichts offen.`n`nWasche Kies in Dirt Town, stopp die Anlage und sp$([char]0xFC)l die Matte. Jeder Sp$([char]0xFC)lgang schreibt eine Quittung, und die erscheint hier."
        ready = 'Dirt Town ist zu. Bereit zum Auszahlen.'; running = "Dirt Town l$([char]0xE4)uft. Erst das Spiel schlie$([char]0xDF)en, dann auszahlen."; done = '{0} sind auf deinem Konto. Die alte Datei liegt als Sicherung bereit.'
        noprofile = "Kein Dirt-Town-Profil gefunden. Starte das Spiel einmal und $([char]0xF6)ffne die Gold Bank dann neu."
        ACCOUNT_FORMAT = "Die Kontodatei sieht anders aus als erwartet. Nichts wurde ge$([char]0xE4)ndert. Vielleicht braucht es eine neuere Gold Bank."
        LEDGER_DAMAGED = "Das Kassenbuch (goldbank\ledger.json) ist nicht lesbar. Nichts wurde ge$([char]0xE4)ndert, damit nichts doppelt gezahlt wird."
        gold = 'Ausgewaschen'; paydirt = 'Paydirt seit letzter Waschung'; average = 'Schnitt je 100 m3'; added = 'Auf dein Konto gebucht'
        nom3 = "Auf diesen Quittungen steht noch keine Menge. Auf neuen schon."; step1 = "Matten sp$([char]0xFC)len"; step2 = 'Sand abtrennen'; step3 = "Glas f$([char]0xFC)llen"; skip = "Klick: $([char]0xDC)berspringen"; next = 'Klick: weiter'; per = '{0} oz je 100 m3'
        book = 'Betriebsbuch'; back = "Zur$([char]0xFC)ck"; mined = "Insgesamt gef$([char]0xF6)rdert"; from = 'aus {0} m3, {1} oz je 100 m3'; income = 'Goldwert'; cost = 'Betriebskosten'; profit = 'Gewinn'
        note = "Seit {0}. Die Kosten gehen beim Auszahlen vom Gold ab, nie vom Konto. Jetzt offen: {1}."; costs = 'Maschinenkosten'; left = "{0} Kosten warten auf das n$([char]0xE4)chste Gold."; split = '{0} ({1} Gold minus {2} Kosten)'; hname = 'Anlage oder Maschine'; hhours = 'Stunden'; hrate = 'Je Stunde'; hcost = 'Kosten'
        allhours = '{0} h gesamt'; moved = '{0} t'; cheaper = '{0}: Stundensatz senken'; dearer = "{0}: Stundensatz erh$([char]0xF6)hen"; nomachines = 'Noch nichts gelaufen.'
        other = "Das hat nicht geklappt, nichts wurde ge$([char]0xE4)ndert: {0}"; close = "Schlie$([char]0xDF)en"; min = 'Minimieren'; less = 'Preis senken'; more = "Preis erh$([char]0xF6)hen" }
}[$Lang]
foreach ($k in @($T.Keys)) { $T[$k] = $T[$k].Replace('m3', "m$([char]0xB3)") }
$Cult = [Globalization.CultureInfo]::GetCultureInfo($(if ($Lang -eq 'de') { 'de-DE' } else { 'en-US' }))
function Money([decimal]$v) {
    $n = [Math]::Abs($v).ToString('N0', $Cult)
    $(if ($v -lt 0) { [string][char]0x2212 } else { '' }) + $(if ($Lang -eq 'de') { "$n$([char]0xA0)`$" } else { "`$$n" })
}

$w = [Windows.Markup.XamlReader]::Load((New-Object Xml.XmlNodeReader ([xml][IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Window.xaml')))))
$ui = @{}
foreach ($n in 'Stage', 'Title', 'Sub', 'Bars', 'LAccount', 'Account', 'LPrice', 'Less', 'Price', 'More', 'Cash', 'Status', 'Desk', 'SceneAt', 'Turn', 'Book', 'LMined', 'Mined', 'MinedFrom', 'Income', 'LIncome', 'Cost', 'LCost', 'LProfit', 'Profit', 'Note', 'HName', 'HHours', 'HRate', 'HCost', 'BookScroll', 'BookRows', 'PaperShade', 'Paper', 'No', 'Docket', 'LTotal', 'Total', 'Rows', 'Empty', 'Stamp', 'StampText', 'Min', 'Close') { $ui[$n] = $w.FindName($n) }
$conv = New-Object Windows.Media.BrushConverter
function Brush($hex) { $conv.ConvertFromString($hex) }
function Shape($canvas, $data, $fill, $x, $y, $stroke = $null, $width = 0) {
    $s = New-Object Windows.Shapes.Path
    $s.Data = $(if ($data -is [string]) { [Windows.Media.Geometry]::Parse($data) } else { $data })
    if ($fill) { $s.Fill = Brush $fill }
    if ($stroke) { $s.Stroke = Brush $stroke; $s.StrokeThickness = $width; $s.StrokeLineJoin = 'Round' }
    [Windows.Controls.Canvas]::SetLeft($s, $x); [Windows.Controls.Canvas]::SetTop($s, $y)
    [void]$canvas.Children.Add($s)
}

# The lettering: letters turned into outlines, slanted, with a slightly ragged edge like cut and printed card.
function Get-Lettering([string]$text, [double]$size) {
    $face = New-Object Windows.Media.Typeface((New-Object Windows.Media.FontFamily('Bahnschrift, Segoe UI')), 'Normal', 'Bold', 'Normal')
    $ft = New-Object Windows.Media.FormattedText($text, $Inv, 'LeftToRight', $face, $size, [Windows.Media.Brushes]::Black)
    $flat = $ft.BuildGeometry((New-Object Windows.Point(0, 0))).GetFlattenedPathGeometry(0.6, 'Absolute')
    $rnd = New-Object Random(7)
    $out = New-Object Windows.Media.StreamGeometry; $out.FillRule = 'Nonzero'
    $c = $out.Open()
    foreach ($fig in $flat.Figures) {
        $pts = New-Object 'Collections.Generic.List[Windows.Point]'
        $pts.Add($fig.StartPoint)
        foreach ($seg in $fig.Segments) { if ($seg -is [Windows.Media.PolyLineSegment]) { foreach ($q in $seg.Points) { $pts.Add($q) } } else { $pts.Add($seg.Point) } }
        $rag = New-Object 'Collections.Generic.List[Windows.Point]'
        for ($i = 0; $i -lt $pts.Count; $i++) {
            $a = $pts[$i]; $b = $pts[($i + 1) % $pts.Count]
            $len = [Math]::Sqrt(($b.X - $a.X) * ($b.X - $a.X) + ($b.Y - $a.Y) * ($b.Y - $a.Y))
            $steps = [Math]::Max(1, [int]($len / 5))
            for ($k = 0; $k -lt $steps; $k++) {
                $f = $k / $steps
                $x = $a.X + ($b.X - $a.X) * $f + ($rnd.NextDouble() - 0.5) * 1.1; $y = $a.Y + ($b.Y - $a.Y) * $f + ($rnd.NextDouble() - 0.5) * 1.1
                $rag.Add((New-Object Windows.Point(($x + ($size - $y) * 0.14), $y)))
            }
        }
        $c.BeginFigure($rag[0], $true, $true); $c.PolyLineTo($rag, $true, $true)
    }
    $c.Close(); $out
}
$letters = Get-Lettering 'GOLD BANK' 86
$ui.Title.RenderTransform = New-Object Windows.Media.RotateTransform(-3.4)
Shape $ui.Title $letters '#2B1A10' 57 68 '#2B1A10' 11
Shape $ui.Title $letters '#2B1A10' 53 60 '#2B1A10' 11
Shape $ui.Title $letters '#F4E6CC' 53 60

# The paper: straight on top, torn along the bottom.
$d = 'M 0,3 L 378,0 L 380,486'
for ($x = 366; $x -ge 0; $x -= 14) { $d += " L $x,$(if ((($x - 2) / 14) % 2) { 474 } else { 488 })" }
$paper = [Windows.Media.Geometry]::Parse($d + ' Z'); $ui.Paper.Data = $paper; $ui.PaperShade.Data = $paper

# The pile: one bar for every ten ounces waiting, up to fifteen.
function Show-Bars([double]$oz) {
    $ui.Bars.Children.Clear()
    $n = [int][Math]::Min(15, [Math]::Ceiling($oz / 10))
    $rows = @(@(0, 5), @(1, 4), @(2, 3), @(3, 2), @(4, 1)); $i = 0
    foreach ($row in $rows) {
        for ($k = 0; $k -lt $row[1]; $k++) {
            $on = $i -lt $n
            if (-not $on -and $row[0] -gt 0) { return }
            $x = $k * 82 + $row[0] * 41; $y = 108 - $row[0] * 27
            if ($on) {
                Shape $ui.Bars 'M 10,0 L 70,0 L 78,26 L 2,26 Z' '#E0A414' $x $y '#120A05' 4
                Shape $ui.Bars 'M 14,4 L 66,4 L 68,10 L 12,10 Z' '#FFE07A' $x $y
            } else { Shape $ui.Bars 'M 10,0 L 70,0 L 78,26 L 2,26 Z' $null $x $y '#4A3120' 3 }
            $i++
        }
    }
}

function Show-Rows($receipts, $price, [decimal]$costs) {
    $ui.Rows.Children.Clear()
    foreach ($g in ($receipts | Group-Object Plant | Sort-Object { ($_.Group | Measure-Object Oz -Sum).Sum } -Descending | Select-Object -First 5)) {
        $oz = ($g.Group | Measure-Object Oz -Sum).Sum; $sum = [decimal]0; foreach ($r in $g.Group) { $sum += Get-Worth $r $price }
        $dp = New-Object Windows.Controls.DockPanel; $dp.Margin = '0,5,0,7'
        $v = New-Object Windows.Controls.TextBlock; $v.Text = Money $sum; $v.FontSize = 22; $v.FontWeight = 'Bold'; $v.Foreground = Brush '#2B1A10'; $v.VerticalAlignment = 'Top'
        [Windows.Controls.DockPanel]::SetDock($v, 'Right'); [void]$dp.Children.Add($v)
        $s = New-Object Windows.Controls.StackPanel
        $a = New-Object Windows.Controls.TextBlock; $a.Text = $g.Name; $a.FontSize = 20; $a.Foreground = Brush '#2B1A10'; $a.TextTrimming = 'CharacterEllipsis'
        $b = New-Object Windows.Controls.TextBlock; $b.FontSize = 16; $b.Foreground = Brush '#6B4C33'
        $b.Text = ($T.oz -f $oz.ToString('0.00', $Cult)) + $(if ($g.Count -gt 1) { "  ($($g.Count) $([char]0xD7))" } else { '' })
        $y = Get-Yield $g.Group
        if ($null -ne $y.Per100) { $b.Text = "$($b.Text)`n$($y.M3.ToString('N0', $Cult)) m$([char]0xB3), $($T.per -f $y.Per100.ToString('0.0', $Cult))" }
        [void]$s.Children.Add($a); [void]$s.Children.Add($b); [void]$dp.Children.Add($s); [void]$ui.Rows.Children.Add($dp)
    }
    if ($costs -gt 0) {
        $line = New-Object Windows.Shapes.Rectangle; $line.Height = 1; $line.Fill = Brush '#B99A74'; $line.Margin = '0,2,0,4'; [void]$ui.Rows.Children.Add($line)
        $dp = New-Object Windows.Controls.DockPanel
        $v = New-Object Windows.Controls.TextBlock; $v.Text = Money (-$costs); $v.FontSize = 22; $v.FontWeight = 'Bold'; $v.Foreground = Brush '#B3331E'; [Windows.Controls.DockPanel]::SetDock($v, 'Right'); [void]$dp.Children.Add($v)
        $a = New-Object Windows.Controls.TextBlock; $a.Text = $T.costs; $a.FontSize = 20; $a.Foreground = Brush '#2B1A10'; [void]$dp.Children.Add($a); [void]$ui.Rows.Children.Add($dp)
    }
}

$state = @{ Profile = $null; Open = @(); Price = $DefaultPrice; Last = $null; LastRows = @(); LastPrice = 0; Book = $false; BookLook = '-' }
function Say([string]$text, [string]$color = '#F4E6CC') { $ui.Status.Text = $text; $ui.Status.Foreground = Brush $color }
function Explain($err) { $k = $err.Exception.Message; if ($k -eq 'GAME_RUNNING') { $T.running } elseif ($k -ceq 'ACCOUNT_FORMAT' -or $k -ceq 'LEDGER_DAMAGED') { $T[$k] } else { $T.other -f $k } }

# ---------------------------------------------------------------- the operations book
function Add-Text($grid, [int]$column, [string]$text, [double]$size, [string]$color, [string]$align = 'Left', [bool]$bold = $false) {
    $b = New-Object Windows.Controls.TextBlock
    $b.Text = $text; $b.FontSize = $size; $b.Foreground = Brush $color; $b.TextAlignment = $align; $b.VerticalAlignment = 'Center'; $b.TextTrimming = 'CharacterEllipsis'
    if ($bold) { $b.FontWeight = 'Bold' }
    [Windows.Controls.Grid]::SetColumn($b, $column); [void]$grid.Children.Add($b); $b
}
function Add-RateButton($panel, $row, [string]$sign, [int]$way) {
    $b = New-Object Windows.Controls.Button
    $b.Style = $w.FindResource('Small'); $b.Width = 25; $b.Height = 25; $b.FontSize = 16; $b.Content = $sign; $b.Tag = @($row.Id, $row.Rate, $way)
    [Windows.Automation.AutomationProperties]::SetName($b, ($(if ($way -lt 0) { $T.cheaper } else { $T.dearer }) -f $row.Name))
    $b.Add_Click({ Set-Rate $this.Tag[0] $this.Tag[1] $this.Tag[2] })
    [void]$panel.Children.Add($b)
}
function Show-Book($ledger) {
    $book = Get-Book $state.Profile $ledger $state.Open
    $look = ($book.Rows | ForEach-Object { "$($_.Id) $($_.Hours) $($_.Rate) $($_.Oz)" }) -join ';'
    $ui.Mined.Text = $T.oz -f $book.Oz.ToString('N2', $Cult)
    $ui.Mined.FontSize = $(if ($ui.Mined.Text.Length -gt 11) { 38 } else { 50 })
    $ui.MinedFrom.Text = $(if ($null -ne $book.Per100) { $T.from -f $book.M3.ToString('N0', $Cult), $book.Per100.ToString('N1', $Cult) } else { '' })
    $ui.Income.Text = Money $book.Income; $ui.Cost.Text = Money (-$book.Cost); $ui.Profit.Text = Money $book.Profit
    $ui.Profit.Foreground = Brush $(if ($book.Profit -lt 0) { '#F08A5D' } else { '#F4E6CC' })
    $ui.Note.Text = $T.note -f $(try { [DateTime]::ParseExact($book.Since, 'yyyy-MM-dd', $Inv).ToString('d', $Cult) } catch { $book.Since }), (Money $book.Due)
    if ($look -eq $state.BookLook) { return }
    $state.BookLook = $look
    $ui.BookRows.Children.Clear()
    if ($book.Rows.Count -eq 0) { $e = New-Object Windows.Controls.TextBlock; $e.Text = $T.nomachines; $e.FontSize = 18; $e.Foreground = Brush '#6B4C33'; $e.Margin = '0,10,0,0'; [void]$ui.BookRows.Children.Add($e) }
    foreach ($row in $book.Rows) {
        $ran = $row.Hours -gt 0
        $ink = $(if ($ran) { '#2B1A10' } else { '#7A5F47' })
        $g = New-Object Windows.Controls.Grid; $g.Margin = '0,5,0,5'
        foreach ($width in 0, 82, 138, 92) { $c = New-Object Windows.Controls.ColumnDefinition; if ($width) { $c.Width = New-Object Windows.GridLength($width) }; [void]$g.ColumnDefinitions.Add($c) }
        $s = New-Object Windows.Controls.StackPanel; [void]$g.Children.Add($s)
        $a = New-Object Windows.Controls.TextBlock; $a.Text = $row.Name; $a.FontSize = 17; $a.Foreground = Brush $ink; $a.TextTrimming = 'CharacterEllipsis'; if ($row.Plant) { $a.FontWeight = 'Bold' }
        $more = $(if ($row.Plant) { $T.oz -f $row.Oz.ToString('N2', $Cult) } else {
            @($(if ($row.AllHours - $row.Hours -gt 0.005) { $T.allhours -f $row.AllHours.ToString('N1', $Cult) }), $(if ($row.Tonnes -ge 1) { $T.moved -f $row.Tonnes.ToString('N0', $Cult) }) | Where-Object { $_ }) -join ', ' })
        [void]$s.Children.Add($a)
        if ($more) { $b = New-Object Windows.Controls.TextBlock; $b.Text = $more; $b.FontSize = 14; $b.Foreground = Brush '#6B4C33'; [void]$s.Children.Add($b) }
        [void](Add-Text $g 1 $row.Hours.ToString('N2', $Cult) 17 $ink 'Right')
        $q = New-Object Windows.Controls.StackPanel; $q.Orientation = 'Horizontal'; $q.HorizontalAlignment = 'Right'; $q.VerticalAlignment = 'Center'; [Windows.Controls.Grid]::SetColumn($q, 2); [void]$g.Children.Add($q)
        Add-RateButton $q $row ([string][char]0x2212) -1
        $m = New-Object Windows.Controls.TextBlock; $m.Text = Money $row.Rate; $m.Width = 70; $m.FontSize = 16; $m.TextAlignment = 'Center'; $m.VerticalAlignment = 'Center'; $m.Foreground = Brush $ink; [void]$q.Children.Add($m)
        Add-RateButton $q $row '+' 1
        [void](Add-Text $g 3 (Money $row.Cost) 17 $ink 'Right' $ran)
        [void]$ui.BookRows.Children.Add($g)
        $line = New-Object Windows.Shapes.Rectangle; $line.Height = 1; $line.Fill = Brush '#D9C39B'; [void]$ui.BookRows.Children.Add($line)
    }
}
function Set-Rate([string]$id, [int]$rate, [int]$way) {
    $step = $(if ($rate -lt 100 -or ($rate -eq 100 -and $way -lt 0)) { 10 } elseif ($rate -lt 1000 -or ($rate -eq 1000 -and $way -lt 0)) { 50 } else { 250 })
    try {
        $l = Read-Ledger $state.Profile
        $l.Rates[$id] = [int][Math]::Min($MaxRate, [Math]::Max(0, $rate + $way * $step)); Save-Ledger $l; Update-Window
    } catch { Say (Explain $_) '#F08A5D' }
}
function Switch-Page([bool]$open) {
    $state.Book = $open
    $ui.Book.Visibility = $(if ($open) { 'Visible' } else { 'Collapsed' }); $ui.Desk.Visibility = $(if ($open) { 'Collapsed' } else { 'Visible' })
    $ui.Turn.Content = $(if ($open) { $T.back } else { $T.book })
}

function Update-Window {
    try {
        $state.Profile = @(Get-GoldProfiles $Root)[0]
        if (-not $state.Profile) {
            $ui.Account.Text = [string][char]0x2013; $ui.Price.Text = Money $state.Price; $ui.Total.Text = Money 0; $ui.No.Text = ''
            $ui.Turn.Visibility = 'Hidden'; $ui.Empty.Text = $T.noprofile; $ui.Cash.Content = $T.none; $ui.Cash.IsEnabled = $false; Show-Bars 0; Say ''; return
        }
        $ledger = Read-Ledger $state.Profile
        $state.Price = $ledger.Price
        $state.Open = @(Get-Open $state.Profile $ledger)
        $credits = (Read-Account $state.Profile).Credits
        $running = Test-GameRunning
        if ((Update-Book $state.Profile $ledger) -and -not $running) { Save-Ledger $ledger }
        $ui.Turn.Visibility = $(if ($ui.SceneAt.Visibility -eq 'Visible') { 'Hidden' } else { 'Visible' })
        Show-Book $ledger
        $oz = 0.0; $sum = [decimal]0; foreach ($r in $state.Open) { $oz += $r.Oz; $sum += Get-Worth $r $state.Price }
        $deal = Get-Settlement $sum (Get-Book $state.Profile $ledger $state.Open).Due
        $ui.Account.Text = Money $credits
        $ui.Account.Foreground = Brush $(if ($credits -lt 0) { '#F08A5D' } else { '#F4E6CC' })
        $ui.Account.FontSize = $(if ($ui.Account.Text.Length -gt 10) { 32 } else { 42 })
        $ui.Price.Text = Money $state.Price
        $has = $state.Open.Count -gt 0
        if ($has) { $state.Last = $null }
        $done = $state.Last
        $ui.Stamp.Visibility = $(if ($done) { 'Visible' } else { 'Collapsed' })
        if ($done) { Show-Rows $state.LastRows $state.LastPrice $done.Costs; $ui.Total.Text = Money $done.Sum; $ui.No.Text = $T.no -f $done.Number }
        else { Show-Rows $state.Open $state.Price $deal.Taken; $ui.Total.Text = Money $deal.Net; $ui.No.Text = $T.no -f ($ledger.Payouts + 1) }
        $ui.Empty.Text = $(if ($has -or $done) { '' } else { $T.empty })
        Show-Bars $oz
        $ui.Cash.Content = $(if ($has) { $T.cash -f (Money $deal.Net) } else { $T.none })
        $ui.Cash.IsEnabled = $has -and -not $running
        if ($running) { Say $T.running '#F5C31C' } elseif ($done) { Say $(if ($done.Left -gt 0) { $T.left -f (Money $done.Left) } else { $T.done -f (Money $done.Sum) }) } elseif ($has) { Say $T.ready } else { Say '' }
    } catch { $ui.Cash.IsEnabled = $false; Say (Explain $_) '#F08A5D' }
}

# The wash-up scene. The money is booked before it starts, so closing the window half way loses nothing.
# Without it (PowerShell may not compile here) the docket is simply stamped.
$scene = $null; $clock = New-Object Diagnostics.Stopwatch
function New-Scene {
    if ($script:scene) { return }
    try {
        if (-not ('GoldScene' -as [type])) {
            Add-Type -Language CSharp -ReferencedAssemblies PresentationFramework, PresentationCore, WindowsBase, System.Xaml -TypeDefinition ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Scene.cs')))
        }
        $script:scene = New-Object GoldScene (Join-Path $PSScriptRoot 'art')
        $scene.Width = 1000; $scene.Height = 680; $scene.Culture = $Cult
        $scene.TextOz = $T.gold; $scene.TextM3 = $T.paydirt; $scene.TextPer100 = $T.average; $scene.TextMoney = $T.added; $scene.TextNoM3 = $T.nom3
        $scene.Text1 = $T.step1; $scene.Text2 = $T.step2; $scene.Text3 = $T.step3
        $scene.Cursor = [Windows.Input.Cursors]::Hand
        $scene.Add_MouseLeftButtonDown({ Step-Scene; $_.Handled = $true })
        $scene.Add_Finished({ $scene.Hint = $T.next })
        [void]$ui.SceneAt.Children.Add($scene)
    } catch { $script:scene = $null; if ($Picture) { throw } }
}
$onFrame = [EventHandler] { $s = $clock.Elapsed.TotalSeconds; $clock.Restart(); $scene.Advance($s) }
function Show-Scene($done, $receipts) {
    $y = Get-Yield $receipts
    $scene.Oz = $y.Oz; $scene.M3 = $y.M3; $scene.Per100 = $(if ($null -ne $y.Per100) { $y.Per100 } else { -1 })
    $scene.Money = $(if ($done.Costs -gt 0) { $T.split -f (Money $done.Sum), (Money $done.Gold), (Money $done.Costs) } else { Money $done.Sum }); $scene.Hint = $T.skip
    $ui.Desk.Visibility = 'Collapsed'; $ui.Turn.Visibility = 'Hidden'; $ui.SceneAt.Visibility = 'Visible'
    $scene.Restart()
    if ($Picture) { return }
    if ([Windows.SystemParameters]::ClientAreaAnimation) { $clock.Restart(); [Windows.Media.CompositionTarget]::add_Rendering($onFrame) } else { $scene.SkipToResult() }
}
function Step-Scene {
    if (-not $scene.AtResult) { $scene.SkipToResult(); return }
    [Windows.Media.CompositionTarget]::remove_Rendering($onFrame)
    $ui.SceneAt.Visibility = 'Collapsed'; $ui.Desk.Visibility = 'Visible'; $ui.Turn.Visibility = 'Visible'
    Show-Stamp
}
function Show-Stamp {
    if ($Picture -or -not [Windows.SystemParameters]::ClientAreaAnimation) { return }
    $a = New-Object Windows.Media.Animation.DoubleAnimation(1.9, 1.0, (New-Object Windows.Duration([TimeSpan]::FromMilliseconds(170))))
    $scale = $ui.Stamp.RenderTransform.Children[0]
    $scale.BeginAnimation([Windows.Media.ScaleTransform]::ScaleXProperty, $a); $scale.BeginAnimation([Windows.Media.ScaleTransform]::ScaleYProperty, $a)
}

function Start-Payout {
    try {
        $rows = $state.Open; $price = $state.Price
        $state.Last = Invoke-Payout $state.Profile $rows
        $state.LastRows = $rows; $state.LastPrice = $price
        Update-Window
        New-Scene
        if ($scene -and (-not $Picture -or $At -gt 0)) { Show-Scene $state.Last $rows } else { Show-Stamp }
    } catch { if ($Picture) { throw }; $e = Explain $_; Update-Window; Say $e '#F08A5D' }
}
function Set-Price([int]$step) {
    if (-not $state.Profile) { return }
    try {
        $l = Read-Ledger $state.Profile
        $l.Price = [Math]::Min($MaxPrice, [Math]::Max($MinPrice, $l.Price + $step)); Save-Ledger $l; Update-Window
    } catch { Say (Explain $_) '#F08A5D' }
}

$ui.Sub.Text = $T.sub; $ui.LAccount.Text = $T.account; $ui.LPrice.Text = $T.price; $ui.Docket.Text = $T.docket; $ui.LTotal.Text = $T.total; $ui.StampText.Text = $T.paid
$ui.LMined.Text = $T.mined; $ui.LIncome.Text = $T.income; $ui.LCost.Text = $T.cost; $ui.LProfit.Text = $T.profit; $ui.HName.Text = $T.hname; $ui.HHours.Text = $T.hhours; $ui.HRate.Text = $T.hrate; $ui.HCost.Text = $T.hcost; $ui.Turn.Content = $T.book
foreach ($p in @('Close', 'close'), @('Min', 'min'), @('Less', 'less'), @('More', 'more')) {
    $ui[$p[0]].ToolTip = $T[$p[1]]; [Windows.Automation.AutomationProperties]::SetName($ui[$p[0]], $T[$p[1]]) }
$ui.Cash.Add_Click({ Start-Payout })
$ui.Turn.Add_Click({ Switch-Page (-not $state.Book) })
$ui.Less.Add_Click({ Set-Price -50 }); $ui.More.Add_Click({ Set-Price 50 })
$ui.Close.Add_Click({ $w.Close() }); $ui.Min.Add_Click({ $w.WindowState = 'Minimized' })
$w.Add_MouseLeftButtonDown({ try { $w.DragMove() } catch {} })
$w.Add_PreviewKeyDown({
    if ($ui.SceneAt.Visibility -eq 'Visible') { if (-not $_.IsRepeat -and $_.Key -in 'Escape', 'Return', 'Space') { Step-Scene; $_.Handled = $true } }
    elseif ($_.Key -eq 'Escape') { if ($state.Book) { Switch-Page $false } else { $w.Close() } }
})
Update-Window

if ($Picture) {
    if ($PayFirst) { Start-Payout }
    if ($ShowBook) { Switch-Page $true }
    $w.ShowInTaskbar = $false; $w.Left = -4000; $w.WindowStartupLocation = 'Manual'; $w.Show(); $w.UpdateLayout()
    if ($At -gt 0) { for ($i = 0; $i -lt $At * 60; $i++) { $scene.Advance(1 / 60) } }
    $w.Dispatcher.Invoke([action] {}, 'ApplicationIdle')
    $bmp = New-Object Windows.Media.Imaging.RenderTargetBitmap(1500, 1020, 144, 144, 'Pbgra32')
    $bmp.Render($ui.Stage)
    $png = New-Object Windows.Media.Imaging.PngBitmapEncoder; $png.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bmp))
    $f = [IO.File]::Create($Picture); $png.Save($f); $f.Close(); $w.Close(); return
}
$timer = New-Object Windows.Threading.DispatcherTimer; $timer.Interval = [TimeSpan]::FromSeconds(3); $timer.Add_Tick({ Update-Window }); $timer.Start()
$w.Add_ContentRendered({ [void]$w.Dispatcher.BeginInvoke([Windows.Threading.DispatcherPriority]::ApplicationIdle, [action] { New-Scene }) })     # compile ahead, once the window stands
# There is no console to read an error from, so a crash says what happened.
try { [void]$w.ShowDialog() } catch { [Windows.Media.CompositionTarget]::remove_Rendering($onFrame); [void][Windows.MessageBox]::Show($_.Exception.Message, 'Gold Bank') }
$timer.Stop()
[Windows.Media.CompositionTarget]::remove_Rendering($onFrame)
