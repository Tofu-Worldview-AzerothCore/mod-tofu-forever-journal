/* Tofu Worldview fork: the slow loops of tools/build_instance_maps.py, which compiles and loads this file by itself. */
#include <math.h>
#include <stdlib.h>
#include <string.h>

/* A span is a floor at a cell of the grid: its cell, height, and kind (1 floor, 2 water). */
typedef struct { int cell; float z; int kind; } Span;

static int bySpan(const void* a, const void* b)
{
    const Span *p = a, *q = b;
    if (p->cell != q->cell) return p->cell < q->cell ? -1 : 1;
    return p->z < q->z ? -1 : p->z > q->z;
}

/* Fills convex polygons (count[i] corners of 6, x y z each) into spans; two within `merge` yards of height are one. Returns how many, or -1 when out of room. */
int fill(int n, const float* v, const int* count, const int* kind, float x0, float y0, float g, int w, int h, float merge, int* cell, float* z, int* k, int cap)
{
    int m = 0, room = 1 << 20;
    Span* s = malloc(sizeof(Span) * room);
    for (int i = 0; i < n; ++i)
    {
        const float* p = v + 18 * i;
        int c = count[i];
        float nx = 0, ny = 0, nz = 0, mx = 0, my = 0, mz = 0, lx = 1e9, ly = 1e9, hx = -1e9, hy = -1e9;
        for (int a = 0; a < c; ++a)
        {
            const float *A = p + 3 * a, *B = p + 3 * ((a + 1) % c);
            nx += (A[1] - B[1]) * (A[2] + B[2]); ny += (A[2] - B[2]) * (A[0] + B[0]); nz += (A[0] - B[0]) * (A[1] + B[1]);
            mx += A[0] / c; my += A[1] / c; mz += A[2] / c;
            lx = fminf(lx, A[0]); hx = fmaxf(hx, A[0]); ly = fminf(ly, A[1]); hy = fmaxf(hy, A[1]);
        }
        if (fabsf(nz) < 1e-6f) continue;
        float sx = -nx / nz, sy = -ny / nz, turn = nz > 0 ? 1 : -1;
        int c0 = (int)ceilf((lx - x0) / g - .5f), c1 = (int)floorf((hx - x0) / g - .5f), r0 = (int)ceilf((ly - y0) / g - .5f), r1 = (int)floorf((hy - y0) / g - .5f);
        if (c0 < 0) c0 = 0; if (r0 < 0) r0 = 0; if (c1 >= w) c1 = w - 1; if (r1 >= h) r1 = h - 1;
        for (int r = r0; r <= r1; ++r)
            for (int q = c0; q <= c1; ++q)
            {
                float X = x0 + (q + .5f) * g, Y = y0 + (r + .5f) * g;
                int in = 1;
                for (int a = 0; a < c && in; ++a)
                {
                    const float *A = p + 3 * a, *B = p + 3 * ((a + 1) % c);
                    if (((B[0] - A[0]) * (Y - A[1]) - (B[1] - A[1]) * (X - A[0])) * turn < -1e-3f) in = 0;
                }
                if (!in) continue;
                if (m == room) { room *= 2; s = realloc(s, sizeof(Span) * room); }
                float Z = mz + sx * (X - mx) + sy * (Y - my);
                s[m].cell = r * w + q; s[m].z = Z; s[m].kind = kind[i]; ++m;
            }
    }
    qsort(s, m, sizeof(Span), bySpan);
    int o = 0;
    for (int i = 0; i < m; ++i)
    {
        if (o && cell[o - 1] == s[i].cell && s[i].z - z[o - 1] < merge) { z[o - 1] = s[i].z; k[o - 1] = s[i].kind; continue; }
        if (o == cap) { free(s); return -1; }
        cell[o] = s[i].cell; z[o] = s[i].z; k[o] = s[i].kind; ++o;
    }
    free(s);
    return o;
}

/* The span beside each span to the east, north, west, and south (-1: none), a step of at most `step` yards. */
void link4(int n, const int* cell, const float* z, int w, int h, float step, int* near4)
{
    int* first = malloc(sizeof(int) * (w * h + 1));
    int i = 0;
    for (int c = 0; c <= w * h; ++c) { while (i < n && cell[i] < c) ++i; first[c] = i; }
    int dx[4] = { 1, 0, -1, 0 }, dy[4] = { 0, 1, 0, -1 };
    for (i = 0; i < n; ++i)
        for (int d = 0; d < 4; ++d)
        {
            int x = cell[i] % w + dx[d], y = cell[i] / w + dy[d], best = -1;
            if (x >= 0 && y >= 0 && x < w && y < h)
            {
                float gap = step;
                for (int j = first[y * w + x]; j < first[y * w + x + 1]; ++j)
                    if (fabsf(z[j] - z[i]) <= gap) { gap = fabsf(z[j] - z[i]); best = j; }
            }
            near4[4 * i + d] = best;
        }
    free(first);
}

static int root(int* up, int a) { while (up[a] != a) a = up[a] = up[up[a]]; return a; }

void parts(int n, const int* near4, int* part)
{
    for (int i = 0; i < n; ++i) part[i] = i;
    for (int i = 0; i < n; ++i)
        for (int d = 0; d < 4; ++d)
            if (near4[4 * i + d] >= 0) { int a = root(part, i), b = root(part, near4[4 * i + d]); if (a != b) part[a < b ? b : a] = a < b ? a : b; }
    for (int i = 0; i < n; ++i) part[i] = root(part, i);
}

/* Steps from each span to the nearest one of `from`. */
void steps(int n, const int* near4, const unsigned char* from, int* far)
{
    int *queue = malloc(sizeof(int) * n), a = 0, b = 0;
    for (int i = 0; i < n; ++i) { far[i] = from[i] ? 0 : -1; if (from[i]) queue[b++] = i; }
    while (a < b)
    {
        int i = queue[a++];
        for (int d = 0; d < 4; ++d) { int j = near4[4 * i + d]; if (j >= 0 && far[j] < 0) { far[j] = far[i] + 1; queue[b++] = j; } }
    }
    free(queue);
}

/* Splits the floor at its narrow places: from the widest spots outward, two rooms stay apart where they meet at less than `keep` of the smaller one's half width. order: spans, widest first. */
void rooms(int n, const int* near4, const int* wide, const int* order, float keep, int* room)
{
    int* peak = malloc(sizeof(int) * n);
    for (int i = 0; i < n; ++i) room[i] = -1;
    int* up = malloc(sizeof(int) * n);
    for (int i = 0; i < n; ++i) up[i] = i;
    for (int t = 0; t < n; ++t)
    {
        int i = order[t], best = -1;
        for (int d = 0; d < 4; ++d)
        {
            int j = near4[4 * i + d];
            if (j < 0 || room[j] < 0) continue;
            int r = root(up, room[j]);
            if (best < 0) { best = r; continue; }
            if (r == best) continue;
            int small = peak[r] < peak[best] ? r : best, big = small == r ? best : r;
            if (wide[i] >= keep * peak[small] || peak[small] - wide[i] < 3) up[small] = big;
            best = big;
        }
        if (best < 0) { best = i; peak[i] = wide[i]; }
        room[i] = best;
    }
    for (int i = 0; i < n; ++i) room[i] = root(up, room[i]);
    free(peak); free(up);
}

/* Draws a turned height field from the back to the front. H: heights in pixels, kind: 0 nothing, len: how far down each column's side shows; top and side: RGB of its top and side. depth: the squash of the ground. */
void draw(int w, int h, const float* H, const unsigned char* kind, const float* len, const float* top, const float* side, float depth, float ox, float oy, int W, int B, unsigned char* out)
{
    for (int r = 0; r < h; ++r)
        for (int c = 0; c < w; ++c)
        {
            int i = r * w + c;
            if (!kind[i]) continue;
            int x = c + (int)ox, y = (int)lrintf(oy + r * depth - H[i]), L = (int)len[i];
            if (x < 0 || x >= W) continue;
            for (int q = 0; q <= L; ++q)
            {
                int Y = y + q;
                if (Y < 0 || Y >= B) continue;
                unsigned char* p = out + 3 * (Y * W + x);
                const float* s = q < 2 ? top + 3 * i : side + 3 * i;
                float f = q < 2 ? 1 : 1 - .55f * q / L;
                for (int k = 0; k < 3; ++k) { float v = s[k] * f; p[k] = v < 0 ? 0 : v > 255 ? 255 : (unsigned char)v; }
            }
        }
}
