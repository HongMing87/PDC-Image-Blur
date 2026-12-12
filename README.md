# Parallel Image Box Blur

A 7×7 RGB box blur implemented using Serial C++, OpenMP, Microsoft MPI and CUDA.

**Group:** Liew Wai Keat, Sebastian Sim Shi Hern and Tan Hong Ming.

The project compares execution time, speedup and worker scaling, while checking that parallel outputs match Serial.

## 1. Find What You Need

| Item | Location |
|---|---|
| Source code and Visual Studio solution | `code/` |
| Recorded measurements and evidence | `results/` |
| Performance graphs | `figures/` |
| Download, benchmark and plotting scripts | `scripts/` |
| Dataset restoration entry point | `RESTORE_DATASET.cmd` in the repository root |

## 2. Download and Restore the Dataset

1. Select **Code → Download ZIP**.
2. Extract the entire ZIP before running anything.
3. Open the extracted repository folder.
4. Double-click **RESTORE_DATASET.cmd**.
5. Wait for **DATASET RESTORED**.

The script combines all 15 archive parts, extracts the dataset and verifies its SHA-256 hashes.

After restoration, `dataset_100/` contains the 100 BMP test images and `manifest.csv`.

**Keep all files from `dataset_100.zip.part001` through `part015` together. Do not open individual parts as ZIP files.**

## 3. About the Images

We selected 100 distinct photographs from the publicly available [BSDS500 dataset](https://github.com/BIDS/BSDS500).

Each photograph was resized to a different benchmark resolution. The prepared input files range from **174 bytes to 102,875,190 bytes**, approximately **102.875 MB**.

Large workloads were created by enlarging the original photographs. They are not native high-resolution photographs, and this experiment does not cover GB-scale inputs.

All four implementations process the same set of test images.

### Dataset File Guide

| File or folder | Purpose |
|---|---|
| `source_photos.zip` | The 100 original JPEG photographs |
| `dataset_100.zip.part001`–`part015` | The prepared benchmark dataset, compressed and split into 15 parts |
| `dataset_100/` | The restored benchmark images; created by the restoration script |
| `RESTORE_DATASET.cmd` | Double-click entry point for Windows |
| `Restore_Dataset.ps1` | Combines, extracts and verifies the prepared dataset |
| `Prepare_Dataset.ps1` | Recreates resized workloads from the original photographs |
| `sources.csv` | Original image sources |
| `source_commit.txt` | Fixed revision of the source repository |
| `parts_manifest.json` | Expected archive-part sizes and SHA-256 hashes |

For the exact measured image bytes, use **RESTORE_DATASET.cmd**. Recreating images with a different resizer version may produce different bytes.

## 4. Build the Programs

### Requirements

- Visual Studio 2022 with **Desktop development with C++**, MSVC v143 and a Windows SDK.
- Microsoft MPI Runtime and SDK for MPI.
- A compatible NVIDIA GPU, driver and CUDA Toolkit integration for CUDA.

### Steps

1. Open `code/ImageBlurCUDA.sln` in Visual Studio.
2. Select **Release / x64**.
3. Build the projects required for your computer.

The tested CUDA project uses **CUDA 13.5** build customizations and **compute_89,sm_89**, matching the test RTX 4060 Laptop GPU. Other toolkit versions or GPU architectures may require corresponding project changes.

OpenMP support must be enabled. MPI must resolve its SDK include/library paths and link `msmpi.lib` for x64.

Serial and OpenMP can be built separately on a computer without CUDA.

## 5. Run a Single-Image Demo

For Serial, OpenMP or CUDA:

1. Right-click the project in Solution Explorer.
2. Select **Set as Startup Project**.
3. Press **Ctrl+F5**.

The working directory must contain `input.jpeg`. The supplied projects include a demonstration image, separate from the benchmark dataset.

For MPI, build the project and run this command from `code/ImageBlurMPI`:

```powershell
mpiexec -n 4 "..\x64\Release\ImageBlurMPI.exe"
```

### Output Files

| Implementation | Output |
|---|---|
| Serial | `output_serial.png` |
| OpenMP | `output_parallel.png` |
| MPI | `output_mpi.png` |
| CUDA | `output_cuda.png` |

Repeated runs overwrite the corresponding output file.

## 6. Run the Automated Benchmark

Build all four projects in **Release / x64** on the same computer before running the full benchmark.

### With a Restored Dataset

1. Open `scripts/START_RUN.cmd`.
2. For the code folder, select `code/`.
3. For the dataset folder, select the restored `dataset_100/`.
4. Wait for **ALL 100 IMAGE TESTS + WORKER TESTS PASSED**.

### With Automatic Dataset Downloading

- `scripts/DOWNLOAD_DATASET.cmd` downloads and verifies the dataset.
- `scripts/START_ONLINE_TEST.cmd` combines downloading, verification, benchmarking and graph generation.
- See `scripts/ONLINE_README.md` for instructions.

New benchmark runs save results separately from the supplied `results/` folder. Resume completed jobs only with the same binaries, hardware, dataset and settings.

The runner feeds each external image to the programs automatically. It supplies an isolated copy under the programs’ fixed input name, `input.jpeg`. The image library detects BMP content regardless of that filename.

## 7. Recorded Experiment

The supplied results were recorded on **8 December 2026**.

| Item | Configuration |
|---|---|
| CPU | AMD Ryzen 7 7735HS |
| CPU cores | 8 physical cores / 16 logical processors |
| RAM | Approximately 16 GB |
| GPU | NVIDIA GeForce RTX 4060 Laptop GPU, approximately 8 GB VRAM |
| Operating system | Windows 11 Home Single Language, 64-bit |
| Build | Visual Studio 2022, MSVC v143, Release / x64 |
| CUDA Toolkit | 13.5.37 |
| NVIDIA driver | 591.74 |
| Microsoft MPI launcher | 10.1.12498.52 |

### Image-Size Experiment

- 100 images × 4 implementations × 5 samples = **2,000 measurements**.
- OpenMP: **16 threads**.
- MPI: **4 processes**, tested on one computer.
- CUDA: **16×16 threads per block**.

### Worker-Count Experiment

- One fixed image: **3607×2407 pixels**, dataset ID 90.
- OpenMP and MPI: **1, 2, 4, 8 and 16 workers**.
- Five samples per configuration = **50 additional measurements**.

These results are separate from the group’s earlier experiments on other hardware.

## 8. Timing and Correctness

| Implementation | Measured interval |
|---|---|
| Serial | Blur computation |
| OpenMP | Blur computation |
| MPI | Input broadcast, local computation and output gathering |
| CUDA | CPU–GPU transfers, kernel execution and associated timing/synchronisation operations |

Image loading and saving, MPI startup, and CUDA allocation/setup are excluded. CUDA kernel-only times are recorded separately.

OpenMP performs one excluded in-process warm-up followed by five measurements. Serial, MPI and CUDA use five separate launches without an explicit in-process warm-up. This difference is a comparison limitation.

For each tested input and configuration, the runner compares output SHA-256 hashes against the corresponding Serial output. All recorded comparisons matched.

### Result Files

- `results/raw_samples.csv`: **2,050 measured samples**.
- `results/summary.csv`: **400 image-size configurations and 10 worker configurations**.
- `figures/`: execution-time, speedup, scaling and efficiency graphs.
- `results/original_evidence.zip`: program logs and per-job completion records.

Comparison speedup uses the matching image’s Serial mean. Worker scaling uses each framework’s own one-worker mean.

Speedups are relative to this project’s direct Serial implementation, rather than every possible optimized serial blur algorithm.

The compact evidence excludes output PNG bytes. The full output-image backup is retained separately by the group.

## 9. References and Attribution

Original photographs belong to the BSDS500 dataset creators. Source URLs and the pinned source revision are recorded in the repository. Refer to the upstream dataset terms; this project does not apply a new blanket licence to the photographs.

Arbelaez, P., Maire, M., Fowlkes, C., & Malik, J. (2011). Contour detection and hierarchical image segmentation. *IEEE Transactions on Pattern Analysis and Machine Intelligence, 33*(5), 898–916.

- [BSDS500 mirror](https://github.com/BIDS/BSDS500)
- [OpenCV: Smoothing Images](https://docs.opencv.org/4.x/d4/d13/tutorial_py_filtering.html) — background on averaging; image I/O in this project uses stb.
- [OpenMP: Worksharing-Loop Construct](https://www.openmp.org/spec-html/5.0/openmpsu41.html)
- [Microsoft MPI](https://learn.microsoft.com/en-us/message-passing-interface/microsoft-mpi)
- [NVIDIA CUDA Documentation](https://docs.nvidia.com/cuda/)
- [stb image I/O headers](https://github.com/nothings/stb) — licence text is retained in the supplied headers.
