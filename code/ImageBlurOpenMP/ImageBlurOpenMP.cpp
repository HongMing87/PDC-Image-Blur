#define _CRT_SECURE_NO_WARNINGS

#define STB_IMAGE_IMPLEMENTATION
#include "stb_image.h"

#define STB_IMAGE_WRITE_IMPLEMENTATION
#include "stb_image_write.h"

#include <iostream>
#include <vector>
#include <chrono>
#include <fstream>
#include <iomanip>
#include <omp.h>

using namespace std;

#ifndef _OPENMP
#error Enable OpenMP Support in Project Properties.
#endif

void boxBlurParallel(
    const unsigned char* input,
    unsigned char* output,
    int width, int height, int radius,
    int& threadsUsed)
{
    const int channels = 3;

#pragma omp parallel
    {
#pragma omp single
        {
            threadsUsed = omp_get_num_threads();
        }

#pragma omp for schedule(static)
        for (int y = 0; y < height; y++)
        {
            for (int x = 0; x < width; x++)
            {
                int sumR = 0;
                int sumG = 0;
                int sumB = 0;
                int count = 0;

                for (int dy = -radius; dy <= radius; dy++)
                {
                    for (int dx = -radius; dx <= radius; dx++)
                    {
                        int ny = y + dy;
                        int nx = x + dx;

                        if (ny >= 0 && ny < height &&
                            nx >= 0 && nx < width)
                        {
                            size_t index =
                                (static_cast<size_t>(ny) * width
                                    + nx) * channels;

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
        }
    }
}

int main()
{
    const int channels = 3;
    const int radius = 3;
    const int runs = 5;

    int width = 0;
    int height = 0;
    int originalChannels = 0;

    unsigned char* image = stbi_load(
        "input.jpeg", &width, &height,
        &originalChannels, channels
    );

    if (!image)
    {
        cerr << "Failed to load input.jpeg: "
            << stbi_failure_reason() << endl;
        return 1;
    }

    size_t bytes =
        static_cast<size_t>(width) * height * channels;

    vector<unsigned char> input(image, image + bytes);
    stbi_image_free(image);

    vector<unsigned char> output(bytes);

    // Keep the team size stable across runs.
    omp_set_dynamic(0);

    int threadsUsed = 0;

    // Warm-up: excluded from the five recorded runs.
    boxBlurParallel(
        input.data(), output.data(),
        width, height, radius, threadsUsed
    );

    ofstream csv("openmp_results.csv");

    if (!csv)
    {
        cerr << "Failed to create openmp_results.csv" << endl;
        return 1;
    }

    csv << "run,width,height,radius,threads,seconds\n";
    csv << fixed << setprecision(9);

    cout << fixed << setprecision(9);
    cout << "Image Blur - OpenMP Version\n";
    cout << "Image size: " << width << " x " << height << "\n";
    cout << "Blur window: 7 x 7\n";
    cout << "Warm-up: 1 run (excluded)\n";

    double total = 0.0;

    for (int run = 1; run <= runs; run++)
    {
        auto start = chrono::steady_clock::now();

        boxBlurParallel(
            input.data(), output.data(),
            width, height, radius, threadsUsed
        );

        auto end = chrono::steady_clock::now();

        double seconds =
            chrono::duration<double>(end - start).count();

        total += seconds;

        cout << "Run " << run
            << " | Threads: " << threadsUsed
            << " | Time: " << seconds << " seconds\n";

        csv << run << ","
            << width << "," << height << "," << radius << ","
            << threadsUsed << "," << seconds << "\n";
    }

    csv.close();

    int saved = stbi_write_png(
        "output_parallel.png",
        width, height, channels,
        output.data(), width * channels
    );

    if (!saved)
    {
        cerr << "Failed to save output_parallel.png" << endl;
        return 1;
    }

    cout << "Average computation time: "
        << total / runs << " seconds\n";
    cout << "Saved: output_parallel.png\n";
    cout << "Saved: openmp_results.csv\n";

    return 0;
}