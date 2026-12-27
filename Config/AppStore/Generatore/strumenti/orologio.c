// Orologio finto per le catture: sposta l'ora del processo a FAKE_EPOCH (secondi), poi va avanti da solo.
#include <time.h>
#include <sys/time.h>
#include <stdlib.h>
#include <stdint.h>
#include <mach/mach_time.h>
static int64_t offset_ns = 0;
static int ready = 0;
static void setup(void) {
  if (ready) return;
  ready = 1;
  const char *e = getenv("FAKE_EPOCH");
  if (!e) return;
  struct timespec now; clock_gettime(CLOCK_REALTIME, &now);
  offset_ns = (int64_t)(atof(e) * 1e9) - ((int64_t)now.tv_sec * 1000000000LL + now.tv_nsec);
}
__attribute__((constructor)) static void init(void) { setup(); }
static int my_gettimeofday(struct timeval *tv, void *tz) {
  int r = gettimeofday(tv, tz); setup();
  if (r == 0 && tv) { int64_t us = (int64_t)tv->tv_sec * 1000000LL + tv->tv_usec + offset_ns / 1000; tv->tv_sec = us / 1000000; tv->tv_usec = us % 1000000; }
  return r;
}
static int my_clock_gettime(clockid_t c, struct timespec *ts) {
  int r = clock_gettime(c, ts); setup();
  if (r == 0 && c == CLOCK_REALTIME) { int64_t ns = (int64_t)ts->tv_sec * 1000000000LL + ts->tv_nsec + offset_ns; ts->tv_sec = ns / 1000000000LL; ts->tv_nsec = ns % 1000000000LL; }
  return r;
}
static uint64_t my_clock_gettime_nsec_np(clockid_t c) {
  uint64_t r = clock_gettime_nsec_np(c); setup();
  return c == CLOCK_REALTIME ? r + offset_ns : r;
}
static time_t my_time(time_t *t) {
  setup(); time_t r = time(NULL) + offset_ns / 1000000000LL; if (t) *t = r; return r;
}
#define INTERPOSE(n, o) __attribute__((used, section("__DATA,__interpose"))) static struct { const void *a, *b; } _i_##o = { (const void *)(uintptr_t)&n, (const void *)(uintptr_t)&o };
INTERPOSE(my_gettimeofday, gettimeofday)
INTERPOSE(my_clock_gettime, clock_gettime)
INTERPOSE(my_clock_gettime_nsec_np, clock_gettime_nsec_np)
INTERPOSE(my_time, time)
