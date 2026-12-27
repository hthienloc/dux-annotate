.pragma library

const MIN_CROP_SIZE = 20;

function clampCropRect(rx, ry, rw, rh, maxW, maxH, minSize) {
    const min = minSize > 0 ? minSize : MIN_CROP_SIZE;
    let x, y, w, h;
    if (typeof rx === "object" && rx !== null) {
        x = rx.x;
        y = rx.y;
        w = rx.width;
        h = rx.height;
    } else {
        x = rx;
        y = ry;
        w = rw;
        h = rh;
    }
    const cx = Math.max(0, Math.min(maxW - min, Math.round(x)));
    const cy = Math.max(0, Math.min(maxH - min, Math.round(y)));
    const cw = Math.max(min, Math.min(maxW - cx, Math.round(w)));
    const ch = Math.max(min, Math.min(maxH - cy, Math.round(h)));
    return { x: cx, y: cy, width: cw, height: ch };
}

function parseCropAspectRatio(ratio) {
    if (!ratio || ratio === "free")
        return 0;
    const parts = String(ratio).split(":");
    if (parts.length !== 2)
        return 0;
    const ar = parseFloat(parts[0]) / parseFloat(parts[1]);
    return (ar && ar > 0) ? ar : 0;
}

function applyCropAspectRatio(cropRect, ratio, maxW, maxH, minSize) {
    const min = minSize > 0 ? minSize : MIN_CROP_SIZE;
    const ar = parseCropAspectRatio(ratio);
    if (ar <= 0)
        return null;

    const centerX = cropRect.x + cropRect.width / 2;
    const centerY = cropRect.y + cropRect.height / 2;

    let w = cropRect.width;
    let h = w / ar;
    if (h > maxH) {
        h = maxH;
        w = h * ar;
    }
    if (w > maxW) {
        w = maxW;
        h = w / ar;
    }

    w = Math.max(min, w);
    h = Math.max(min, h);
    const newX = Math.max(0, Math.min(centerX - w / 2, maxW - w));
    const newY = Math.max(0, Math.min(centerY - h / 2, maxH - h));
    return { x: newX, y: newY, width: w, height: h };
}

function computeDragCropRect(selectStart, ox, oy, ar, maxW, maxH, minSize) {
    const min = minSize > 0 ? minSize : MIN_CROP_SIZE;
    const sx = selectStart.x;
    const sy = selectStart.y;
    if (ar > 0) {
        const dx = ox - sx;
        const dy = oy - sy;
        let w = Math.abs(dx);
        let h = Math.abs(dy);
        if (w / Math.max(1, h) >= ar)
            h = w / ar;
        else
            w = h * ar;
        const maxAvailW = dx < 0 ? sx : (maxW - sx);
        const maxAvailH = dy < 0 ? sy : (maxH - sy);
        w = Math.min(w, maxAvailW, maxAvailH * ar);
        h = w / ar;
        const rx = dx < 0 ? (sx - w) : sx;
        const ry = dy < 0 ? (sy - h) : sy;
        return {
            x: Math.round(rx),
            y: Math.round(ry),
            width: Math.max(min, Math.round(w)),
            height: Math.max(min, Math.round(h))
        };
    }
    return clampCropRect(
        Math.min(sx, ox),
        Math.min(sy, oy),
        Math.abs(ox - sx),
        Math.abs(oy - sy),
        maxW,
        maxH,
        min
    );
}

function resizeCrop(handle, ox, oy, origin, offset, ar, maxW, maxH, minSize) {
    const min = minSize > 0 ? minSize : MIN_CROP_SIZE;
    const tx = ox - (offset ? offset.x : 0);
    const ty = oy - (offset ? offset.y : 0);
    const hStr = String(handle || "");
    const hasL = hStr.indexOf("l") >= 0;
    const hasR = hStr.indexOf("r") >= 0;
    const hasT = hStr.indexOf("t") >= 0;
    const hasB = hStr.indexOf("b") >= 0;

    if (ar > 0) {
        let w = origin.width;
        let h = origin.height;
        const ax = hasL ? (origin.x + origin.width) : origin.x;
        const ay = hasT ? (origin.y + origin.height) : origin.y;

        if ((hasL || hasR) && (hasT || hasB)) {
            const rawW = Math.max(min, hasL ? (ax - tx) : (tx - ax));
            const rawH = Math.max(min, hasT ? (ay - ty) : (ty - ay));
            if (rawW / rawH >= ar) {
                w = rawW;
                h = w / ar;
            } else {
                h = rawH;
                w = h * ar;
            }
            const availW = hasL ? ax : (maxW - ax);
            const availH = hasT ? ay : (maxH - ay);
            const fitW = Math.min(w, availW, availH * ar);
            const minW = Math.max(min, min * ar);
            w = Math.max(minW, fitW);
            h = w / ar;
            const nx = hasL ? (ax - w) : ax;
            const ny = hasT ? (ay - h) : ay;
            return { x: Math.round(nx), y: Math.round(ny), width: Math.round(w), height: Math.round(h) };
        }

        if (hasL || hasR) {
            const rawW = Math.max(min, hasL ? (ax - tx) : (tx - ax));
            const availW = hasL ? ax : (maxW - ax);
            const centerY = origin.y + origin.height / 2;
            const fitW = Math.min(rawW, availW, maxH * ar);
            w = Math.max(Math.max(min, min * ar), fitW);
            h = w / ar;
            const nx = hasL ? (ax - w) : ax;
            const ny = Math.max(0, Math.min(maxH - h, centerY - h / 2));
            return { x: Math.round(nx), y: Math.round(ny), width: Math.round(w), height: Math.round(h) };
        }

        if (hasT || hasB) {
            const rawH = Math.max(min, hasT ? (ay - ty) : (ty - ay));
            const availH = hasT ? ay : (maxH - ay);
            const centerX = origin.x + origin.width / 2;
            const fitH = Math.min(rawH, availH, maxW / ar);
            h = Math.max(Math.max(min, min / ar), fitH);
            w = h * ar;
            const nx = Math.max(0, Math.min(maxW - w, centerX - w / 2));
            const ny = hasT ? (ay - h) : ay;
            return { x: Math.round(nx), y: Math.round(ny), width: Math.round(w), height: Math.round(h) };
        }
    }

    let x = origin.x;
    let y = origin.y;
    let w = origin.width;
    let h = origin.height;
    if (hasL) {
        const nx = Math.max(0, Math.min(origin.x + origin.width - min, tx));
        w = origin.x + origin.width - nx;
        x = nx;
    } else if (hasR) {
        w = Math.max(min, tx - origin.x);
    }
    if (hasT) {
        const ny = Math.max(0, Math.min(origin.y + origin.height - min, ty));
        h = origin.y + origin.height - ny;
        y = ny;
    } else if (hasB) {
        h = Math.max(min, ty - origin.y);
    }
    return clampCropRect(x, y, w, h, maxW, maxH, min);
}

function getCropHandleAt(x, y, r, editScale) {
    const scale = Math.max(0.25, editScale);
    const tol = 10 / scale;
    const cornerTol = Math.max(tol, Math.min(24 / scale, Math.min(r.width, r.height) * 0.3));
    const cNearL = Math.abs(x - r.x) <= cornerTol;
    const cNearR = Math.abs(x - (r.x + r.width)) <= cornerTol;
    const cNearT = Math.abs(y - r.y) <= cornerTol;
    const cNearB = Math.abs(y - (r.y + r.height)) <= cornerTol;
    if (cNearT && cNearL) return "tl";
    if (cNearT && cNearR) return "tr";
    if (cNearB && cNearL) return "bl";
    if (cNearB && cNearR) return "br";
    const nearL = Math.abs(x - r.x) <= tol;
    const nearR = Math.abs(x - (r.x + r.width)) <= tol;
    const nearT = Math.abs(y - r.y) <= tol;
    const nearB = Math.abs(y - (r.y + r.height)) <= tol;
    const inX = x >= r.x - tol && x <= r.x + r.width + tol;
    const inY = y >= r.y - tol && y <= r.y + r.height + tol;
    if (nearT && inX) return "tc";
    if (nearB && inX) return "bc";
    if (nearL && inY) return "lc";
    if (nearR && inY) return "rc";
    return "none";
}

/**
 * Returns uncropped canvas dimensions after accounting for 90/270-degree rotation.
 * @param {number} width - Raw screenshot width.
 * @param {number} height - Raw screenshot height.
 * @param {number} rotationAngle - Rotation angle in degrees.
 * @returns {{width: number, height: number, isRotated90: boolean}} Uncropped size and flag.
 */
function getUncroppedDimensions(width, height, rotationAngle) {
    const isRotated90 = rotationAngle === 90 || rotationAngle === 270;
    return {
        width: isRotated90 ? height : width,
        height: isRotated90 ? width : height,
        isRotated90: isRotated90
    };
}

/**
 * Checks whether cropRect covers the full image bounds within sub-pixel tolerance.
 * @param {object} cropRect - Crop rectangle ({x, y, width, height}).
 * @param {number} width - Image width.
 * @param {number} height - Image height.
 * @returns {boolean} True when crop matches full image bounds.
 */
function isFullCropRect(cropRect, width, height) {
    return cropRect.x <= 0.5
        && cropRect.y <= 0.5
        && cropRect.width >= width - 0.5
        && cropRect.height >= height - 0.5;
}

/**
 * Computes the anchor point of a named crop resize handle.
 * @param {string} handle - Handle name (tl, tr, bl, br, tc, bc, lc, rc).
 * @param {object} rect - Crop rectangle ({x, y, width, height}).
 * @returns {{x: number, y: number}} Handle anchor coordinates.
 */
function getCropHandleAnchor(handle, rect) {
    let hx = rect.x;
    let hy = rect.y;
    if (handle === "tr" || handle === "br" || handle === "rc")
        hx += rect.width;
    else if (handle === "tc" || handle === "bc")
        hx += rect.width / 2;
    if (handle === "bl" || handle === "br" || handle === "bc")
        hy += rect.height;
    else if (handle === "lc" || handle === "rc")
        hy += rect.height / 2;
    return { x: hx, y: hy };
}

function rotateCropRect(r, isLeft, uncroppedW, uncroppedH) {
    if (isLeft)
        return { x: r.y, y: uncroppedW - (r.x + r.width), width: r.height, height: r.width };
    return { x: uncroppedH - (r.y + r.height), y: r.x, width: r.height, height: r.width };
}

function mirrorCropRect(r, isVertical, uncroppedW, uncroppedH) {
    if (isVertical)
        return { x: r.x, y: uncroppedH - (r.y + r.height), width: r.width, height: r.height };
    return { x: uncroppedW - (r.x + r.width), y: r.y, width: r.width, height: r.height };
}

function transformStrokePoints(strokes, mapPoint, Qt) {
    const list = strokes.slice();
    for (let i = 0; i < list.length; i++) {
        const s = list[i];
        if (s.points)
            s.points = s.points.map(p => mapPoint(p, Qt));
    }
    return list;
}
