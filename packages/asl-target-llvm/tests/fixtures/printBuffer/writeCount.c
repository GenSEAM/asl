/* Test-only write(2) counter for tests/printBufferTest.asl (PRINT-BUFFERED): preloaded into the
 * fixture (DYLD_INSERT_LIBRARIES with an __interpose entry on Darwin, LD_PRELOAD with dlsym
 * RTLD_NEXT elsewhere), it counts write calls on fd 1 and prints "(:writes1 N)" on fd 2 from a
 * destructor, which runs after the program's atexit handlers, so the final flush is counted.
 */
#ifndef __APPLE__
#define _GNU_SOURCE
#include <dlfcn.h>
#endif
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static long writes1;

#ifdef __APPLE__
static ssize_t countWrite(int fd, const void *buf, size_t n) {
  if (fd == 1) writes1++;
  return write(fd, buf, n);
}
__attribute__((used)) static struct { const void *replacement; const void *original; } interposers[]
  __attribute__((section("__DATA,__interpose"))) = { { (const void *)countWrite, (const void *)write } };
static ssize_t rawWrite(int fd, const void *buf, size_t n) { return write(fd, buf, n); }
#else
static ssize_t (*realWrite)(int, const void *, size_t);
static ssize_t rawWrite(int fd, const void *buf, size_t n) {
  if (!realWrite) realWrite = (ssize_t (*)(int, const void *, size_t))dlsym(RTLD_NEXT, "write");
  return realWrite(fd, buf, n);
}
ssize_t write(int fd, const void *buf, size_t n) {
  if (fd == 1) writes1++;
  return rawWrite(fd, buf, n);
}
#endif

__attribute__((destructor)) static void report(void) {
  char line[64];
  int len = snprintf(line, sizeof line, "(:writes1 %ld)\n", writes1);
  if (len > 0) rawWrite(2, line, (size_t)len);
}
