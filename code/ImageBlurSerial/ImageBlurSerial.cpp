#define _CRT_SECURE_NO_WARNINGS

#define STB_IMAGE_IMPLEMENTATION
#include "stb_image.h"

#define STB_IMAGE_WRITE_IMPLEMENTATION
#include "stb_image_write.h"

#include <iostream>
#include <vector>
#include <chrono>

using namespace std;

// Average only valid neighbouring pixels.
void boxBlurSerial(
    const unsigned char* input,
    unsigned char* output,
    int width, int height, int radius)
{
    const int channels = 3;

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
    }
}

int main()
{
    const char* inputFile = "input.jpeg";
    const char* outputFile = "output_serial.png";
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

    // Time only the blur computation.
    auto start = chrono::steady_clock::now();

    boxBlurSerial(
        input.data(), output.data(),
        width, height, radius
    );

    auto end = chrono::steady_clock::now();

    double seconds =
        chrono::duration<double>(end - start).count();

    int saved = stbi_write_png(
        outputFile, width, height, channels,
        output.data(), width * channels
    );

    if (saved == 0)
    {
        cerr << "Failed to save " << outputFile << endl;
        return 1;
    }

    cout << "Image Blur - Serial Version" << endl;
    cout << "Image size: " << width << " x " << height << endl;
    cout << "Blur window: 7 x 7" << endl;
    cout << "Blur computation time: "
        << seconds << " seconds" << endl;
    cout << "Saved: " << outputFile << endl;

    return 0;
}