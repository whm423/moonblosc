/* Independent single-thread C-Blosc worker for the same synthetic arrays. */
#ifndef _WIN32
#define _POSIX_C_SOURCE 200809L
#include <time.h>
#else
#include <windows.h>
#endif
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <blosc.h>

enum { N = 2097152, BLOCK = 65536, RANGE = 4096, START = 8192 };
static unsigned char raw[N], packed[N + 16], restored[N];

static double now_us(void) {
#ifdef _WIN32
  LARGE_INTEGER f, t;
  QueryPerformanceFrequency(&f);
  QueryPerformanceCounter(&t);
  return 1e6 * (double)t.QuadPart / f.QuadPart;
#else
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return t.tv_sec * 1e6 + t.tv_nsec / 1000.0;
#endif
}

static uint32_t generate(const char *kind) {
  uint32_t x = 423, hash = 2166136261u;
  for (uint32_t i = 0; i < N; i += 4) {
    uint32_t v = i/4;
    if (!strcmp(kind, "constant")) v = 0;
    if (!strcmp(kind, "noise")) {
      x ^= x << 13;
      x ^= x >> 17;
      x ^= x << 5;
      v = x;
    }
    if (!strcmp(kind, "f32")) v += 0x3f800000u;
    if (!strcmp(kind, "f64")) v = i%8 ? 0x3ff00000u : i/8;
    for (int j = 0; j < 4; j++) {
      raw[i+j] = (unsigned char)(v >> (8*j));
      hash = (hash ^ raw[i+j]) * 16777619u;
    }
  }
  return hash;
}

static int run(int op, int width, int filter) {
  if (!op) return blosc_compress_ctx(5, filter, width, N, raw, packed,
                                     sizeof(packed), "lz4", BLOCK, 1);
  if (op == 1) return blosc_decompress_ctx(packed, restored, N, 1);
  return blosc_getitem(packed, START/width, RANGE/width, restored);
}

int main(int argc, char **argv) {
  if (argc != 3 || strcmp(blosc_get_version_string(), "1.21.7")) return 1;
  int width = !strcmp(argv[1], "f64") ? 8 : 4;
  int filter = !strcmp(argv[2], "none") ? 0 : !strcmp(argv[2], "bits") ? 2 : 1;
  uint32_t hash = generate(argv[1]);
  blosc_set_splitmode(BLOSC_NEVER_SPLIT);
  int n = run(0, width, filter);
  if (n <= 0 || run(1, width, filter) != N || memcmp(raw, restored, N) ||
      run(2, width, filter) != RANGE || memcmp(raw+START, restored, RANGE)) return 2;
  printf("%u %d\n", hash, n);
  for (int trial = 0; trial < 5; trial++) {
    for (int op = 0; op < 3; op++) {
      int loops = op == 2 ? 40 : 3;
      int sum = 0;
      double t = now_us();
      for (int i = 0; i < loops; i++) {
        int got = run(op, width, filter);
        if (got != (op == 0 ? n : op == 1 ? N : RANGE)) return 3;
        sum += (op ? restored : packed)[i % got];
      }
      printf("%.6f %d\n", (now_us()-t)/loops, sum);
    }
  }
  return 0;
}
