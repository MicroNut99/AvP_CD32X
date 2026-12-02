/* the C library's string.h, as much of it as the test needs (no newlib here) */
#ifndef RT_STRING_H
#define RT_STRING_H
#include <stddef.h>
void *memcpy(void *d, const void *s, size_t n);
void *memmove(void *d, const void *s, size_t n);
void *memset(void *d, int c, size_t n);
#endif
