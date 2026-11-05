#include <fcntl.h>
#include <poll.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#include <xf86drm.h>
#include <xf86drmMode.h>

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

static int light(int fd, drmModeRes *res, drmModeConnector *conn, uint32_t color, uint32_t *taken, int *pending)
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
    uint32_t crtc = res->crtcs[ci];
    uint32_t plane = primary_plane(fd, ci);
    if (!plane)
        return -1;

    struct drm_mode_create_dumb create = { .width = mode->hdisplay, .height = mode->vdisplay, .bpp = 32 };
    if (drmIoctl(fd, DRM_IOCTL_MODE_CREATE_DUMB, &create))
        return -1;
    uint32_t fb;
    if (drmModeAddFB(fd, create.width, create.height, 24, 32, create.pitch, create.handle, &fb))
        return -1;
    struct drm_mode_map_dumb map = { .handle = create.handle };
    if (drmIoctl(fd, DRM_IOCTL_MODE_MAP_DUMB, &map))
        return -1;
    uint32_t *px = mmap(0, create.size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, map.offset);
    if (px == MAP_FAILED)
        return -1;
    for (uint64_t i = 0; i < create.size / 4; i++)
        px[i] = color;
    munmap(px, create.size);

    uint32_t blob;
    if (drmModeCreatePropertyBlob(fd, mode, sizeof *mode, &blob))
        return -1;

    drmModeAtomicReq *req = drmModeAtomicAlloc();
    uint32_t w = mode->hdisplay, h = mode->vdisplay;
    drmModeAtomicAddProperty(req, conn->connector_id, prop_id(fd, conn->connector_id, DRM_MODE_OBJECT_CONNECTOR, "CRTC_ID"), crtc);
    drmModeAtomicAddProperty(req, crtc, prop_id(fd, crtc, DRM_MODE_OBJECT_CRTC, "MODE_ID"), blob);
    drmModeAtomicAddProperty(req, crtc, prop_id(fd, crtc, DRM_MODE_OBJECT_CRTC, "ACTIVE"), 1);
    drmModeAtomicAddProperty(req, plane, prop_id(fd, plane, DRM_MODE_OBJECT_PLANE, "FB_ID"), fb);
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
    int lit = 0;
    int pending = 0;
    uint32_t taken = 0;
    for (int i = 0; i < res->count_connectors; i++) {
        drmModeConnector *conn = drmModeGetConnector(fd, res->connectors[i]);
        if (!conn)
            continue;
        char name[32];
        snprintf(name, sizeof name, "%s-%u", drmModeGetConnectorTypeName(conn->connector_type), conn->connector_type_id);
        uint32_t color = strcmp(name, "DSI-2") == 0 ? 0x2060c0 : strcmp(name, "DSI-1") == 0 ? 0xc06020 : 0;
        if (color && light(fd, res, conn, color, &taken, &pending) == 0) {
            lit++;
            pending++;
        }
        else if (color)
            fprintf(stderr, "dsos-panels: could not light %s\n", name);
        drmModeFreeConnector(conn);
    }
    drmModeFreeResources(res);

    drmEventContext ev = { .version = 3, .page_flip_handler2 = done };
    struct pollfd p = { .fd = fd, .events = POLLIN };
    while (pending > 0 && poll(&p, 1, 5000) > 0)
        drmHandleEvent(fd, &ev);

    drmDropMaster(fd);
    if (lit && fork() == 0) {
        for (;;)
            pause();
    }
    return lit == 2 && pending == 0 ? 0 : 1;
}
