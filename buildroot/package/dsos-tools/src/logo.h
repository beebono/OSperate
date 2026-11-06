#ifndef DSOS_LOGO_H
#define DSOS_LOGO_H

#include <stddef.h>
#include <stdint.h>
#include <string.h>

struct logo {
    const uint8_t *data;
    size_t len;
    uint32_t frames, fps, w, h, x, y, bg, fg;
    const uint8_t *frame[1024];
    uint32_t frame_len[1024];
};

static inline uint32_t logo_u16(const uint8_t *p)
{
    return p[0] | (uint32_t)p[1] << 8;
}

static inline uint32_t logo_u32(const uint8_t *p)
{
    return p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24;
}

static inline int logo_open(struct logo *lg, const uint8_t *data, size_t len)
{
    if (len < 24 || memcmp(data, "DSL1", 4))
        return -1;
    lg->data = data;
    lg->len = len;
    lg->frames = logo_u16(data + 4);
    lg->fps = logo_u16(data + 6);
    lg->w = logo_u16(data + 8);
    lg->h = logo_u16(data + 10);
    lg->x = logo_u16(data + 12);
    lg->y = logo_u16(data + 14);
    lg->bg = logo_u32(data + 16);
    lg->fg = logo_u32(data + 20);
    if (lg->frames == 0 || lg->frames > 1024 || lg->fps == 0)
        return -1;
    size_t off = 24;
    for (uint32_t i = 0; i < lg->frames; i++) {
        if (off + 4 > len)
            return -1;
        uint32_t n = logo_u32(data + off);
        off += 4;
        if (off + n > len || n % 2)
            return -1;
        lg->frame[i] = data + off;
        lg->frame_len[i] = n;
        off += n;
    }
    return 0;
}

static inline int logo_blit(const struct logo *lg, uint32_t i, const uint32_t *lut, uint32_t *dst, uint32_t pitch)
{
    if (i >= lg->frames)
        return -1;
    const uint8_t *p = lg->frame[i];
    const uint8_t *end = p + lg->frame_len[i];
    uint32_t col = 0, row = 0;
    while (p < end) {
        uint32_t run = p[0];
        uint32_t v = lut[p[1]];
        p += 2;
        while (run--) {
            if (row >= lg->h)
                return -1;
            dst[row * pitch + col] = v;
            if (++col == lg->w) {
                col = 0;
                row++;
            }
        }
    }
    return row == lg->h && col == 0 ? 0 : -1;
}

static inline uint32_t logo_mix(uint32_t bg, uint32_t fg, uint32_t a)
{
    uint32_t out = 0;
    for (int s = 0; s < 24; s += 8) {
        int b = (bg >> s) & 0xff, f = (fg >> s) & 0xff;
        out |= (uint32_t)(b + (f - b) * (int)a / 255) << s;
    }
    return out;
}

#endif
