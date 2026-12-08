PDC - AUTOMATED 100-IMAGE BENCHMARK

BEFORE STARTING
1. Finish START_PREPARE.cmd from PDC_100_Photos. It must report DATASET READY.
2. Build Serial, OpenMP, MPI and CUDA in Release/x64 on the SAME test computer.
3. Verify CUDA runs. MS-MPI Runtime and SDK must be installed.
4. Connect AC power and avoid other intensive work during measurements.

RUN
Extract this ZIP. Double-click START_RUN.cmd.
First folder selection: choose the extracted ImageBlur_Complete_Code folder.
Second folder selection: choose PDC_100_Photos, or its dataset_100 folder.
Wait for ALL 100 IMAGE TESTS + WORKER TESTS PASSED.
This is a repeated performance experiment, not an instant operation. PNG writing,
large inputs and MPI startup may make the wall-clock wait considerably longer than
the reported computation times. The console shows progress for each launch.

RESULTS
PDC_100_Results is created next to START_RUN.cmd.
raw_samples.csv: individual measured samples and output hashes.
summary.csv: mean, sample standard deviation, speedup, and worker efficiency.
jobs/: full program output per launch, last output PNG, per-job completion records.
computer.json / nvidia.txt / cuda_toolkit.txt / mpi_version.txt: new test environment.
run_config.json: selected binaries, SHA-256, worker counts and protocol.
code_snapshot/: source/project files from the test solution (no generated binaries).
dataset_manifest.csv: exact tested inputs and their provenance.
ALL_TESTS_PASSED.txt: generated only after the full experiment succeeds.
PDC_Evidence_DATE_TIME.zip: small ZIP next to START_RUN.cmd containing CSVs, all logs,
environment records and source snapshot. It excludes bulky output PNGs and inputs.
Send this evidence ZIP back first. Keep the full folders on the computer as well.

MEASUREMENTS
Each input is processed by Serial, OpenMP, MPI (4 processes), and CUDA.
OpenMP uses up to 16 logical workers. It records five internal samples after its
existing excluded warm-up. Serial/MPI/CUDA use five separate program launches with
no explicit in-process warm-up. The warm-up/lifecycle difference remains a stated
limitation; this runner does not alter the original computation or timing scopes.
Comparison times are blur-only for Serial/OpenMP, communication+computation for MPI,
and transfer-inclusive for CUDA. Kernel-only CUDA times are also retained.
Worker scaling uses the 90th prepared image (by dataset ID), with 1,2,4,8,16 workers
up to the selected machine's logical count, also adding a smaller actual maximum
when needed. Own one-worker means are the scaling/efficiency baselines.
Zero-resolution timing values on tiny inputs are retained; undefined ratios are blank.
The CSV worker_unit column distinguishes CPU_thread, process and GPU_device.
CUDA workers=1 means one GPU device, NOT one CUDA thread. Its block remains 16x16.

INPUT COMPATIBILITY
The unchanged supplied programs use the fixed filename input.jpeg. The runner creates
an isolated job directory and copies the selected BMP to that temporary filename.
stb_image detects formats by file contents, so the BMP is decoded correctly. Project
input.jpeg files and the original dataset BMPs are never replaced or removed.
Output PNGs are hashed and must match the corresponding Serial output for every job.

STOP / RESUME
If there is an error, send its complete message. Do not delete PDC_100_Results.
Re-running the same script with the same two folders resumes completed jobs after
validating their output hashes. A changed executable, machine, manifest or configuration
requires a NEW results directory; the script refuses to mix those measurements.
After interruption, close any old benchmark/mpiexec processes before restarting.

COPY BACK BEFORE LEAVING
Keep the complete code folder, PDC_100_Photos (including dataset_100), and
PDC_100_Results. Copy the results and code snapshot back, preferably on USB/cloud.
Do not upload only screenshots: the CSVs and logs are the experimental evidence.
Do not publish to GitHub until the source, data sizes and repository layout are checked.

ADVANCED
Run_Benchmark.ps1 accepts CodeRoot, DatasetRoot and ResultsRoot for explicit paths.
The default sample count is 5 and matches the supplied OpenMP program.
LimitImages is for a smoke test only; it never generates ALL_TESTS_PASSED.txt.
