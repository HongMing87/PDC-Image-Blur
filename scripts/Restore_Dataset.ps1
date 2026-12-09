$ErrorActionPreference='Stop'
$meta=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'parts_manifest.json') -Raw | ConvertFrom-Json
$archivePath=Join-Path $PSScriptRoot 'dataset_100_joined.zip'
$stream=[IO.File]::Create($archivePath)
try {
    foreach($part in $meta.parts) {
        if([IO.Path]::GetFileName($part.file) -ne $part.file){throw 'Invalid archive part name.'}
        $path=Join-Path $PSScriptRoot $part.file
        if(!(Test-Path -LiteralPath $path)){throw "Missing part: $path"}
        if((Get-Item -LiteralPath $path).Length -ne $part.bytes -or (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $part.sha256){throw "Part verification failed: $path"}
        $inputStream=[IO.File]::OpenRead($path)
        try {$inputStream.CopyTo($stream)}finally{$inputStream.Dispose()}
    }
}finally{$stream.Dispose()}
if((Get-FileHash -LiteralPath $archivePath -Algorithm SHA256).Hash -ne $meta.archive_sha256){throw 'Combined ZIP hash mismatch.'}
Expand-Archive -LiteralPath $archivePath -DestinationPath $PSScriptRoot -Force
$folder=Join-Path $PSScriptRoot 'dataset_100'
$manifest=@(Import-Csv -LiteralPath (Join-Path $folder 'manifest.csv'))
if($manifest.Count -ne 100){throw 'Expected exactly 100 workload images.'}
foreach($row in $manifest) {
    if([IO.Path]::GetFileName($row.file) -ne $row.file){throw 'Invalid input filename.'}
    $path=Join-Path $folder $row.file
    if((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $row.input_sha256){throw "Input verification failed: $path"}
}
Remove-Item -LiteralPath $archivePath -Force
Write-Host 'DATASET RESTORED: 100 images, all hashes match the measured inputs.' -ForegroundColor Green
Write-Host "Saved in: $folder"
