param([string]$OutputDirectory = (Join-Path $PSScriptRoot 'dataset_100'))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
if (!(Test-Path -LiteralPath (Join-Path $PSScriptRoot 'originals'))) { Expand-Archive -LiteralPath (Join-Path $PSScriptRoot 'source_photos.zip') -DestinationPath (Join-Path $PSScriptRoot 'originals') -Force }
$sources = @(Import-Csv (Join-Path $PSScriptRoot 'sources.csv'))
if ($sources.Count -ne 100) { throw 'Expected exactly 100 source photographs.' }
New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
$rows = @()
$lastSide = 0
for ($i=0; $i -lt 100; $i++) {
    $entry = $sources[$i]
    $originalPath = Join-Path (Join-Path $PSScriptRoot 'originals') $entry.name
    if (!(Test-Path -LiteralPath $originalPath)) { throw "Missing original: $originalPath" }
    $original = [Drawing.Image]::FromFile($originalPath)
    try {
        $longSide = [int][math]::Round(8 * [math]::Pow(7168.0 / 8, $i / 99.0))
        if ($longSide -le $lastSide) { $longSide = $lastSide + 1 }
        $lastSide = $longSide
        if ($original.Width -ge $original.Height) {
            $w = $longSide
            $h = [int][math]::Max(1,[math]::Round($w * $original.Height / $original.Width))
        } else {
            $h = $longSide
            $w = [int][math]::Max(1,[math]::Round($h * $original.Width / $original.Height))
        }
        $name = '{0:D3}_{1}x{2}.bmp' -f ($i+1),$w,$h
        $path = Join-Path $OutputDirectory $name
        $bitmap = New-Object Drawing.Bitmap($w,$h,[Drawing.Imaging.PixelFormat]::Format24bppRgb)
        try {
            $g = [Drawing.Graphics]::FromImage($bitmap)
            try {
                $g.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                $g.DrawImage($original,0,0,$w,$h)
            } finally { $g.Dispose() }
            $bitmap.Save($path,[Drawing.Imaging.ImageFormat]::Bmp)
        } finally { $bitmap.Dispose() }
        $rows += [pscustomobject]@{
            dataset_id=($i+1);file=$name;width=$w;height=$h;pixels=([long]$w*$h)
            rgb_bytes=([long]$w*$h*3);file_bytes=(Get-Item -LiteralPath $path).Length
            input_sha256=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
            source_file=$entry.name;source_width=$original.Width;source_height=$original.Height
            source_sha256=(Get-FileHash -LiteralPath $originalPath -Algorithm SHA256).Hash
            source_url=$entry.download_url;source_git_blob=$entry.sha
            resized=$true;upsampled=($w -gt $original.Width -or $h -gt $original.Height)
        }
        Write-Host ('[{0}/100] {1} | {2:N3} MB' -f ($i+1),$name,((Get-Item -LiteralPath $path).Length/1000000))
    } finally { $original.Dispose() }
}
$manifest = Join-Path $OutputDirectory 'manifest.csv'
$rows | Export-Csv -LiteralPath $manifest -NoTypeInformation -Encoding UTF8
$unique = @($rows.source_sha256 | Select-Object -Unique).Count
if ($unique -ne 100) { throw "Source photographs are not all distinct: $unique" }
if (($rows | Measure-Object file_bytes -Maximum).Maximum -lt 100000000) { throw 'Largest image did not reach 100 MB.' }
Write-Host ''
Write-Host 'DATASET READY: 100 distinct source photos, resized to different workloads.' -ForegroundColor Green
Write-Host "Saved in: $OutputDirectory"
Write-Host 'Keep originals, sources.csv, manifest.csv and this script for reproducibility.'
Write-Host 'Do not upload the large BMP files through the GitHub website yet; prepare the repository first.'
