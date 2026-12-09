param([string]$SummaryPath, [string]$OutputDirectory)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -Path 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\System.Windows.Forms.DataVisualization.dll'
[Threading.Thread]::CurrentThread.CurrentCulture=[Globalization.CultureInfo]::InvariantCulture
$repo=Split-Path $PSScriptRoot -Parent
if (!$SummaryPath) { $SummaryPath=Join-Path $repo 'results\summary.csv' }
if (!$OutputDirectory) { $OutputDirectory=Join-Path $repo 'figures' }
$rows=@(Import-Csv -LiteralPath $SummaryPath)
$out=$OutputDirectory
New-Item -ItemType Directory -Force -Path $out | Out-Null
function Chart([string]$title,[string]$xTitle,[string]$yTitle) {
    $c=New-Object Windows.Forms.DataVisualization.Charting.Chart
    $c.Width=1600;$c.Height=950;$c.BackColor=[Drawing.Color]::White
    $a=New-Object Windows.Forms.DataVisualization.Charting.ChartArea 'main'
    foreach($axis in @($a.AxisX,$a.AxisY)) {
        $axis.TitleFont=New-Object Drawing.Font('Arial',19)
        $axis.LabelStyle.Font=New-Object Drawing.Font('Arial',15)
        $axis.MajorGrid.LineColor=[Drawing.Color]::FromArgb(225,230,235)
    }
    $a.AxisX.Title=$xTitle;$a.AxisY.Title=$yTitle
    $c.ChartAreas.Add($a)
    $t=$c.Titles.Add($title);$t.Font=New-Object Drawing.Font('Arial',25,[Drawing.FontStyle]::Bold)
    $t=$c.Titles.Add('Ryzen 7 7735HS / RTX 4060 Laptop GPU | 5 samples per configuration')
    $t.Font=New-Object Drawing.Font('Arial',15)
    $l=New-Object Windows.Forms.DataVisualization.Charting.Legend 'legend'
    $l.Docking='Bottom';$l.Font=New-Object Drawing.Font('Arial',15);$c.Legends.Add($l)
    return ,$c
}
function Line($c,[string]$name,$x,$y,[string]$color,[int]$marker=5) {
    $s=New-Object Windows.Forms.DataVisualization.Charting.Series $name
    $s.ChartType='Line';$s.BorderWidth=3;$s.MarkerStyle='Circle';$s.MarkerSize=$marker
    $s.Color=[Drawing.ColorTranslator]::FromHtml($color)
    for($i=0;$i -lt $x.Count;$i++){[void]$s.Points.AddXY([double]$x[$i],[double]$y[$i])}
    $c.Series.Add($s)
}
$methods=@(
    @{Key='Serial';Label='Serial';Color='#334155'},
    @{Key='OpenMP';Label='OpenMP (16 CPU threads)';Color='#2563eb'},
    @{Key='MPI';Label='MPI (4 processes, incl. communication)';Color='#d97706'},
    @{Key='CUDA';Label='CUDA (incl. transfers)';Color='#059669'}
)
$c=Chart 'Execution Time: 100 Image Inputs' 'Input RGB size (MiB, logarithmic scale)' 'Mean comparison time (seconds, logarithmic scale)'
$c.ChartAreas[0].AxisX.IsLogarithmic=$true;$c.ChartAreas[0].AxisY.IsLogarithmic=$true
$c.ChartAreas[0].AxisX.LabelStyle.Format='0.####'
foreach($m in $methods) {
    $r=@($rows | Where-Object {$_.experiment -eq 'image_size' -and $_.method -eq $m.Key} | Sort-Object {[long]$_.pixels})
    Line $c $m.Label @($r | ForEach-Object {[long]$_.pixels*3/1048576.0}) @($r | ForEach-Object {[double]$_.mean_seconds}) $m.Color 3
}
$c.SaveImage((Join-Path $out '01_execution_time.png'),'Png');$c.Dispose()
$c=Chart 'Speedup Relative to Serial: 100 Image Inputs' 'Input RGB size (MiB, logarithmic scale)' 'Speedup (x, logarithmic scale)'
$c.ChartAreas[0].AxisX.IsLogarithmic=$true;$c.ChartAreas[0].AxisY.IsLogarithmic=$true
$c.ChartAreas[0].AxisX.LabelStyle.Format='0.####'
foreach($m in @($methods | Where-Object {$_.Key -ne 'Serial'})) {
    $r=@($rows | Where-Object {$_.experiment -eq 'image_size' -and $_.method -eq $m.Key} | Sort-Object {[long]$_.pixels})
    Line $c $m.Label @($r | ForEach-Object {[long]$_.pixels*3/1048576.0}) @($r | ForEach-Object {[double]$_.speedup_vs_serial}) $m.Color 3
}
$baseline=$c.ChartAreas[0].AxisY.StripLines.Add((New-Object Windows.Forms.DataVisualization.Charting.StripLine))
$strip=$c.ChartAreas[0].AxisY.StripLines[0];$strip.IntervalOffset=0;$strip.BorderColor=[Drawing.Color]::Gray;$strip.BorderWidth=2;$strip.BorderDashStyle='Dash'
$c.SaveImage((Join-Path $out '02_speedup.png'),'Png');$c.Dispose()
$c=Chart 'Worker Scaling: Fixed Image 90 (3607 x 2407)' 'CPU threads (OpenMP) or processes (MPI)' 'Speedup relative to own one-worker mean (x)'
$c.ChartAreas[0].AxisX.Minimum=1;$c.ChartAreas[0].AxisX.Maximum=16;$c.ChartAreas[0].AxisX.Interval=1
$c.ChartAreas[0].AxisY.Minimum=0;$c.ChartAreas[0].AxisY.Maximum=17
Line $c 'Ideal scaling' @(1,2,4,8,16) @(1,2,4,8,16) '#94a3b8' 7
foreach($m in @($methods | Where-Object {$_.Key -in @('OpenMP','MPI')})) {
    $r=@($rows | Where-Object {$_.experiment -eq 'worker_count' -and $_.method -eq $m.Key} | Sort-Object {[int]$_.workers})
    Line $c $m.Key @($r | ForEach-Object {[int]$_.workers}) @($r | ForEach-Object {[double]$_.scaling_speedup}) $m.Color 9
}
$c.SaveImage((Join-Path $out '03_worker_scaling.png'),'Png');$c.Dispose()
$c=Chart 'Parallel Efficiency: Fixed Image 90 (3607 x 2407)' 'CPU threads (OpenMP) or processes (MPI)' 'Efficiency relative to own one-worker baseline (%)'
$c.ChartAreas[0].AxisX.Minimum=1;$c.ChartAreas[0].AxisX.Maximum=16;$c.ChartAreas[0].AxisX.Interval=1
$c.ChartAreas[0].AxisY.Minimum=0;$c.ChartAreas[0].AxisY.Maximum=110
foreach($m in @($methods | Where-Object {$_.Key -in @('OpenMP','MPI')})) {
    $r=@($rows | Where-Object {$_.experiment -eq 'worker_count' -and $_.method -eq $m.Key} | Sort-Object {[int]$_.workers})
    Line $c $m.Key @($r | ForEach-Object {[int]$_.workers}) @($r | ForEach-Object {[double]$_.efficiency_percent}) $m.Color 9
}
$c.SaveImage((Join-Path $out '04_efficiency.png'),'Png');$c.Dispose()
Get-ChildItem -LiteralPath $out -Filter '*.png' | Select-Object Name,Length
