# Parallel Image Box Blur

Parallel and Distributed Computing: a 7 x 7 RGB box blur implemented with Serial C++, OpenMP, Microsoft MPI and CUDA.

Group: Liew Wai Keat, Sebastian Sim Shi Hern, Tan Hong Ming.

## Download the tested dataset

1. Download this repository with **Code > Download ZIP**, then extract it completely.
2. Open `datasets` and double-click **RESTORE_DATASET.cmd** on Windows.
3. Wait for **DATASET RESTORED**. The `datasets/dataset_100` folder contains the 100 BMP workload inputs and `manifest.csv`.

The measured dataset is stored as a split ZIP. All numbered `dataset_100.zip.part...` files are required; do not open them individually as ZIP files. Splitting keeps each uploaded part below the GitHub browser per-file limit. The restoration script verifies every part, the combined archive and each extracted image against SHA-256.

`datasets/source_photos.zip` contains the 100 distinct original BSDS500 JPEG photographs. `sources.csv` and `source_commit.txt` identify their upstream URLs and pinned repository revision. `Prepare_Dataset.ps1` can also reproduce resized BMP workloads from those originals; the archive restoration method retrieves the exact measured bytes without depending on a particular resizer version.

The 100 benchmark inputs preserve approximate source aspect ratios and range from 174 bytes to 102,875,190 bytes (102.875 decimal MB). They were resized from 100 different photographs. Small inputs are downsampled and large inputs are upsampled; they are not native high-resolution photographs. This experiment does not claim GB-scale coverage.

## Files

| Folder | Contents |
|---|---|
| `code` | Visual Studio solution, four source projects, stb headers and one shared example input per project |
| `datasets` | Exact measured dataset archive parts, restoration/preparation scripts, original-photo archive and provenance |
| `results` | Individual measurements, means, standard deviations, speedups, environment records and original compact evidence ZIP |
| `scripts` | Batch runner and execution instructions |
| `figures` | Graphs generated from the verified results |

Compiled executables, `.vs`, `x64` build output and bulk output PNGs are excluded. The full output PNG backup is retained separately by the group. `original_evidence.zip` includes the program logs and per-job completion records.

## Build on Windows

Required tools: Visual Studio 2022 with Desktop development with C++, MSVC v143 and a Windows SDK. MPI additionally requires the Microsoft MPI Runtime and SDK. CUDA additionally requires a suitable NVIDIA GPU, driver and CUDA Toolkit Visual Studio integration.

1. Open `code/ImageBlurCUDA.sln` using **File > Open > Project/Solution**.
2. Select **Release / x64**.
3. Build the projects required on the machine. The CUDA project in this tested snapshot uses **CUDA 13.5** build customizations and **compute_89,sm_89**, matching the test RTX 4060 Laptop GPU. Another toolkit/GPU may require corresponding project settings; do not blindly reuse this GPU target on a different architecture.
4. OpenMP must have OpenMP Support enabled. MPI include/library paths must resolve to the installed SDK, with `msmpi.lib` linked for x64.

If Visual Studio cannot load CUDA because its versioned `.props` is absent, the installed Toolkit integration does not match the project. A computer without CUDA can build/run Serial and OpenMP separately; it cannot reproduce the GPU measurements.

## Run individual programs

Right-click Serial, OpenMP or CUDA in Solution Explorer, select **Set as Startup Project**, and press **Ctrl+F5**. Their working directory must contain `input.jpeg`; the supplied projects include an example input. This demonstration input is separate from the 100-image benchmark.

For MPI, build the project, open a terminal in `code/ImageBlurMPI`, and run:

```powershell
mpiexec -n 4 "..\x64\Release\ImageBlurMPI.exe"
```

Outputs are `output_serial.png`, `output_parallel.png`, `output_mpi.png`, and `output_cuda.png` in the working directory. Repeated runs overwrite the same named output.

## Run the full benchmark

1. Restore the dataset and build all four projects in Release/x64 on the **same** computer.
2. Open `scripts/START_RUN.cmd`.
3. First folder selection: select `code`. Second: select `datasets/dataset_100`.
4. Wait for **ALL 100 IMAGE TESTS + WORKER TESTS PASSED**.

The runner creates new results separately and does not overwrite the shipped `results` folder. Existing completed jobs can be resumed with the same binaries, machine, dataset and settings. Changed configurations must use a new output folder. Output PNGs must match the corresponding Serial SHA-256 for each tested input/configuration.

Programs retain their original fixed input filename, `input.jpeg`. The runner supplies an isolated copy of each BMP under that working filename. stb_image detects the format from file contents. Original dataset files and project demonstration inputs are not overwritten.

## Recorded experiment: 8 December 2026

- AMD Ryzen 7 7735HS, 8 physical cores / 16 logical processors; approximately 16 GB RAM.
- NVIDIA GeForce RTX 4060 Laptop GPU, approximately 8 GB VRAM.
- Windows 11 Home Single Language, 64-bit; MSVC v143, Release/x64.
- CUDA Toolkit 13.5.37, NVIDIA driver 591.74; Microsoft MPI launcher 10.1.12498.52.
- 100 inputs x four implementations x five measured samples = **2,000 main measurements**.
- Main configuration: OpenMP 16 CPU threads; MPI four processes; CUDA 16 x 16 threads per block.
- Worker experiment: dataset ID 90, OpenMP/MPI at 1, 2, 4, 8 and 16 workers; five samples each = **50 additional measurements**.

These are separate from the group's earlier school RTX 3070/i7-11700 experiments. Do not mix their samples or hardware descriptions.

### Timing scope

Serial/OpenMP comparison times cover blur computation; MPI includes image broadcast, local computation and gathering; CUDA includes input/output transfers, kernel execution and associated host/timing/synchronisation operations. Loading/saving images, MPI startup and CUDA allocation/setup are excluded. CUDA kernel-only times are retained separately.

OpenMP performs an excluded in-process warm-up and five internal measurements in one launch. Serial, MPI and CUDA each have five separate launches without an explicit in-process warm-up. This procedural difference remains a comparison limitation. All samples are retained. The serial algorithm directly sums each pixel's valid neighbours; speedups are relative to that implementation, not all possible optimized serial filters.

### Results and correctness

`raw_samples.csv` contains 2,050 samples. `summary.csv` contains 400 image-size configurations and 10 worker configurations. Comparison speedup uses the matching image's Serial mean. Worker scaling speedup/efficiency use the corresponding framework's own one-worker mean. GPU-device counts are not equated with CPU worker counts.

All recorded tested outputs matched their Serial references. Mean, sample standard deviation, speedup and efficiency values were recalculated against raw samples and checked against the program logs. The compact evidence omits PNG bytes, so this repository records the checks performed by the runner rather than distributing every output image.

## Dataset source and references

The original photographs come from the [BIDS BSDS500 mirror](https://github.com/BIDS/BSDS500), not from this group's photography. Original source ownership and attribution remain with the dataset creators. Refer to the upstream dataset terms before unrelated redistribution or commercial use. We do not apply a new blanket license to these photographs.

Arbelaez, P., Maire, M., Fowlkes, C., & Malik, J. (2011). Contour detection and hierarchical image segmentation. *IEEE Transactions on Pattern Analysis and Machine Intelligence, 33*(5), 898-916.

- [OpenCV: Smoothing Images](https://docs.opencv.org/4.x/d4/d13/tutorial_py_filtering.html) (background on averaging; implementation uses stb for image I/O, not OpenCV).
- [OpenMP worksharing-loop construct](https://www.openmp.org/spec-html/5.0/openmpsu41.html).
- [Microsoft MPI](https://learn.microsoft.com/en-us/message-passing-interface/microsoft-mpi).
- [NVIDIA CUDA documentation](https://docs.nvidia.com/cuda/).
- [stb image I/O headers](https://github.com/nothings/stb); retain the license text embedded in the supplied headers.

Keep the repository private during preparation. Before submission, ensure the tutor has access to the repository and its data; a private repository URL alone does not grant access.
