#include <cuda_runtime.h>
#include <cstdio>
#include <cstdlib>

static void check(cudaError_t result, const char* operation) {
    if (result == cudaSuccess) return;
    std::fprintf(stderr, "%s: %s\n", operation, cudaGetErrorString(result));
    std::exit(EXIT_FAILURE);
}

__global__ void compute(int* values) {
    const int i = static_cast<int>(threadIdx.x);
    values[i] = i * i + 42;
}

int main() {
    constexpr int count = 128;
    int host[count]{};
    int* device = nullptr;
    cudaDeviceProp properties{};
    check(cudaGetDeviceProperties(&properties, 0), "query CUDA device");
    check(cudaMalloc(&device, sizeof host), "allocate GPU memory");
    compute<<<1, count>>>(device);
    check(cudaGetLastError(), "launch CUDA kernel");
    check(cudaDeviceSynchronize(), "run CUDA kernel");
    check(cudaMemcpy(host, device, sizeof host, cudaMemcpyDeviceToHost), "copy results from GPU");
    check(cudaFree(device), "free GPU memory");
    for (int i = 0; i < count; ++i) {
        if (host[i] != i * i + 42) {
            std::fprintf(stderr, "invalid CUDA result at index %d\n", i);
            return EXIT_FAILURE;
        }
    }
    std::printf("CUDA kernel and GPU memory verified on %s (SM %d.%d)\n",
                properties.name, properties.major, properties.minor);
}
