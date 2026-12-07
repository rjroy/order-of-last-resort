"""Recover the authorized RGBA derivatives from the retained native paintings."""
from collections import deque

import numpy as np

from register import PACKAGE, encode_size, field as f


def connected_runs(mask, seeds=None, corner=False):
    """Connected runs from exterior or explicit seeds, optionally through diagonals."""
    h, w = mask.shape
    # Each row is encoded as sorted, non-overlapping spans [start, end).
    runs = []
    marked = []
    stack = deque()
    for y, row in enumerate(mask):
        changes = np.flatnonzero(np.diff(np.r_[False, row, False]))
        spans = changes.reshape(-1, 2)
        flags = np.zeros(len(spans), dtype=bool)
        runs.append(spans)
        marked.append(flags)
        for i, (l, r) in enumerate(spans):
            is_seed = (l == 0 or r == w or y == 0 or y == h - 1) if seeds is None else any(
                y == sy and l <= sx < r for sy, sx in seeds
            )
            if is_seed:
                flags[i] = True
                stack.append((y, i))
    while stack:
        y, i = stack.popleft()
        l, r = runs[y][i]
        for z in (y-1, y+1):
            if not 0 <= z < h:
                continue
            spans = runs[z]
            first = np.searchsorted(spans[:, 1], l - int(corner), side="right")
            last = np.searchsorted(spans[:, 0], r + int(corner), side="left")
            for k in range(first, last):
                if not marked[z][k]:
                    marked[z][k] = True
                    stack.append((z, k))
    out = np.zeros(mask.shape, dtype=bool)
    for y in range(h):
        for l, r in runs[y][marked[y]]:
            out[y, l:r] = True
    return out


def dilate(a):
    p = np.pad(a, 1)
    h, w = a.shape
    return np.logical_or.reduce([p[i:i+h, j:j+w] for i in range(3) for j in range(3)])


def neighbor_mean(image, eligible, ys, xs, radius):
    h, w = eligible.shape
    sums = np.zeros((len(ys), 3))
    weights = np.zeros(len(ys))
    for dy in range(-radius, radius+1):
        for dx in range(-radius, radius+1):
            d = dx*dx + dy*dy
            if d == 0 or d > radius**2:
                continue
            yy, xx = (ys+dy).clip(0, h-1), (xs+dx).clip(0, w-1)
            q = eligible[yy, xx] / d
            sums += image[yy, xx] * q[:, None]
            weights += q
    return (sums / np.maximum(weights[:, None], 1e-10)), weights > 0


def recover(rgb):
    # Known unpainted gutters are 244–255 min channel, chroma <=2.
    background = (rgb.min(axis=-1) >= 241) & (np.ptp(rgb, axis=-1) <= 8)
    exterior = connected_runs(background)
    shapes = connected_runs(~exterior, seeds=((285, 295), (665, 295), (890, 760)), corner=True)
    specks = (~exterior) & (~shapes)
    assert 0 < specks.sum() < 80
    exterior |= specks
    core = ~dilate(dilate(exterior))
    edge = (~exterior) & (~core)
    yy, xx = np.where(edge)
    # Anti-aliased edge pixels are fit against nearby *measured* exterior and
    # interior pigment. Clear all exterior pixels (including hidden RGB).
    bg, ok_bg = neighbor_mean(rgb, exterior, yy, xx, 4)
    fg, ok_fg = neighbor_mean(rgb, core, yy, xx, 6)
    c = rgb[yy, xx].astype(float)
    d = fg - bg
    norm = np.maximum(np.sum(d*d, axis=-1), 1)
    a = (np.sum((c-bg)*d, axis=-1)/norm).clip(.02, 1)
    good = ok_bg & ok_fg & (norm > 500)
    a[~good | (a >= .985)] = 1
    restored = (c - (1-a[:, None])*bg)/a[:, None]
    out = np.dstack((rgb.copy(), np.full(rgb.shape[:2], 255, dtype=np.uint8)))
    out[exterior] = 0
    out[yy, xx, :3] = f.round8(restored)
    out[yy, xx, 3] = f.round8(255*a)
    assert np.array_equal(out[core, :3], rgb[core])
    assert np.all(out[~exterior, 3] > 0) and not out[exterior].any()
    assert np.any(out[..., 3] == 0) and np.any(out[..., 3] == 255)
    print("Matte:", exterior.sum(), "exterior including", specks.sum(), "detached speck pixels;",
          core.sum(), "unchanged interior;",
          np.count_nonzero((out[...,3]>0) & (out[...,3]<255)), "reconstructed partial alpha")
    return out


def premultiply(rgba):
    p = rgba.astype(float)
    p[..., 3] /= 255
    p[..., :3] *= p[..., 3:4]
    return p


def straight(p):
    a = p[...,3:4]
    color = np.divide(p[...,:3], a, out=np.zeros_like(p[...,:3]), where=a>0)
    return f.round8(np.concatenate((color, a*255), axis=-1))


def sample_grid(image, width, mapping):
    y, x = np.mgrid[:240, :width].astype(float)
    out = np.zeros((240, width, 4))
    for dx in (.125, .375, .625, .875):
        for dy in (.125, .375, .625, .875):
            u, v = mapping(x+dx, y+dy)
            out += f.sample(image, u, v)
    return out/16


def run_mapping(x, y):
    # Fixed A3/B3 and B3/C3 cuts through the two diagonal risers. Register
    # as one strip before splitting. Flatten the near wall projection enough
    # to retain the three unchanged game foot anchors on the tread tops.
    u = np.interp(x, [0, 288, 576, 864], [74, 563, 980, 1471])
    far_scale = .52 + .19*x/864
    v = 270 - .17*(u-310) + np.where(y < 186, (y-186)/far_scale, (y-186)/.212)
    return u, v


def assemble(rgba, output):
    p = premultiply(rgba)
    intact = sample_grid(p[:395], 864, run_mapping)
    collapsed = sample_grid(p[385:785], 864, run_mapping)
    # Use only collapse pigment near each cavity. Retain exact intact alpha
    # silhouette and both cut interfaces, including riser portions belonging
    # to the adjacent cell. Local ellipses cover the source-painted holes.
    y, x = np.mgrid[:240, :864].astype(float)+.5
    u, v = run_mapping(x, y)
    pieces = {}
    for i, (cx, cy, rx, ry) in enumerate(((345, 263, 141, 65), (777, 177, 143, 59),
                                         (1234, 79, 134, 54))):
        cut = slice(i*288, (i+1)*288)
        r = np.hypot((u[:,cut]-cx)/rx, (v[:,cut]-cy)/ry)
        tune = 1-f.smooth((r-.74)/.26)
        local_x = x[:,cut]-i*288
        tune *= f.smooth((local_x-12)/13)*f.smooth((276-local_x)/13)
        q, z = intact[:,cut], collapsed[:,cut]
        qa, za = q[...,3:4], z[...,3:4]
        flat = np.divide(z[...,:3], za, out=np.zeros_like(z[...,:3]), where=za>0)
        tune = tune[...,None] * (za>.98) * (qa>.98)
        broken = q.copy()
        broken[...,:3] = (1-tune)*q[...,:3]+tune*flat*qa
        letter = "abc"[i]
        for name, pixels in ((f"{letter}-intact", q), (f"{letter}-collapsed", broken)):
            result = straight(pixels)
            assert result.shape == (240, 288, 4)
            assert np.count_nonzero(result[...,3]==255)>300 and np.any(result[...,3]==0)
            assert not result[[0,-1],:,3].any(), name
            encode_size(output/f"{name}.png", result)
            pieces[name] = result
        q,z = (pieces[f"{letter}-{k}"] for k in ("intact", "collapsed"))
        assert np.array_equal(q[...,3],z[...,3])
        assert np.array_equal(q[:,:12],z[:,:12]) and np.array_equal(q[:,-12:],z[:,-12:])
        assert np.count_nonzero(np.any(q!=z,axis=-1))>450
        assert q[186,147,3]>245
        print(f"{letter.upper()}3 contact alpha {q[186,147,3]}, matching rim and silhouette")
    sill = straight(sample_grid(p[800:], 288, lambda x,y: (
        763+(x-144)/.53, 97+(y-188)/.53)))
    assert (sill[...,3]==255).any() and (sill[...,3]==0).any()
    assert not sill[[0,-1],:,3].any() and not sill[:,[0,-1],3].any()
    encode_size(output/"f1-sill.png",sill)
    pieces["f1-sill"] = sill

    # Only the third-quadrant dashes are used from the retained reference
    # sheet. Supersampling and low-alpha cleanup match the reviewed crop.
    p = f.decode(PACKAGE / "native/forecast-reference-sheet.png", "rgba")[572:1145, :687]
    p = p.copy()
    p[..., 3][p[..., 3] < 8] = 0
    alpha = premultiply(p)
    cue = straight(sample_grid(alpha, 288, lambda x, y: (
        359 + (x - 145) / .35, 299 + (y - 172) / .225)))
    assert cue.shape == (240,288,4) and np.any(cue[...,3]==0) and cue[...,3].max()>240
    encode_size(output/"forecast.png",cue)
    shifted = np.roll(cue[...,3], 11, axis=0)
    painted = shifted > 48
    support = pieces["a-intact"][...,3] > 230
    fraction = (painted & support).sum()/painted.sum()
    print(f"A3 cue footprint supported by solid tread: {fraction:.3%}")
    assert fraction > .97 and not cue[-11:].any()


def build(output, intermediate):
    native = f.decode(PACKAGE / "native/stair-sheet-opaque.png", "rgb")
    if native.shape != (1024, 1536, 3):
        raise ValueError("Wrong stair source dimensions")
    extracted = recover(native)
    encode_size(intermediate, extracted)
    assemble(extracted, output)
