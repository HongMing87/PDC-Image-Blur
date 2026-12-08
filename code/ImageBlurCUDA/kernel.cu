#define _CRT_SECURE_NO_WARNINGS

#define STB_IMAGE_IMPLEMENTATION
#include "stb_image.h"

#define STB_IMAGE_WRITE_IMPLEMENTATION
#include "stb_image_write.h"

#include <cuda_runtime.h>
#include <device_launch_parameters.h>

#include <iostream>
#include <vector>
#include <chrono>
#include <cstdlib>

using namespace std;

// Check CUDA errors.
void checkCuda(cudaError_t result, const char* operation)
{
    if (result != cudaSuccess)
    {
        cerr << operation << " failed: "
            << cudaGetErrorString(result) << endl;
        exit(EXIT_FAILURE);
    }
}

// One GPU thread calculates one output pixel.
__global__ void boxBlurCUDA(
    const unsigned char* input,
    unsigned char* output,
    int width, int height, int radius)
{
    int x = blockIdx.x * blockDim.x + threadIdx.x;
    int y = blockIdx.y * blockDim.y + threadIdx.y;

    if (x >= width || y >= height)
        return;

    const int channels = 3;

    int sumR = 0;
    int sumG = 0;
    int sumB = 0;
    int count = 0;

    for (int dy = -radius; dy <= radius; dy++)
    {
        for (int dx = -radius; dx <= radius; dx++)
        {
            int neighbourY = y + dy;
            int neighbourX = x + dx;

            if (neighbourY >= 0 && neighbourY < height &&
                neighbourX >= 0 && neighbourX < width)
            {
                size_t index =
                    (static_cast<size_t>(neighbourY) * width
                        + neighbourX) * channels;

                sumR += input[index];
                sumG += input[index + 1];
                sumB += input[index + 2];
                count++;
            }
        }
    }

    size_t index =
        (static_cast<size_t>(y) * width + x) * channels;

    output[index] =
        static_cast<unsigned char>(sumR / count);
    output[index + 1] =
        static_cast<unsigned char>(sumG / count);
    output[index + 2] =
        static_cast<unsigned char>(sumB / count);
}

int main()
{
    const char* inputFile = "input.jpeg";
    const char* outputFile = "output_cuda.png";
    const int channels = 3;
    const int radius = 3;

    int width = 0;
    int height = 0;
    int originalChannels = 0;

    unsigned char* image = stbi_load(
        inputFile, &width, &height,
        &originalChannels, channels
    );

    if (image == nullptr)
    {
        cerr << "Failed to load " << inputFile << endl;
        cerr << "Reason: " << stbi_failure_reason() << endl;
        return 1;
    }

    size_t imageSize =
        static_cast<size_t>(width) * height * channels;

    vector<unsigned char> input(image, image + imageSize);
    stbi_image_free(image);

    vector<unsigned char> output(imageSize);

    checkCuda(cudaSetDevice(0), "Select GPU");

    cudaDeviceProp properties;
    checkCuda(
        cudaGetDeviceProperties(&properties, 0),
        "Read GPU information"
    );

    unsigned char* deviceInput = nullptr;
    unsigned char* deviceOutput = nullptr;

    checkCuda(
        cudaMalloc(reinterpret_cast<void**>(&deviceInput), imageSize),
        "Allocate GPU input"
    );

    checkCuda(
        cudaMalloc(reinterpret_cast<void**>(&deviceOutput), imageSize),
        "Allocate GPU output"
    );

    dim3 block(16, 16);
    dim3 grid(
        (width + block.x - 1) / block.x,
        (height + block.y - 1) / block.y
    );

    cudaEvent_t startEvent;
    cudaEvent_t stopEvent;

    checkCuda(cudaEventCreate(&startEvent), "Create start event");
    checkCuda(cudaEventCreate(&stopEvent), "Create stop event");

    // Measures input transfer + kernel + output transfer.
    // Excludes file operations, GPU allocation and event creation.
    auto totalStart = chrono::steady_clock::now();

    checkCuda(
        cudaMemcpy(
            deviceInput, input.data(), imageSize,
            cudaMemcpyHostToDevice
        ),
        "Copy input to GPU"
    );

    checkCuda(cudaEventRecord(startEvent), "Record kernel start");

    boxBlurCUDA << <grid, block >> > (
        deviceInput, deviceOutput,
        width, height, radius
        );

    checkCuda(cudaGetLastError(), "Launch blur kernel");
    checkCuda(cudaEventRecord(stopEvent), "Record kernel stop");
    checkCuda(cudaEventSynchronize(stopEvent), "Wait for kernel");

    float kernelMilliseconds = 0.0f;

    checkCuda(
        cudaEventElapsedTime(
            &kernelMilliseconds, startEvent, stopEvent
        ),
        "Measure kernel time"
    );

    checkCuda(
        cudaMemcpy(
            output.data(), deviceOutput, imageSize,
            cudaMemcpyDeviceToHost
        ),
        "Copy output to CPU"
    );

    auto totalEnd = chrono::steady_clock::now();

    double totalSeconds =
        chrono::duration<double>(totalEnd - totalStart).count();

    checkCuda(cudaEventDestroy(startEvent), "Destroy start event");
    checkCuda(cudaEventDestroy(stopEvent), "Destroy stop event");
    checkCuda(cudaFree(deviceInput), "Free GPU input");
    checkCuda(cudaFree(deviceOutput), "Free GPU output");

    int saved = stbi_write_png(
        outputFile, width, height, channels,
        output.data(), width * channels
    );

    if (saved == 0)
    {
        cerr << "Failed to save " << outputFile << endl;
        return 1;
    }

    cout << "Image Blur - CUDA Version" << endl;
    cout << "GPU: " << properties.name << endl;
    cout << "Image size: " << width << " x " << height << endl;
    cout << "Blur window: 7 x 7" << endl;
    cout << "Block size: 16 x 16 (256 threads)" << endl;
    cout << "Grid size: " << grid.x << " x " << grid.y << endl;
    cout << "Kernel time: "
        << kernelMilliseconds / 1000.0 << " seconds" << endl;
    cout << "Transfer + computation time: "
        << totalSeconds << " seconds" << endl;
    cout << "Saved: " << outputFile << endl;

    return 0;
}