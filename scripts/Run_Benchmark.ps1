param(
    [string]$CodeRoot,
    [string]$DatasetRoot,
    [string]$ResultsRoot,
    [int]$Runs = 5,
    [int]$LimitImages = 0,
    [string]$MpiLauncher
)
$ErrorActionPreference = 'Stop'
[Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::InvariantCulture
Add-Type -AssemblyName System.Windows.Forms

function ChooseFolder([string]$description) {
    $dialog = New-Object Windows.Forms.FolderBrowserDialog
    $dialog.Description = $description
    $dialog.ShowNewFolderButton = $false
    try {
        if ($dialog.ShowDialog() -ne [Windows.Forms.DialogResult]::OK) { throw 'Folder selection cancelled.' }
        return $dialog.SelectedPath
    } finally { $dialog.Dispose() }
}
function WriteText([string]$path,[string]$value) {
    [IO.File]::WriteAllText($path,$value,(New-Object Text.UTF8Encoding($false)))
}
function Hash([string]$path) { return (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash }
function ReadNumber([string]$value,[string]$pattern) {
    $match = [regex]::Match($value,$pattern)
    if (!$match.Success) { throw "Expected timing field not found: $pattern" }
    $number = [double]::Parse($match.Groups[1].Value,[Globalization.CultureInfo]::InvariantCulture)
    if ([double]::IsNaN($number) -or [double]::IsInfinity($number) -or $number -lt 0) { throw 'Invalid timing value.' }
    return $number
}
function RunProcess([string]$exe,[string]$arguments,[string]$workingDirectory,[int]$seconds=900) {
    $info = New-Object Diagnostics.ProcessStartInfo
    $info.FileName=$exe; $info.Arguments=$arguments; $info.WorkingDirectory=$workingDirectory
    $info.UseShellExecute=$false; $info.CreateNoWindow=$true
    $info.RedirectStandardOutput=$true; $info.RedirectStandardError=$true
    $proc=New-Object Diagnostics.Process
    $proc.StartInfo=$info
    try {
        if (!$proc.Start()) { throw "Cannot start: $exe" }
        $stdout=$proc.StandardOutput.ReadToEndAsync()
        $stderr=$proc.StandardError.ReadToEndAsync()
        if (!$proc.WaitForExit($seconds*1000)) { $proc.Kill(); throw "Process timed out: $exe" }
        $proc.WaitForExit()
        return [pscustomobject]@{Code=$proc.ExitCode;Text=($stdout.Result + "`r`n" + $stderr.Result)}
    } finally { $proc.Dispose() }
}
function CaptureTool([string]$command,[string]$arguments,[string]$name) {
    try {
        $tool=Get-Command $command -ErrorAction Stop
        $capture=RunProcess $tool.Source $arguments $ResultsRoot 30
        WriteText (Join-Path $ResultsRoot $name) $capture.Text
    } catch { WriteText (Join-Path $ResultsRoot $name) $_.Exception.Message }
}
function Mean($items) { return [double](($items | Measure-Object -Average).Average) }
function StdDev($items) {
    $values=@($items); if ($values.Count -lt 2) { return 0.0 }
    $mean=Mean $values; $sum=0.0
    foreach ($value in $values) { $sum += ([double]$value-$mean)*([double]$value-$mean) }
    return [math]::Sqrt($sum/($values.Count-1))
}

if (!$CodeRoot) { $CodeRoot=ChooseFolder '1/2: Select the EXTRACTED ImageBlur_Complete_Code folder (not the ZIP).' }
if (!$DatasetRoot) { $DatasetRoot=ChooseFolder '2/2: Select PDC_100_Photos, or its dataset_100 folder.' }
$CodeRoot=(Resolve-Path -LiteralPath $CodeRoot).Path
$DatasetRoot=(Resolve-Path -LiteralPath $DatasetRoot).Path
if (Test-Path -LiteralPath (Join-Path $DatasetRoot 'dataset_100\manifest.csv')) {
    $DatasetRoot=Join-Path $DatasetRoot 'dataset_100'
} elseif (!(Test-Path -LiteralPath (Join-Path $DatasetRoot 'manifest.csv'))) {
    $found=@(Get-ChildItem -LiteralPath $DatasetRoot -Filter manifest.csv -Recurse -File)
    if ($found.Count -ne 1) { throw 'Cannot find one dataset manifest. Run START_PREPARE.cmd first and select its folder.' }
    $DatasetRoot=$found[0].DirectoryName
}
$manifestPath=Join-Path $DatasetRoot 'manifest.csv'
$datasets=@(Import-Csv -LiteralPath $manifestPath | Sort-Object {[int]$_.dataset_id})
if ($datasets.Count -ne 100) { throw 'Dataset manifest must contain exactly 100 photographs.' }
if (@($datasets.source_sha256 | Select-Object -Unique).Count -ne 100) { throw 'Expected 100 distinct original photographs.' }
if ($Runs -lt 2) { throw 'At least two repeated samples are required.' }
if ($LimitImages -gt 0) { $datasets=@($datasets | Select-Object -First $LimitImages) }
if (!$ResultsRoot) { $ResultsRoot=Join-Path $PSScriptRoot $(if($LimitImages -gt 0){'SMOKE_TEST_ONLY'}else{'PDC_100_Results'}) }
New-Item -ItemType Directory -Force -Path $ResultsRoot | Out-Null
$ResultsRoot=(Resolve-Path -LiteralPath $ResultsRoot).Path
$logical=[Environment]::ProcessorCount
$mainThreads=[math]::Min(16,$logical)
$workers=@(1,2,4,8,16 | Where-Object {$_ -le $mainThreads})
if ($workers -notcontains $mainThreads) { $workers+= $mainThreads }
if (!$MpiLauncher) {
    $standardMpi=Join-Path $env:ProgramFiles 'Microsoft MPI\Bin\mpiexec.exe'
    if (Test-Path -LiteralPath $standardMpi) { $MpiLauncher=$standardMpi }
    else { $MpiLauncher=(Get-Command mpiexec.exe -ErrorAction Stop).Source }
}
$executables=@{}
foreach ($method in @('Serial','OpenMP','MPI','CUDA')) {
    $exeName='ImageBlur'+$method+'.exe'
    $matches=@(Get-ChildItem -LiteralPath $CodeRoot -Filter $exeName -Recurse -File |
        Where-Object {$_.FullName -match '\\x64\\Release\\'} | Sort-Object LastWriteTime -Descending)
    if (!$matches.Count) { throw "Missing $exeName in x64\Release. Build all four projects in Release/x64 first." }
    $executables[$method]=[pscustomobject]@{Path=$matches[0].FullName;SHA256=(Hash $matches[0].FullName)}
}
$config=[ordered]@{
    protocol='PDC_EXISTING_PROGRAMS_V1';machine=$env:COMPUTERNAME
    manifest_sha256=(Hash $manifestPath);runs=$Runs;limit_images=$LimitImages
    main_omp_threads=$mainThreads;main_mpi_processes=4;workers=$workers
    executables=$executables;mpi_launcher=$MpiLauncher;mpi_sha256=(Hash $MpiLauncher)
    timing_note='Existing program timers only. Serial/MPI/CUDA: 5 separate launches by default, no explicit warm-up. OpenMP: one launch, one excluded in-process warm-up and five internal samples. Different warm-up/lifecycle procedures remain a limitation. PNG writing and launch costs are outside reported computation timers.'
    input_note='Unmodified programs hardcode input.jpeg. Each isolated job copies its manifest BMP to that working filename; stb_image detects BMP from its contents. Original dataset filenames remain .bmp. No project input is changed.'
}
$configPath=Join-Path $ResultsRoot 'run_config.json'
$json=$config | ConvertTo-Json -Depth 8
if (Test-Path -LiteralPath $configPath) {
    if ((Get-Content -LiteralPath $configPath -Raw).Trim() -ne $json.Trim()) {
        throw 'Results folder belongs to a different machine, executable, dataset or configuration. Use a NEW ResultsRoot; do not mix measurements.'
    }
} else { WriteText $configPath $json }
Copy-Item -LiteralPath $manifestPath -Destination (Join-Path $ResultsRoot 'dataset_manifest.csv') -Force
WriteText (Join-Path $ResultsRoot 'PROTOCOL.txt') ($config.timing_note+"`r`n`r`n"+$config.input_note)
if (!(Test-Path -LiteralPath (Join-Path $ResultsRoot 'computer.json'))) {
    $computer=[ordered]@{
        captured_at=(Get-Date -Format o);computer=$env:COMPUTERNAME
        cpu=$env:PROCESSOR_IDENTIFIER;logical_processors=$logical
        os=[Environment]::OSVersion.ToString();ram_bytes=$null;cim_capture_error=$null
    }
    try {
        $computer.cpu=@(Get-CimInstance Win32_Processor | Select-Object Name,NumberOfCores,NumberOfLogicalProcessors)
        $computer.os=Get-CimInstance Win32_OperatingSystem | Select-Object Caption,Version,OSArchitecture,TotalVisibleMemorySize
        $computer.ram_bytes=(Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory
    } catch { $computer.cim_capture_error=$_.Exception.Message }
    WriteText (Join-Path $ResultsRoot 'computer.json') ($computer | ConvertTo-Json -Depth 6)
    CaptureTool 'nvidia-smi.exe' '' 'nvidia.txt'
    CaptureTool 'nvcc.exe' '--version' 'cuda_toolkit.txt'
    $mpiVersion=RunProcess $MpiLauncher '' $ResultsRoot 30
    WriteText (Join-Path $ResultsRoot 'mpi_version.txt') $mpiVersion.Text
    $snapshot=Join-Path $ResultsRoot 'code_snapshot'
    New-Item -ItemType Directory -Force -Path $snapshot | Out-Null
    $codeBase=@(Get-ChildItem -LiteralPath $CodeRoot -Filter ImageBlurCUDA.sln -Recurse -File | Select-Object -First 1)
    if ($codeBase.Count) {
        $base=$codeBase[0].DirectoryName
        $allowed=@('.cpp','.cu','.h','.vcxproj','.filters','.sln','.props','.targets','.txt')
        foreach($file in @(Get-ChildItem -LiteralPath $base -Recurse -File | Where-Object {
            $_.FullName -notmatch '\\(\.vs|x64|Debug|Release|Evidence_[^\\]*|SizeTests_[^\\]*)\\' -and $allowed -contains $_.Extension
        })) {
            $relative=$file.FullName.Substring($base.Length).TrimStart('\')
            $destination=Join-Path $snapshot $relative
            New-Item -ItemType Directory -Force -Path (Split-Path $destination -Parent) | Out-Null
            Copy-Item -LiteralPath $file.FullName -Destination $destination -Force
        }
    }
}
$oldOmp=$env:OMP_NUM_THREADS
$oldDynamic=$env:OMP_DYNAMIC
$env:OMP_DYNAMIC='FALSE'
$allSamples=New-Object 'System.Collections.Generic.List[object]'
$allSummary=New-Object 'System.Collections.Generic.List[object]'

function RunJob($dataset,[string]$method,[int]$workerCount,[string]$experiment,[string]$expectedHash) {
    $id=[int]$dataset.dataset_id
    $folder=Join-Path $ResultsRoot ('jobs\{0}\{1:D3}\{2}_{3}' -f $experiment,$id,$method,$workerCount)
    New-Item -ItemType Directory -Force -Path $folder | Out-Null
    $complete=Join-Path $folder 'complete.json'
    if (Test-Path -LiteralPath $complete) {
        $done=Get-Content -LiteralPath $complete -Raw | ConvertFrom-Json
        $outputPath=Join-Path $folder $done.output_file
        if (!(Test-Path -LiteralPath $outputPath) -or (Hash $outputPath) -ne $done.output_sha256) { throw "Invalid checkpoint output: $folder" }
        if ($expectedHash -and $done.output_sha256 -ne $expectedHash) { throw "Checkpoint correctness mismatch: $folder" }
        Write-Host ("RESUME: {0} image {1}/100, {2} ({3})" -f $experiment,$id,$method,$workerCount)
        return $done
    }
    $inputPath=Join-Path $DatasetRoot $dataset.file
    $workingInput=Join-Path $folder 'input.jpeg'
    Copy-Item -LiteralPath $inputPath -Destination $workingInput -Force
    $outputNames=@{Serial='output_serial.png';OpenMP='output_parallel.png';MPI='output_mpi.png';CUDA='output_cuda.png'}
    $outputName=$outputNames[$method]
    $outputPath=Join-Path $folder $outputName
    $env:OMP_NUM_THREADS=[string]$workerCount
    $samples=@()
    $launches=$Runs
    if ($method -eq 'OpenMP') { $launches=1 }
    $lastHash=''
    for($run=1;$run -le $launches;$run++) {
        Write-Host ("{0}: image {1}/100 | {2} workers={3} | launch {4}/{5}" -f $experiment,$id,$method,$workerCount,$run,$launches)
        # Prevent a failed run from passing on a stale output file.
        if (Test-Path -LiteralPath $outputPath) { Remove-Item -LiteralPath $outputPath -Force }
        $exe=$executables[$method].Path
        $arguments=''
        if ($method -eq 'MPI') { $arguments='-n '+$workerCount+' "'+$exe+'"'; $exe=$MpiLauncher }
        $result=RunProcess $exe $arguments $folder
        WriteText (Join-Path $folder ('run{0}.txt' -f $run)) $result.Text
        if ($result.Code -ne 0) { throw "$method failed (exit $($result.Code)). See $folder\run$run.txt" }
        $dimension=ReadNumber $result.Text 'Image size:\s*(\d+)\s*x\s*\d+'
        $height=ReadNumber $result.Text 'Image size:\s*\d+\s*x\s*(\d+)'
        if ($dimension -ne [int]$dataset.width -or $height -ne [int]$dataset.height) { throw 'Program processed the wrong image dimensions.' }
        if (!(Test-Path -LiteralPath $outputPath)) { throw "Missing output: $outputPath" }
        $currentHash=Hash $outputPath
        if ($lastHash -and $currentHash -ne $lastHash) { throw "Nondeterministic output: $method, dataset $id" }
        if ($expectedHash -and $currentHash -ne $expectedHash) { throw "CORRECTNESS FAILED: $method output differs from Serial on dataset $id" }
        $lastHash=$currentHash
        if ($method -eq 'OpenMP') {
            $csv=Join-Path $folder 'openmp_results.csv'
            if (!(Test-Path -LiteralPath $csv)) { throw 'OpenMP did not generate its CSV.' }
            $ompRows=@(Import-Csv -LiteralPath $csv)
            if ($ompRows.Count -ne $Runs) { throw "OpenMP records $($ompRows.Count) samples; runner expects $Runs. Keep default Runs=5 for the supplied code." }
            foreach ($row in $ompRows) {
                if ([int]$row.threads -ne $workerCount -or [int]$row.width -ne [int]$dataset.width -or [int]$row.height -ne [int]$dataset.height -or [int]$row.radius -ne 3) { throw 'Unexpected OpenMP team size, dimensions or radius.' }
                $seconds=[double]$row.seconds
                if ([double]::IsNaN($seconds) -or [double]::IsInfinity($seconds) -or $seconds -lt 0) { throw 'Invalid OpenMP timing.' }
                $samples += [pscustomobject]@{sample=[int]$row.run;compute_seconds=$seconds;comparison_seconds=$seconds;kernel_seconds=$null;sha256=$currentHash}
            }
        } else {
            $kernel=$null
            if ($method -eq 'Serial') { $compute=ReadNumber $result.Text 'Blur computation time:\s*([\d.eE+-]+)'; $inclusive=$compute }
            if ($method -eq 'MPI') {
                if ((ReadNumber $result.Text 'Processes used:\s*(\d+)') -ne $workerCount) { throw 'Unexpected MPI process count.' }
                $compute=ReadNumber $result.Text 'Max process computation time:\s*([\d.eE+-]+)'
                $inclusive=ReadNumber $result.Text 'Communication \+ computation time:\s*([\d.eE+-]+)'
            }
            if ($method -eq 'CUDA') {
                $kernel=ReadNumber $result.Text 'Kernel time:\s*([\d.eE+-]+)'
                $compute=$kernel; $inclusive=ReadNumber $result.Text 'Transfer \+ computation time:\s*([\d.eE+-]+)'
            }
            $samples += [pscustomobject]@{sample=$run;compute_seconds=$compute;comparison_seconds=$inclusive;kernel_seconds=$kernel;sha256=$currentHash}
        }
    }
    $done=[pscustomobject]@{experiment=$experiment;dataset_id=$id;method=$method;workers=$workerCount;output_file=$outputName;output_sha256=$lastHash;samples=$samples}
    WriteText $complete ($done | ConvertTo-Json -Depth 7)
    # This is an isolated temporary copy; original datasets and project inputs are retained.
    Remove-Item -LiteralPath $workingInput -Force
    return $done
}
function AddJob($job,$dataset) {
    foreach ($sample in $job.samples) {
        $allSamples.Add([pscustomobject]@{
            experiment=$job.experiment;dataset_id=[int]$dataset.dataset_id;file=$dataset.file;width=[int]$dataset.width;height=[int]$dataset.height
            pixels=[long]$dataset.pixels;file_bytes=[long]$dataset.file_bytes;method=$job.method;workers=[int]$job.workers
            worker_unit=$(if($job.method -eq 'CUDA'){'GPU_device'}elseif($job.method -eq 'MPI'){'process'}else{'CPU_thread'})
            sample=[int]$sample.sample;compute_seconds=$sample.compute_seconds;comparison_seconds=$sample.comparison_seconds;kernel_seconds=$sample.kernel_seconds
            output_sha256=$sample.sha256;matches_serial=$true
        })
    }
    $times=@($job.samples | ForEach-Object {[double]$_.comparison_seconds})
    $allSummary.Add([pscustomobject]@{
        experiment=$job.experiment;dataset_id=[int]$dataset.dataset_id;file=$dataset.file;width=[int]$dataset.width;height=[int]$dataset.height
        pixels=[long]$dataset.pixels;file_bytes=[long]$dataset.file_bytes;method=$job.method;workers=[int]$job.workers;n=$times.Count
        worker_unit=$(if($job.method -eq 'CUDA'){'GPU_device'}elseif($job.method -eq 'MPI'){'process'}else{'CPU_thread'})
        mean_seconds=(Mean $times);sd_seconds=(StdDev $times)
        mean_compute_seconds=(Mean @($job.samples | ForEach-Object {[double]$_.compute_seconds}))
        output_sha256=$job.output_sha256;matches_serial=$true;speedup_vs_serial=$null;scaling_speedup=$null;efficiency_percent=$null
    })
    $allSamples | Export-Csv -LiteralPath (Join-Path $ResultsRoot 'raw_samples.csv') -NoTypeInformation -Encoding UTF8
    $allSummary | Export-Csv -LiteralPath (Join-Path $ResultsRoot 'summary.csv') -NoTypeInformation -Encoding UTF8
}
try {
    Write-Host 'Checking all input hashes before measuring...'
    foreach($dataset in $datasets) {
        $inputPath=Join-Path $DatasetRoot $dataset.file
        if (!(Test-Path -LiteralPath $inputPath) -or (Hash $inputPath) -ne $dataset.input_sha256) { throw "Dataset missing or changed: $inputPath" }
    }
    foreach($dataset in $datasets) {
        $reference=''
        foreach($method in @('Serial','OpenMP','MPI','CUDA')) {
            $count=1
            if($method -eq 'OpenMP') {$count=$mainThreads}
            if($method -eq 'MPI') {$count=4}
            $job=RunJob $dataset $method $count 'image_size' $reference
            if($method -eq 'Serial') {$reference=$job.output_sha256}
            AddJob $job $dataset
        }
    }
    $scalingDataset=$datasets[[math]::Min(89,$datasets.Count-1)]
    $reference=@($allSummary | Where-Object {$_.experiment -eq 'image_size' -and $_.dataset_id -eq [int]$scalingDataset.dataset_id -and $_.method -eq 'Serial'})[0].output_sha256
    foreach($count in $workers) {
        foreach($method in @('OpenMP','MPI')) {
            $job=RunJob $scalingDataset $method $count 'worker_count' $reference
            AddJob $job $scalingDataset
        }
    }
    foreach($row in $allSummary) {
        if($row.experiment -eq 'image_size') {
            $base=@($allSummary | Where-Object {$_.experiment -eq 'image_size' -and $_.dataset_id -eq $row.dataset_id -and $_.method -eq 'Serial'})[0].mean_seconds
            if($row.mean_seconds -gt 0) {$row.speedup_vs_serial=$base/$row.mean_seconds}
        } else {
            $base=@($allSummary | Where-Object {$_.experiment -eq 'worker_count' -and $_.method -eq $row.method -and $_.workers -eq 1})[0].mean_seconds
            if($row.mean_seconds -gt 0) {
                $row.scaling_speedup=$base/$row.mean_seconds
                $row.efficiency_percent=100*$row.scaling_speedup/$row.workers
            }
        }
    }
    $allSummary | Export-Csv -LiteralPath (Join-Path $ResultsRoot 'summary.csv') -NoTypeInformation -Encoding UTF8
    $mainRows=@($allSummary | Where-Object {$_.experiment -eq 'image_size'})
    if($mainRows.Count -ne 4*$datasets.Count) {throw 'Incomplete main comparison.'}
    if(@($allSamples | Where-Object {!$_.matches_serial}).Count) {throw 'Correctness check failed.'}
    if($LimitImages -gt 0) {
        WriteText (Join-Path $ResultsRoot 'SMOKE_TEST_ONLY.txt') 'Test fixture/small subset only. NOT the 100-image experiment.'
        Write-Host 'SMOKE TEST COMPLETE - NOT THE FULL EXPERIMENT.' -ForegroundColor Yellow
    } else {
        WriteText (Join-Path $ResultsRoot 'ALL_TESTS_PASSED.txt') ("100 images x 4 implementations; $Runs samples each. All tested outputs match Serial. Worker counts: "+($workers -join ',')+". Finished: "+(Get-Date -Format o))
        Write-Host 'ALL 100 IMAGE TESTS + WORKER TESTS PASSED' -ForegroundColor Green
    }
    Write-Host "Saved in: $ResultsRoot"
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $evidencePath=Join-Path $PSScriptRoot ('PDC_Evidence_'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'_'+[guid]::NewGuid().ToString('N').Substring(0,6)+'.zip')
    $archive=[IO.Compression.ZipFile]::Open($evidencePath,[IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach($file in @(Get-ChildItem -LiteralPath $ResultsRoot -Recurse -File | Where-Object {$_.Extension -notin @('.png','.jpeg','.jpg','.bmp','.zip')})) {
            $relative=$file.FullName.Substring($ResultsRoot.Length).TrimStart('\').Replace('\','/')
            [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive,$file.FullName,$relative,[IO.Compression.CompressionLevel]::Optimal)
        }
    } finally {$archive.Dispose()}
    Write-Host "SEND THIS SMALL EVIDENCE ZIP: $evidencePath" -ForegroundColor Cyan
    Write-Host 'Keep this results folder, the extracted code folder and the full PDC_100_Photos folder.'
    Write-Host 'Send raw_samples.csv, summary.csv, run_config.json and computer.json back for plotting.'
} finally {
    $env:OMP_NUM_THREADS=$oldOmp
    $env:OMP_DYNAMIC=$oldDynamic
}
