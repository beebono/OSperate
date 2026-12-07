#include <fcntl.h>
#include <poll.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#include <xf86drm.h>
#include <xf86drmMode.h>
#include <stdlib.h>
#include "logo.h"

static uint32_t prop_id(int fd, uint32_t obj, uint32_t type, const char *name)
{
    drmModeObjectProperties *props = drmModeObjectGetProperties(fd, obj, type);
    uint32_t id = 0;
    for (uint32_t i = 0; props && i < props->count_props && !id; i++) {
        drmModePropertyRes *p = drmModeGetProperty(fd, props->props[i]);
        if (p && strcmp(p->name, name) == 0)
            id = p->prop_id;
        drmModeFreeProperty(p);
    }
    drmModeFreeObjectProperties(props);
    return id;
}

static uint64_t prop_value(int fd, uint32_t obj, uint32_t type, const char *name)
{
    drmModeObjectProperties *props = drmModeObjectGetProperties(fd, obj, type);
    uint64_t v = 0;
    for (uint32_t i = 0; props && i < props->count_props; i++) {
        drmModePropertyRes *p = drmModeGetProperty(fd, props->props[i]);
        if (p && strcmp(p->name, name) == 0)
            v = props->prop_values[i];
        drmModeFreeProperty(p);
    }
    drmModeFreeObjectProperties(props);
    return v;
}

static int crtc_index(drmModeRes *res, drmModeConnector *conn, int fd, uint32_t taken)
{
    for (int e = 0; e < conn->count_encoders; e++) {
        drmModeEncoder *enc = drmModeGetEncoder(fd, conn->encoders[e]);
        if (!enc)
            continue;
        uint32_t possible = enc->possible_crtcs;
        drmModeFreeEncoder(enc);
        for (int c = 0; c < res->count_crtcs; c++)
            if ((possible & (1u << c)) && !(taken & (1u << c)))
                return c;
    }
    return -1;
}

static uint32_t primary_plane(int fd, int crtc_idx)
{
    drmModePlaneRes *planes = drmModeGetPlaneResources(fd);
    uint32_t found = 0;
    for (uint32_t i = 0; planes && i < planes->count_planes && !found; i++) {
        drmModePlane *pl = drmModeGetPlane(fd, planes->planes[i]);
        if (pl && (pl->possible_crtcs & (1u << crtc_idx)) &&
            prop_value(fd, pl->plane_id, DRM_MODE_OBJECT_PLANE, "type") == DRM_PLANE_TYPE_PRIMARY)
            found = pl->plane_id;
        drmModeFreePlane(pl);
    }
    drmModeFreePlaneResources(planes);
    return found;
}

struct panel {
    uint32_t crtc, plane, fb_prop;
    uint32_t fb[2];
    uint32_t *px[2];
    uint32_t pitch, w, h;
    int nbuf;
};

static int make_buffer(int fd, struct panel *pn, int i)
{
    struct drm_mode_create_dumb create = { .width = pn->w, .height = pn->h, .bpp = 32 };
    if (drmIoctl(fd, DRM_IOCTL_MODE_CREATE_DUMB, &create))
        return -1;
    if (drmModeAddFB(fd, create.width, create.height, 24, 32, create.pitch, create.handle, &pn->fb[i]))
        return -1;
    struct drm_mode_map_dumb map = { .handle = create.handle };
    if (drmIoctl(fd, DRM_IOCTL_MODE_MAP_DUMB, &map))
        return -1;
    pn->px[i] = mmap(0, create.size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, map.offset);
    if (pn->px[i] == MAP_FAILED)
        return -1;
    pn->pitch = create.pitch / 4;
    return 0;
}

static void fill(struct panel *pn, int i, uint32_t color)
{
    for (uint32_t y = 0; y < pn->h; y++)
        for (uint32_t x = 0; x < pn->w; x++)
            pn->px[i][y * pn->pitch + x] = color;
}

static void draw_logo(struct panel *pn, int i, const struct logo *lg, const uint32_t *lut, uint32_t frame)
{
    logo_blit(lg, frame, lut, pn->px[i] + lg->y * pn->pitch + lg->x, pn->pitch);
}

static int light(int fd, drmModeRes *res, drmModeConnector *conn, struct panel *pn, int nbuf, uint32_t bg,
                 const struct logo *lg, const uint32_t *lut, uint32_t *taken, int *pending)
{
    if (conn->connection != DRM_MODE_CONNECTED || conn->count_modes == 0)
        return -1;
    drmModeModeInfo *mode = &conn->modes[0];
    for (int i = 0; i < conn->count_modes; i++)
        if (conn->modes[i].type & DRM_MODE_TYPE_PREFERRED)
            mode = &conn->modes[i];

    int ci = crtc_index(res, conn, fd, *taken);
    if (ci < 0)
        return -1;
    pn->crtc = res->crtcs[ci];
    pn->plane = primary_plane(fd, ci);
    if (!pn->plane)
        return -1;
    pn->w = mode->hdisplay;
    pn->h = mode->vdisplay;
    pn->nbuf = nbuf;
    for (int i = 0; i < nbuf; i++) {
        if (make_buffer(fd, pn, i))
            return -1;
        fill(pn, i, bg);
    }
    if (lg && lg->x + lg->w <= pn->w && lg->y + lg->h <= pn->h)
        draw_logo(pn, 0, lg, lut, 0);
    pn->fb_prop = prop_id(fd, pn->plane, DRM_MODE_OBJECT_PLANE, "FB_ID");

    uint32_t blob;
    if (drmModeCreatePropertyBlob(fd, mode, sizeof *mode, &blob))
        return -1;

    drmModeAtomicReq *req = drmModeAtomicAlloc();
    uint32_t w = pn->w, h = pn->h, crtc = pn->crtc, plane = pn->plane;
    drmModeAtomicAddProperty(req, conn->connector_id, prop_id(fd, conn->connector_id, DRM_MODE_OBJECT_CONNECTOR, "CRTC_ID"), crtc);
    drmModeAtomicAddProperty(req, crtc, prop_id(fd, crtc, DRM_MODE_OBJECT_CRTC, "MODE_ID"), blob);
    drmModeAtomicAddProperty(req, crtc, prop_id(fd, crtc, DRM_MODE_OBJECT_CRTC, "ACTIVE"), 1);
    drmModeAtomicAddProperty(req, plane, pn->fb_prop, pn->fb[0]);
    drmModeAtomicAddProperty(req, plane, prop_id(fd, plane, DRM_MODE_OBJECT_PLANE, "CRTC_ID"), crtc);
    drmModeAtomicAddProperty(req, plane, prop_id(fd, plane, DRM_MODE_OBJECT_PLANE, "SRC_X"), 0);
    drmModeAtomicAddProperty(req, plane, prop_id(fd, plane, DRM_MODE_OBJECT_PLANE, "SRC_Y"), 0);
    drmModeAtomicAddProperty(req, plane, prop_id(fd, plane, DRM_MODE_OBJECT_PLANE, "SRC_W"), (uint64_t)w << 16);
    drmModeAtomicAddProperty(req, plane, prop_id(fd, plane, DRM_MODE_OBJECT_PLANE, "SRC_H"), (uint64_t)h << 16);
    drmModeAtomicAddProperty(req, plane, prop_id(fd, plane, DRM_MODE_OBJECT_PLANE, "CRTC_X"), 0);
    drmModeAtomicAddProperty(req, plane, prop_id(fd, plane, DRM_MODE_OBJECT_PLANE, "CRTC_Y"), 0);
    drmModeAtomicAddProperty(req, plane, prop_id(fd, plane, DRM_MODE_OBJECT_PLANE, "CRTC_W"), w);
    drmModeAtomicAddProperty(req, plane, prop_id(fd, plane, DRM_MODE_OBJECT_PLANE, "CRTC_H"), h);
    int r = drmModeAtomicCommit(fd, req,
        DRM_MODE_ATOMIC_ALLOW_MODESET | DRM_MODE_ATOMIC_NONBLOCK | DRM_MODE_PAGE_FLIP_EVENT, pending);
    drmModeAtomicFree(req);
    if (r)
        return -1;
    *taken |= 1u << ci;
    return 0;
}

static void done(int fd, unsigned int seq, unsigned int sec, unsigned int usec, unsigned int crtc, void *data)
{
    (void)fd; (void)seq; (void)sec; (void)usec; (void)crtc;
    (*(int *)data)--;
}

static void wait_events(int fd, int *pending)
{
    drmEventContext ev = { .version = 3, .page_flip_handler2 = done };
    struct pollfd p = { .fd = fd, .events = POLLIN };
    while (*pending > 0 && poll(&p, 1, 5000) > 0)
        drmHandleEvent(fd, &ev);
}

static void animate(int fd, struct panel *pn, const struct logo *lg, const uint32_t *lut)
{
    for (uint32_t f = 1; f < lg->frames; f++) {
        int b = f % 2;
        draw_logo(pn, b, lg, lut, f);
        int pending = 1;
        drmModeAtomicReq *req = drmModeAtomicAlloc();
        drmModeAtomicAddProperty(req, pn->plane, pn->fb_prop, pn->fb[b]);
        int r = drmModeAtomicCommit(fd, req, DRM_MODE_ATOMIC_NONBLOCK | DRM_MODE_PAGE_FLIP_EVENT, &pending);
        drmModeAtomicFree(req);
        if (r)
            return;
        wait_events(fd, &pending);
    }
}

static uint8_t *read_file(const char *path, size_t *len)
{
    int f = open(path, O_RDONLY | O_CLOEXEC);
    if (f < 0)
        return NULL;
    off_t n = lseek(f, 0, SEEK_END);
    uint8_t *buf = n > 0 ? malloc(n) : NULL;
    if (buf && pread(f, buf, n, 0) != n) {
        free(buf);
        buf = NULL;
    }
    close(f);
    *len = buf ? (size_t)n : 0;
    return buf;
}

int main(void)
{
    int fd = open("/dev/dri/card0", O_RDWR | O_CLOEXEC);
    if (fd < 0) {
        perror("dsos-panels: /dev/dri/card0");
        return 1;
    }
    if (drmSetClientCap(fd, DRM_CLIENT_CAP_ATOMIC, 1)) {
        fprintf(stderr, "dsos-panels: no atomic modesetting\n");
        return 1;
    }
    drmModeRes *res = drmModeGetResources(fd);
    if (!res) {
        fprintf(stderr, "dsos-panels: no DRM resources\n");
        return 1;
    }

    static struct logo logo;
    static uint32_t lut[256];
    struct logo *lg = NULL;
    uint32_t bg = 0x000000;   // no logo (OSperate ships none): black, as DSperate's first frames are
    size_t len;
    uint8_t *data = read_file("/usr/share/dsos/bootlogo.dsl", &len);
    if (data && logo_open(&logo, data, len) == 0) {
        lg = &logo;
        bg = lg->bg;
        for (int a = 0; a < 256; a++)
            lut[a] = logo_mix(lg->bg, lg->fg, a);
    } else if (data) {
        fprintf(stderr, "dsos-panels: bad boot logo\n");
    }

    struct panel top = { 0 }, bottom = { 0 };
    int lit = 0;
    int top_lit = 0;
    int pending = 0;
    uint32_t taken = 0;
    for (int i = 0; i < res->count_connectors; i++) {
        drmModeConnector *conn = drmModeGetConnector(fd, res->connectors[i]);
        if (!conn)
            continue;
        char name[32];
        snprintf(name, sizeof name, "%s-%u", drmModeGetConnectorTypeName(conn->connector_type), conn->connector_type_id);
        int is_top = strcmp(name, "DSI-2") == 0;
        int is_bottom = strcmp(name, "DSI-1") == 0;
        if (is_top || is_bottom) {
            int ok = is_top ? light(fd, res, conn, &top, lg && lg->frames > 1 ? 2 : 1, bg, lg, lut, &taken, &pending)
                            : light(fd, res, conn, &bottom, 1, bg, NULL, lut, &taken, &pending);
            if (ok == 0) {
                lit++;
                pending++;
                top_lit |= is_top;
            } else {
                fprintf(stderr, "dsos-panels: could not light %s\n", name);
            }
        }
        drmModeFreeConnector(conn);
    }
    drmModeFreeResources(res);
    wait_events(fd, &pending);

    int animating = lg && lg->frames > 1 && top_lit && top.nbuf == 2;
    if (!animating)
        drmDropMaster(fd);
    if (lit && fork() == 0) {
        if (animating) {
            animate(fd, &top, lg, lut);
            drmDropMaster(fd);
        }
        close(open("/run/dsos/logo-done", O_WRONLY | O_CREAT | O_CLOEXEC, 0644));
        for (;;)
            pause();
    }
    return lit == 2 && pending == 0 ? 0 : 1;
}
