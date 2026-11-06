#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "logo.h"

int main(int argc, char **argv)
{
    FILE *f = fopen(argv[1], "rb");
    if (!f)
        return 2;
    static uint8_t buf[4 << 20];
    size_t n = fread(buf, 1, sizeof buf, f);
    fclose(f);
    struct logo lg;
    if (logo_open(&lg, buf, n))
        return 3;
    uint32_t lut[256];
    for (int i = 0; i < 256; i++)
        lut[i] = i;
    uint32_t pitch = lg.w + 7;
    uint32_t *dst = calloc((size_t)pitch * lg.h, 4);
    for (int i = 1; i < argc - 1; i++) {
        int fi = atoi(argv[i + 1]);
        if (logo_blit(&lg, fi, lut, dst, pitch))
            return 4;
        unsigned long long sum = 0;
        for (uint32_t y = 0; y < lg.h; y++)
            for (uint32_t x = 0; x < lg.w; x++)
                sum += dst[y * pitch + x];
        printf("%d %llu\n", fi, sum);
    }
    printf("frames %u fps %u w %u h %u x %u y %u bg %06x fg %06x\n", lg.frames, lg.fps, lg.w, lg.h, lg.x, lg.y, lg.bg, lg.fg);
    return 0;
}
