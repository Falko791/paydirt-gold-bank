# Gold Bank, the window. Everything that reads or writes files is in Core.ps1.
param(
    [string]$Root = (Join-Path $env:APPDATA 'Dirt Town'),   # where the game keeps its player profiles
    [ValidateSet('', 'en', 'de')][string]$Lang = '',
    [string]$Picture = '',                                  # write a picture of the window to this file and quit
    [switch]$PayFirst,                                      # with -Picture: pay before the picture is taken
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
foreach ($n in 'Stage', 'Title', 'Sub', 'Bars', 'LAccount', 'Account', 'LPrice', 'Less', 'Price', 'More', 'Cash', 'Status', 'Desk', 'SceneAt', 'PaperShade', 'Paper', 'No', 'Docket', 'LTotal', 'Total', 'Rows', 'Empty', 'Stamp', 'StampText', 'Min', 'Close') { $ui[$n] = $w.FindName($n) }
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

function Show-Rows($receipts, $price) {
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
}

$state = @{ Profile = $null; Open = @(); Price = $DefaultPrice; Last = $null; LastRows = @(); LastPrice = 0; Hold = $false }
function Say([string]$text, [string]$color = '#F4E6CC') { $ui.Status.Text = $text; $ui.Status.Foreground = Brush $color }
function Explain($err) { $k = $err.Exception.Message; if ($k -eq 'GAME_RUNNING') { $T.running } elseif ($k -ceq 'ACCOUNT_FORMAT' -or $k -ceq 'LEDGER_DAMAGED') { $T[$k] } else { $T.other -f $k } }

function Update-Window {
    try {
        $state.Profile = @(Get-GoldProfiles $Root)[0]
        if (-not $state.Profile) {
            $ui.Account.Text = [string][char]0x2013; $ui.Price.Text = Money $state.Price; $ui.Total.Text = Money 0; $ui.No.Text = ''
            $ui.Empty.Text = $T.noprofile; $ui.Cash.Content = $T.none; $ui.Cash.IsEnabled = $false; Show-Bars 0; Say ''; return
        }
        $ledger = Read-Ledger $state.Profile
        $state.Price = $ledger.Price
        $state.Open = @(Get-Open $state.Profile $ledger)
        $credits = (Read-Account $state.Profile).Credits
        $running = Test-GameRunning
        $oz = 0.0; $sum = [decimal]0; foreach ($r in $state.Open) { $oz += $r.Oz; $sum += Get-Worth $r $state.Price }
        $ui.Account.Text = Money $credits
        $ui.Account.Foreground = Brush $(if ($credits -lt 0) { '#F08A5D' } else { '#F4E6CC' })
        $ui.Account.FontSize = $(if ($ui.Account.Text.Length -gt 10) { 32 } else { 42 })
        $ui.Price.Text = Money $state.Price
        $has = $state.Open.Count -gt 0
        if ($has) { $state.Last = $null }
        $done = $state.Last
        $ui.Stamp.Visibility = $(if ($done) { 'Visible' } else { 'Collapsed' })
        if ($done) { Show-Rows $state.LastRows $state.LastPrice; $ui.Total.Text = Money $done.Sum; $ui.No.Text = $T.no -f $done.Number }
        else { Show-Rows $state.Open $state.Price; $ui.Total.Text = Money $sum; $ui.No.Text = $T.no -f ($ledger.Payouts + 1) }
        $ui.Empty.Text = $(if ($has -or $done) { '' } else { $T.empty })
        Show-Bars $oz
        $ui.Cash.Content = $(if ($has) { $T.cash -f (Money $sum) } else { $T.none })
        $ui.Cash.IsEnabled = $has -and -not $running
        if ($running) { Say $T.running '#F5C31C' } elseif ($done) { Say ($T.done -f (Money $done.Sum)) } elseif ($has) { Say $T.ready } else { Say '' }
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
    $scene.Money = Money $done.Sum; $scene.Hint = $T.skip
    $ui.Desk.Visibility = 'Collapsed'; $ui.SceneAt.Visibility = 'Visible'
    $scene.Restart()
    if ($Picture) { return }
    if ([Windows.SystemParameters]::ClientAreaAnimation) { $clock.Restart(); [Windows.Media.CompositionTarget]::add_Rendering($onFrame) } else { $scene.SkipToResult() }
}
function Step-Scene {
    if (-not $scene.AtResult) { $scene.SkipToResult(); return }
    [Windows.Media.CompositionTarget]::remove_Rendering($onFrame)
    $ui.SceneAt.Visibility = 'Collapsed'; $ui.Desk.Visibility = 'Visible'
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
foreach ($p in @('Close', 'close'), @('Min', 'min'), @('Less', 'less'), @('More', 'more')) {
    $ui[$p[0]].ToolTip = $T[$p[1]]; [Windows.Automation.AutomationProperties]::SetName($ui[$p[0]], $T[$p[1]]) }
$ui.Cash.Add_Click({ Start-Payout })
$ui.Less.Add_Click({ Set-Price -50 }); $ui.More.Add_Click({ Set-Price 50 })
$ui.Close.Add_Click({ $w.Close() }); $ui.Min.Add_Click({ $w.WindowState = 'Minimized' })
$w.Add_MouseLeftButtonDown({ try { $w.DragMove() } catch {} })
$w.Add_PreviewKeyDown({
    if ($ui.SceneAt.Visibility -eq 'Visible') { if (-not $_.IsRepeat -and $_.Key -in 'Escape', 'Return', 'Space') { Step-Scene; $_.Handled = $true } }
    elseif ($_.Key -eq 'Escape') { $w.Close() }
})
Update-Window

if ($Picture) {
    if ($PayFirst) { Start-Payout }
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
