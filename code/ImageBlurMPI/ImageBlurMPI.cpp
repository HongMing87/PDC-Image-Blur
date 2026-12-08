#define _CRT_SECURE_NO_WARNINGS

#define STB_IMAGE_IMPLEMENTATION
#include "stb_image.h"

#define STB_IMAGE_WRITE_IMPLEMENTATION
#include "stb_image_write.h"

#include <mpi.h>
#include <iostream>
#include <vector>
#include <climits>

using namespace std;

// Each process calculates its assigned rows.
void boxBlurRows(
    const unsigned char* input,
    unsigned char* output,
    int width, int height, int radius,
    int firstRow, int rowCount)
{
    const int channels = 3;

    for (int localY = 0; localY < rowCount; localY++)
    {
        int y = firstRow + localY;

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
                (static_cast<size_t>(localY) * width + x) * channels;

            output[index] =
                static_cast<unsigned char>(sumR / count);
            output[index + 1] =
                static_cast<unsigned char>(sumG / count);
            output[index + 2] =
                static_cast<unsigned char>(sumB / count);
        }
    }
}

int main(int argc, char* argv[])
{
    MPI_Init(&argc, &argv);

    int rank = 0;
    int processCount = 0;

    MPI_Comm_rank(MPI_COMM_WORLD, &rank);
    MPI_Comm_size(MPI_COMM_WORLD, &processCount);

    const char* inputFile = "input.jpeg";
    const char* outputFile = "output_mpi.png";
    const int channels = 3;
    const int radius = 3;

    // Metadata: success flag, width, height.
    int metadata[3] = { 1, 0, 0 };
    vector<unsigned char> input;

    // Only process 0 reads the image.
    if (rank == 0)
    {
        int originalChannels = 0;

        unsigned char* image = stbi_load(
            inputFile, &metadata[1], &metadata[2],
            &originalChannels, channels
        );

        if (image == nullptr)
        {
            cerr << "Failed to load " << inputFile << endl;
            cerr << "Reason: " << stbi_failure_reason() << endl;
            metadata[0] = 0;
        }
        else
        {
            size_t bytes =
                static_cast<size_t>(metadata[1])
                * metadata[2] * channels;

            // MPI counts in this program use int.
            if (bytes > INT_MAX)
            {
                cerr << "Image is too large for this version." << endl;
                metadata[0] = 0;
            }
            else
            {
                input.assign(image, image + bytes);
            }

            stbi_image_free(image);
        }
    }

    MPI_Bcast(metadata, 3, MPI_INT, 0, MPI_COMM_WORLD);

    if (metadata[0] == 0)
    {
        MPI_Finalize();
        return 1;
    }

    int width = metadata[1];
    int height = metadata[2];

    int imageBytes = static_cast<int>(
        static_cast<size_t>(width) * height * channels
        );

    if (rank != 0)
        input.resize(imageBytes);

    // Divide rows evenly, including any remaining rows.
    int baseRows = height / processCount;
    int extraRows = height % processCount;

    int localRows = baseRows + (rank < extraRows ? 1 : 0);

    int firstRow =
        rank * baseRows + (rank < extraRows ? rank : extraRows);

    int localBytes = localRows * width * channels;

    // Keep a valid buffer even if a process has no assigned rows.
    vector<unsigned char> localOutput(
        localBytes > 0 ? localBytes : 1
    );

    vector<int> counts(processCount);
    vector<int> displacements(processCount);

    int offset = 0;

    for (int p = 0; p < processCount; p++)
    {
        int rows = baseRows + (p < extraRows ? 1 : 0);

        counts[p] = rows * width * channels;
        displacements[p] = offset;
        offset += counts[p];
    }

    vector<unsigned char> output;

    if (rank == 0)
        output.resize(imageBytes);

    MPI_Barrier(MPI_COMM_WORLD);
    double start = MPI_Wtime();

    // All processes receive the input, including boundary neighbours.
    MPI_Bcast(
        input.data(), imageBytes,
        MPI_UNSIGNED_CHAR, 0, MPI_COMM_WORLD
    );

    double computeStart = MPI_Wtime();

    boxBlurRows(
        input.data(), localOutput.data(),
        width, height, radius,
        firstRow, localRows
    );

    double localComputeTime = MPI_Wtime() - computeStart;

    // Gather the completed rows into process 0.
    MPI_Gatherv(
        localOutput.data(), localBytes, MPI_UNSIGNED_CHAR,
        rank == 0 ? output.data() : nullptr,
        counts.data(), displacements.data(),
        MPI_UNSIGNED_CHAR, 0, MPI_COMM_WORLD
    );

    double localTotalTime = MPI_Wtime() - start;

    double maxComputeTime = 0.0;
    double maxTotalTime = 0.0;

    MPI_Reduce(
        &localComputeTime, &maxComputeTime,
        1, MPI_DOUBLE, MPI_MAX, 0, MPI_COMM_WORLD
    );

    MPI_Reduce(
        &localTotalTime, &maxTotalTime,
        1, MPI_DOUBLE, MPI_MAX, 0, MPI_COMM_WORLD
    );

    int saved = 1;

    if (rank == 0)
    {
        saved = stbi_write_png(
            outputFile, width, height, channels,
            output.data(), width * channels
        );

        cout << "Image Blur - MPI Version" << endl;
        cout << "Image size: " << width << " x " << height << endl;
        cout << "Blur window: 7 x 7" << endl;
        cout << "Processes used: " << processCount << endl;
        cout << "Max process computation time: "
            << maxComputeTime << " seconds" << endl;
        cout << "Communication + computation time: "
            << maxTotalTime << " seconds" << endl;

        if (saved)
            cout << "Saved: " << outputFile << endl;
        else
            cerr << "Failed to save output image." << endl;
    }

    MPI_Bcast(&saved, 1, MPI_INT, 0, MPI_COMM_WORLD);

    MPI_Finalize();
    return saved ? 0 : 1;
}