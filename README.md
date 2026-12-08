# Parallel Image Box Blur

A Parallel and Distributed Computing project implementing a 7 × 7 RGB box blur using Serial C++, OpenMP, Microsoft MPI and CUDA.

Group: Liew Wai Keat, Sebastian Sim Shi Hern, Tan Hong Ming.

## Download and restore the dataset

1. Click **Code > Download ZIP**.
2. Extract the entire ZIP. Do not run scripts directly inside the ZIP.
3. Open the extracted repository folder and double-click **RESTORE_DATASET.cmd**.
4. Wait for this message:

   ```text
   DATASET RESTORED: 100 images, all hashes match the measured inputs.
   ```

5. The restored `dataset_100` folder contains the 100 BMP benchmark inputs and `manifest.csv`.

The restoration scripts and dataset archive parts are located at the repository root, alongside this README.

All 15 files, from `dataset_100.zip.part001` to `dataset_100.zip.part015`, are required. Do not extract the parts individually. The restoration script joins them, checks the archive SHA-256, extracts the images and verifies every image against the measured input hashes.

Allow approximately 1.2 GB of additional free space during restoration for the temporary combined archive and extracted images. The temporary combined archive is removed after successful verification.

`source_photos.zip` contains the 100 distinct original BSDS500 JPEG photographs. `sources.csv` and `source_commit.txt` record their upstream URLs and pinned repository revision.

`Prepare_Dataset.ps1` can reproduce the resized BMP workloads from the original photographs. Use `RESTORE_DATASET.cmd` to retrieve the exact image bytes used in the recorded benchmark.

The benchmark inputs range from 174 bytes to 102,875,190 bytes (102.875 decimal MB). Each input was resized from a different photograph, preserving its approximate aspect ratio. Smaller inputs were downsampled and larger inputs were upsampled. The larger inputs are not native high-resolution photographs. No GB-scale inputs were tested.

## Repository contents

| Location | Contents |
|---|---|
| `code/` | Visual Studio solution, four source projects, stb headers and example inputs |
| Repository root | Dataset archive parts, restoration and preparation scripts, original-photo archive and source records |
| `results/` | Raw measurements, summary statistics, hardware records and compact test evidence |
| `scripts/` | Benchmark runner and graph-generation script |
| `figures/` | Execution-time, speedup, worker-scaling and efficiency graphs |
| `dataset_100/` | Created locally when the dataset is restored |

Compiled executables, Visual Studio caches, build outputs and bulk output PNGs are excluded. The group retains the full output-image backup separately.

`results/original_evidence.zip` contains the program logs and per-job completion records.

## Build on Windows

Required tools:

- Visual Studio 2022 with **Desktop development with C++**, MSVC v143 and a Windows SDK.
- Microsoft MPI Runtime and SDK for the MPI project.
- A compatible NVIDIA GPU, driver and CUDA Toolkit with Visual Studio integration for the CUDA project.

Build steps:

1. Open `code/ImageBlurCUDA.sln` through **File > Open > Project/Solution** in Visual Studio.
2. Select **Release / x64**.
3. Build the required projects.
4. Ensure OpenMP Support is enabled for the OpenMP project.
5. Ensure the MPI include and library paths point to the installed Microsoft MPI SDK, with `msmpi.lib` linked for x64.

The tested CUDA project uses **CUDA 13.5** build customizations and **compute_89,sm_89**, matching the RTX 4060 Laptop GPU used for testing. Other toolkit versions or GPU architectures may require corresponding project-setting changes.

If the CUDA project cannot load because a versioned `.props` file is missing, check that the installed CUDA Toolkit and Visual Studio integration match the project settings.

A computer without CUDA can build and run the CPU projects when their dependencies are installed.

## Run individual programs

For Serial, OpenMP or CUDA:

1. Right-click the project in Solution Explorer.
2. Select **Set as Startup Project**.
3. Press **Ctrl+F5**.

The program's working directory must contain `input.jpeg`. Each project includes an example input, separate from the 100-image benchmark.

For MPI, build the project, open a terminal in `code/ImageBlurMPI`, and run:

```powershell
mpiexec -n 4 "..\x64\Release\ImageBlurMPI.exe"
```

The programs save these outputs in their working directories:

- Serial: `output_serial.png`
- OpenMP: `output_parallel.png`
- MPI: `output_mpi.png`
- CUDA: `output_cuda.png`

Repeated runs overwrite the corresponding output file.

## Run the full benchmark

1. Restore the dataset.
2. Build all four projects in **Release / x64** on the same computer.
3. Double-click `scripts/START_RUN.cmd`.
4. For the first folder selection, select the repository's `code` folder.
5. For the second folder selection, select the restored `dataset_100` folder at the repository root.
6. Wait for **ALL 100 IMAGE TESTS + WORKER TESTS PASSED**.

The runner creates a separate results folder and does not overwrite the supplied `results` folder.

Completed jobs can be resumed using the same binaries, computer, dataset and settings. Use a new output folder when these change.

Each tested output must match the corresponding Serial output's SHA-256.

The programs use the fixed input filename `input.jpeg`. The runner copies each BMP into an isolated working directory under that filename. stb_image detects the image format from its contents. The original dataset files and project example inputs are not overwritten.

## Recorded experiment: 8 December 2026

| Item | Configuration |
|---|---|
| CPU | AMD Ryzen 7 7735HS |
| CPU cores | 8 physical cores, 16 logical processors |
| RAM | Approximately 16 GB |
| GPU | NVIDIA GeForce RTX 4060 Laptop GPU |
| GPU memory | Approximately 8 GB |
| Operating system | Windows 11 Home Single Language, 64-bit |
| Build | MSVC v143, Release / x64 |
| CUDA Toolkit | 13.5.37 |
| NVIDIA driver | 591.74 |
| Microsoft MPI launcher | 10.1.12498.52 |

### Image-size experiment

- 100 different image inputs.
- Four implementations: Serial, OpenMP, MPI and CUDA.
- Five measured samples per configuration.
- **2,000 main measurements** in total.
- OpenMP: 16 CPU threads.
- MPI: 4 processes.
- CUDA: 16 × 16 threads per block.

### Worker-count experiment

- Fixed dataset image ID 90, measuring 3607 × 2407 pixels.
- OpenMP and MPI tested with 1, 2, 4, 8 and 16 workers.
- Five measured samples per configuration.
- **50 additional measurements** in total.

These results are separate from the group's earlier school-computer experiments using an Intel Core i7-11700 and RTX 3070. The measurements from the two computers are not combined.

## Timing scope

| Implementation | Comparison timing |
|---|---|
| Serial | Blur computation |
| OpenMP | Blur computation |
| MPI | Image broadcast, local computation and gathering |
| CUDA | Host-to-device transfer, kernel execution, device-to-host transfer and associated timing/synchronisation operations |

Image loading and saving, MPI startup and CUDA allocation/setup are excluded. CUDA kernel-only measurements are also retained separately.

OpenMP performs one excluded in-process warm-up followed by five internal measurements. Serial, MPI and CUDA each use five separate launches without an explicit in-process warm-up. This difference is a limitation of the comparison.

All measured samples are retained. The Serial implementation directly sums each pixel's valid neighbours. Reported speedups are relative to this implementation.

## Results and correctness

`results/raw_samples.csv` contains **2,050 samples**.

`results/summary.csv` contains:

- 400 configurations from the image-size experiment.
- 10 configurations from the worker-count experiment.

Comparison speedup uses the Serial mean for the same image. Worker scaling speedup uses each framework's own one-worker mean. Worker efficiency is scaling speedup divided by worker count.

GPU-device counts are not treated as equivalent to CPU thread or process counts.

All recorded tested outputs matched their Serial references. Summary means, sample standard deviations, speedups and efficiencies were recalculated from the raw samples and checked against the program logs.

The compact evidence does not include the output PNG bytes. It contains the runner's verification records and program logs; the full output-image backup is retained separately.

### Graphs

#### Execution time

![Execution time across 100 image inputs](figures/01_execution_time.png)

#### Speedup relative to Serial

![Speedup relative to Serial across 100 image inputs](figures/02_speedup.png)

#### Worker scaling

![OpenMP and MPI worker scaling](figures/03_worker_scaling.png)

#### Worker efficiency

![OpenMP and MPI worker efficiency](figures/04_efficiency.png)

## Dataset source and references

The original photographs were obtained from the [BIDS BSDS500 mirror](https://github.com/BIDS/BSDS500). The photographs were not taken by this group. Dataset ownership and attribution remain with the original creators. Refer to the upstream dataset terms for further use.

Arbelaez, P., Maire, M., Fowlkes, C., & Malik, J. (2011). Contour detection and hierarchical image segmentation. *IEEE Transactions on Pattern Analysis and Machine Intelligence, 33*(5), 898–916.

Additional technical references:

- [OpenCV: Smoothing Images](https://docs.opencv.org/4.x/d4/d13/tutorial_py_filtering.html) — background on averaging filters. This project uses stb for image I/O, not OpenCV.
- [OpenMP worksharing-loop construct](https://www.openmp.org/spec-html/5.0/openmpsu41.html).
- [Microsoft MPI](https://learn.microsoft.com/en-us/message-passing-interface/microsoft-mpi).
- [NVIDIA CUDA documentation](https://docs.nvidia.com/cuda/).
- [stb image I/O headers](https://github.com/nothings/stb). License text is retained in the supplied headers.

## Repository access

Before submission, ensure that the tutor can access this repository and download its files. A private repository link alone does not grant access.
