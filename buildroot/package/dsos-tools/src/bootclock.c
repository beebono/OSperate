#include <stdint.h>
#include <stdio.h>
#include <time.h>

int main(void)
{
    struct timespec b;
    uint64_t count, freq;

    clock_gettime(CLOCK_BOOTTIME, &b);
    __asm__ volatile("isb; mrs %0, cntvct_el0" : "=r"(count));
    __asm__ volatile("mrs %0, cntfrq_el0" : "=r"(freq));
    uint64_t counter_us = count / (freq / 1000000);
    uint64_t boot_us = (uint64_t)b.tv_sec * 1000000 + (uint64_t)b.tv_nsec / 1000;
    printf("kernel_start_us %llu\n", (unsigned long long)(counter_us - boot_us));
    return 0;
}
