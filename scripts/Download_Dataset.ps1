param(
    [string]$Destination,
    [string]$CodeRoot,
    [switch]$RunBenchmark
)
$ErrorActionPreference='Stop'
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
$repoRoot=Split-Path $PSScriptRoot -Parent
if (!$Destination) { $Destination=Join-Path $repoRoot 'downloaded_dataset' }
$Destination=[IO.Path]::GetFullPath($Destination)
New-Item -ItemType Directory -Force -Path $Destination | Out-Null
$manifestSource=Join-Path $PSScriptRoot 'dataset_parts_manifest.json'
$manifestHash='D3B491599BA557273B52547E67CD09ED68A4E660340D465ACC760DE00EE2AAFC'
if ((Get-FileHash -LiteralPath $manifestSource -Algorithm SHA256).Hash -ne $manifestHash) {
    throw 'Bundled dataset manifest changed. Use the original verified manifest.'
}
$meta=Get-Content -LiteralPath $manifestSource -Raw | ConvertFrom-Json
if (@($meta.parts).Count -ne 15) { throw 'Expected 15 archive parts.' }
$baseUrl='https://raw.githubusercontent.com/HongMing87/PDC-Image-Blur/main/'
Write-Host 'Downloading the measured 100-image dataset from GitHub.' -ForegroundColor Cyan
Write-Host 'First download: about 376 MB; allow at least 1.6 GB free space for download and restoration.'
$count=0
foreach ($part in $meta.parts) {
    $name=[string]$part.file
    if ($name -notmatch '^dataset_100\.zip\.part\d{3}$') { throw 'Invalid dataset part filename.' }
    $target=Join-Path $Destination $name
    $valid=$false
    if (Test-Path -LiteralPath $target) {
        $valid=((Get-Item -LiteralPath $target).Length -eq [long]$part.bytes -and
            (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -eq $part.sha256)
    }
    $count++
    if ($valid) { Write-Host "[$count/15] Verified cached part: $name"; continue }
    $temporary=$target+'.download'
    $ok=$false
    for ($attempt=1; $attempt -le 3; $attempt++) {
        try {
            Write-Host "[$count/15] Downloading $name (attempt $attempt)"
            Invoke-WebRequest -UseBasicParsing -Uri ($baseUrl+$name) -OutFile $temporary -TimeoutSec 300
            if ((Get-Item -LiteralPath $temporary).Length -ne [long]$part.bytes -or
                (Get-FileHash -LiteralPath $temporary -Algorithm SHA256).Hash -ne $part.sha256) {
                throw "Downloaded part failed size/hash verification: $name"
            }
            Move-Item -LiteralPath $temporary -Destination $target -Force
            $ok=$true
            break
        } catch {
            if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary -Force }
            if ($attempt -eq 3) { throw }
            Write-Warning $_.Exception.Message
        }
    }
    if (!$ok) { throw "Download incomplete: $name" }
}
Copy-Item -LiteralPath $manifestSource -Destination (Join-Path $Destination 'parts_manifest.json') -Force
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'Restore_Dataset.ps1') -Destination (Join-Path $Destination 'Restore_Dataset.ps1') -Force
& (Join-Path $Destination 'Restore_Dataset.ps1')
$datasetRoot=Join-Path $Destination 'dataset_100'
if (!$RunBenchmark) {
    Write-Host "DOWNLOAD AND RESTORATION COMPLETE: $datasetRoot" -ForegroundColor Green
    exit 0
}
if (!$CodeRoot) { $CodeRoot=Join-Path $repoRoot 'code' }
$resultsRoot=Join-Path $repoRoot ('online_results_'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'_'+[guid]::NewGuid().ToString('N').Substring(0,6))
& (Join-Path $PSScriptRoot 'Run_Benchmark.ps1') -CodeRoot $CodeRoot -DatasetRoot $datasetRoot -ResultsRoot $resultsRoot
if (!(Test-Path -LiteralPath (Join-Path $resultsRoot 'ALL_TESTS_PASSED.txt'))) {
    throw 'Full benchmark did not produce its completion marker; inspect the saved results.'
}
& (Join-Path $PSScriptRoot 'Plot_Results.ps1') -SummaryPath (Join-Path $resultsRoot 'summary.csv') -OutputDirectory (Join-Path $resultsRoot 'figures')
Write-Host "ONLINE BENCHMARK AND GRAPHS COMPLETE: $resultsRoot" -ForegroundColor Green
