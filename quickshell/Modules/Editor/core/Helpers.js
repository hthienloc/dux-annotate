.pragma library
.import "Constants.js" as Constants

/**
 * Helpers.js
 * Pure utility library for dux-annotate. No QML context — all state is passed as arguments.
 *
 * Sections:
 *   1. Color utilities     — hexToRgb, getLuminance, getContrastingColor, getContrastingColorFromRgb, rgbToHex, formatHexColor
 *   2. UI / formatting     — formatCounter, formatWatermarkText, expandDateTokens
 *   3. Geometry            — constrainSquarePoint, getCalloutPlacement, isInsideCropRect, sectorIndexAt, smoothStrokePoints
 *   4. Color analysis      — getBoundaryColorOrGradient
 *   5. Stroke geometry     — getRectBounds, isPointNearSegment, getTextBBox, rotatePoint, getTextTransformFrame, getStrokeBBox, findStrokeAt, getStrokeHandleAt
 *   6. Stroke data         — copyStrokeProperties, distance, clamp, popoverX, popoverY
 */

// ─── 1. Color utilities ────────────────────────────────────────────────────────

/**
 * Converts a hex color string to an RGB object { r, g, b } with values 0-1.
 * @param {string} hex - The hex color string.
 * @param {object} Qt - The Qt object.
 * @returns {object} { r, g, b }
 */
function hexToRgb(hex, Qt) {
    if (!hex)
        return {
            r: 0.2,
            g: 0.5,
            b: 1
        };
    const c = Qt.color(hex);
    return {
        r: c.r,
        g: c.g,
        b: c.b
    };
}

/**
 * Calculates luminance from an RGB object.
 * @param {object} rgb - { r, g, b }
 * @returns {number} luminance value between 0 and 1.
 */
function getLuminance(rgb) {
    return 0.299 * (rgb.r || 0) + 0.587 * (rgb.g || 0) + 0.114 * (rgb.b || 0);
}

/**
 * Returns black or white text for an RGB color based on luminance.
 * @param {object} rgb - RGB color object with channels between 0 and 1.
 * @returns {string} "#000000" or "#ffffff".
 */
function getContrastingColorFromRgb(rgb) {
    return getLuminance(rgb) > 0.5 ? "#000000" : "#ffffff";
}

/**
 * Returns a contrasting text color (black or white) based on hex color luminance.
 * @param {string} hex - The hex color string.
 * @param {object} Qt - The Qt object.
 * @returns {string} "#000000" or "#ffffff"
 */
function getContrastingColor(hex, Qt) {
    const rgb = hexToRgb(hex, Qt);
    return getContrastingColorFromRgb(rgb);
}

/**
 * Converts a normalized RGB color object to a six-digit hex string.
 * @param {object} rgb - RGB color object with channels between 0 and 1.
 * @param {boolean} uppercase - Whether to uppercase the hex digits.
 * @returns {string} A six-digit hex color string.
 */
function rgbToHex(rgb, uppercase) {
    const r = Math.round((rgb.r || 0) * 255).toString(16).padStart(2, "0");
    const g = Math.round((rgb.g || 0) * 255).toString(16).padStart(2, "0");
    const b = Math.round((rgb.b || 0) * 255).toString(16).padStart(2, "0");
    const hex = "#" + r + g + b;
    return uppercase ? hex.toUpperCase() : hex.toLowerCase();
}

// ─── 2. UI / formatting ───────────────────────────────────────────────────────

/**
 * Formats a number according to the specified format.
 * @param {number} n - The number to format.
 * @param {string} format - The format ("numeric", "alpha", "roman").
 * @returns {string} Formatted string.
 */
function formatCounter(n, format) {
    if (format === "alpha") {
        let res = "";
        let num = n;
        while (num > 0) {
            let mod = (num - 1) % 26;
            res = String.fromCharCode(65 + mod) + res;
            num = Math.floor((num - mod) / 26);
        }
        return res || "A";
    }
    if (format === "roman") {
        const roman = [
            {
                v: 1000,
                s: "M"
            },
            {
                v: 900,
                s: "CM"
            },
            {
                v: 500,
                s: "D"
            },
            {
                v: 400,
                s: "CD"
            },
            {
                v: 100,
                s: "C"
            },
            {
                v: 90,
                s: "XC"
            },
            {
                v: 50,
                s: "L"
            },
            {
                v: 40,
                s: "XL"
            },
            {
                v: 10,
                s: "X"
            },
            {
                v: 9,
                s: "IX"
            },
            {
                v: 5,
                s: "V"
            },
            {
                v: 4,
                s: "IV"
            },
            {
                v: 1,
                s: "I"
            }
        ];
        let res = "";
        let num = n;
        for (let i = 0; i < roman.length; i++) {
            while (num >= roman[i].v) {
                res += roman[i].s;
                num -= roman[i].v;
            }
        }
        return res || "I";
    }
    return String(n);
}

// ─── 3. Geometry ──────────────────────────────────────────────────────────────

/**
 * Constrains a point to form a square relative to a start point.
 * @param {object} start - Start point {x, y}.
 * @param {object} point - End point {x, y}.
 * @param {object} Qt - The Qt object.
 * @returns {object} Constrained point.
 */
function constrainSquarePoint(start, point, Qt) {
    if (!start || !point)
        return point || Qt.point(0, 0);
    const dx = point.x - start.x;
    const dy = point.y - start.y;
    const size = Math.max(Math.abs(dx), Math.abs(dy));
    const sx = dx < 0 ? -1 : 1;
    const sy = dy < 0 ? -1 : 1;
    return Qt.point(start.x + sx * size, start.y + sy * size);
}

/**
 * Calculates normalized source and automatically placed destination rectangles for a callout.
 * @param {object} p0 - First source point {x, y}.
 * @param {object} p1 - Last source point {x, y}.
 * @param {number} zoom - Destination scale relative to the source rectangle.
 * @param {number} visibleX - Visible area left edge.
 * @param {number} visibleY - Visible area top edge.
 * @param {number} visibleWidth - Visible area width.
 * @param {number} visibleHeight - Visible area height.
 * @param {number} margin - Gap from the source and visible area edges.
 * @returns {object} Source and destination rectangle endpoints.
 */
function getCalloutPlacement(p0, p1, zoom, visibleX, visibleY, visibleWidth, visibleHeight, margin) {
    const sourceStart = {
        x: Math.min(p0.x, p1.x),
        y: Math.min(p0.y, p1.y)
    };
    const sourceEnd = {
        x: Math.max(p0.x, p1.x),
        y: Math.max(p0.y, p1.y)
    };
    const sourceWidth = sourceEnd.x - sourceStart.x;
    const sourceHeight = sourceEnd.y - sourceStart.y;
    const destinationWidth = sourceWidth * zoom;
    const destinationHeight = sourceHeight * zoom;
    const sourceCenterX = (sourceStart.x + sourceEnd.x) / 2;
    const sourceCenterY = (sourceStart.y + sourceEnd.y) / 2;
    const visibleCenterX = visibleX + visibleWidth / 2;
    const visibleCenterY = visibleY + visibleHeight / 2;
    const directionX = visibleCenterX - sourceCenterX >= 0 ? 1 : -1;
    const directionY = visibleCenterY - sourceCenterY >= 0 ? 1 : -1;

    let destinationX = directionX > 0 ? sourceEnd.x + margin : sourceStart.x - destinationWidth - margin;
    let destinationY = directionY > 0 ? sourceEnd.y + margin : sourceStart.y - destinationHeight - margin;
    const rightBound = visibleX + visibleWidth - destinationWidth - margin;
    const bottomBound = visibleY + visibleHeight - destinationHeight - margin;
    destinationX = Math.max(visibleX + margin, Math.min(destinationX, rightBound));
    destinationY = Math.max(visibleY + margin, Math.min(destinationY, bottomBound));

    return {
        sourceStart: sourceStart,
        sourceEnd: sourceEnd,
        destinationStart: {
            x: destinationX,
            y: destinationY
        },
        destinationEnd: {
            x: destinationX + destinationWidth,
            y: destinationY + destinationHeight
        }
    };
}

/**
 * Checks if a point (mx, my) is inside the crop rectangle.
 * @param {number} mx
 * @param {number} my
 * @param {boolean} hasSelection
 * @param {object} cropRect
 * @returns {boolean}
 */
function isInsideCropRect(mx, my, hasSelection, cropRect) {
    if (!hasSelection)
        return false;
    return mx >= cropRect.x && mx <= (cropRect.x + cropRect.width) && my >= cropRect.y && my <= (cropRect.y + cropRect.height);
}

function sectorIndexAt(dx, dy, numSectors, innerRadius, outerRadius) {
    const dist = Math.sqrt(dx * dx + dy * dy);
    if (dist < innerRadius || (outerRadius !== undefined && dist > outerRadius))
        return -1;
    let angle = Math.atan2(dy, dx) * 180 / Math.PI + 90;
    if (angle < 0)
        angle += 360;
    const sectorSize = 360 / numSectors;
    const idx = Math.floor((angle + sectorSize / 2) % 360 / sectorSize);
    return idx >= 0 && idx < numSectors ? idx : -1;
}

function expandDateTokens(pattern, now) {
    const date = now || new Date();
    const pad = (num, size) => String(num).padStart(size || 2, "0");
    const year = String(date.getFullYear());
    const month = pad(date.getMonth() + 1);
    const day = pad(date.getDate());
    const hour = pad(date.getHours());
    const minute = pad(date.getMinutes());
    const second = pad(date.getSeconds());
    const tokens = {
        "%Y": year,
        "%y": pad(date.getFullYear() % 100),
        "%m": month,
        "%d": day,
        "%H": hour,
        "%M": minute,
        "%S": second,
        "{yyyy}": year,
        "{dd}": day,
        "{hh}": hour,
        "{mm}": minute,
        "{ss}": second,
        "{zzz}": pad(date.getMilliseconds(), 3)
    };
    return String(pattern || "")
        .replace(/\{date\}/gi, year + "-" + month + "-" + day)
        .replace(/\{time\}/gi, hour + ":" + minute + ":" + second)
        .replace(/%[YymdHMS]|\{(?:yyyy|MM|mm|dd|HH|hh|ss|zzz)\}/g, token => {
            if (token === "{MM}")
                return month;
            return tokens[token.startsWith("{") ? token.toLowerCase() : token] ?? token;
        });
}

function formatWatermarkText(pattern, Quickshell) {
    if (!pattern)
        return "";
    const username = Quickshell.env("USER") || Quickshell.env("USERNAME") || "User";
    const text = pattern.replace(/\\n/g, "\n").replace(/\{nl\}|\{newline\}/gi, "\n").replace(/\{user\}|\{username\}/gi, username);
    return expandDateTokens(text);
}

// ─── 4. Color analysis ────────────────────────────────────────────────────────

// ─── 5. Stroke geometry & hit-testing ────────────────────────────────────────

/**
 * Returns normalized rectangular bounds for two points.
 * @param {object} p0 - First point {x, y}.
 * @param {object} p1 - Second point {x, y}.
 * @returns {object} { x1, y1, x2, y2 } with minimum and maximum coordinates.
 */
function getRectBounds(p0, p1) {
    return {
        x1: Math.min(p0.x, p1.x),
        y1: Math.min(p0.y, p1.y),
        x2: Math.max(p0.x, p1.x),
        y2: Math.max(p0.y, p1.y)
    };
}

/**
 * Checks whether a point is within a squared distance of a line segment.
 * @param {number} mx - Point X coordinate.
 * @param {number} my - Point Y coordinate.
 * @param {object} p0 - Segment start point {x, y}.
 * @param {object} p1 - Segment end point {x, y}.
 * @param {number} maxDistanceSq - Maximum allowed squared distance.
 * @returns {boolean} Whether the point is near the segment.
 */
function isPointNearSegment(mx, my, p0, p1, maxDistanceSq) {
    const dx = p1.x - p0.x;
    const dy = p1.y - p0.y;
    const lenSq = dx * dx + dy * dy;
    if (lenSq === 0) {
        const sx = mx - p0.x;
        const sy = my - p0.y;
        return sx * sx + sy * sy < maxDistanceSq;
    }
    let t = ((mx - p0.x) * dx + (my - p0.y) * dy) / lenSq;
    t = Math.max(0, Math.min(1, t));
    const px = p0.x + t * dx;
    const py = p0.y + t * dy;
    const sx = mx - px;
    const sy = my - py;
    return sx * sx + sy * sy < maxDistanceSq;
}

function getTextBBox(stroke, measureTextBoundsFn) {
    const txtPt = (stroke.isSpeechBubble && stroke.points.length >= 2) ? stroke.points[1] : stroke.points[0];
    const measured = measureTextBoundsFn ? measureTextBoundsFn(stroke) : null;
    return measured || {
        minX: txtPt.x,
        minY: txtPt.y,
        maxX: txtPt.x,
        maxY: txtPt.y
    };
}

/** Rotates a point around a center by an angle in radians. */
function rotatePoint(point, center, angle) {
    const cos = Math.cos(angle);
    const sin = Math.sin(angle);
    const dx = point.x - center.x;
    const dy = point.y - center.y;
    return {
        x: center.x + dx * cos - dy * sin,
        y: center.y + dx * sin + dy * cos
    };
}

/** Returns the shared local frame and rotated bounds for a text stroke. */
function getTextTransformFrame(stroke, textBounds) {
    if (!textBounds) {
        const point = stroke && stroke.points && stroke.points.length > 0 ? stroke.points[stroke.isSpeechBubble && stroke.points.length >= 2 ? 1 : 0] : {
            x: 0,
            y: 0
        };
        textBounds = {
            minX: point.x,
            minY: point.y,
            maxX: point.x,
            maxY: point.y
        };
    }
    const bounds = {
        minX: textBounds.minX,
        minY: textBounds.minY,
        maxX: textBounds.maxX,
        maxY: textBounds.maxY
    };
    if (stroke.isSpeechBubble && stroke.points.length >= 2) {
        const target = stroke.points[0];
        bounds.minX = Math.min(bounds.minX, target.x);
        bounds.minY = Math.min(bounds.minY, target.y);
        bounds.maxX = Math.max(bounds.maxX, target.x);
        bounds.maxY = Math.max(bounds.maxY, target.y);
    }

    const center = {
        x: (textBounds.minX + textBounds.maxX) / 2,
        y: (textBounds.minY + textBounds.maxY) / 2
    };
    const angle = ((Number(stroke.rotation) || 0) * Math.PI) / 180;
    const corners = [
        {
            x: bounds.minX,
            y: bounds.minY
        },
        {
            x: bounds.maxX,
            y: bounds.minY
        },
        {
            x: bounds.minX,
            y: bounds.maxY
        },
        {
            x: bounds.maxX,
            y: bounds.maxY
        }
    ].map(point => rotatePoint(point, center, angle));

    return {
        center: center,
        angle: angle,
        bounds: {
            minX: Math.min(...corners.map(point => point.x)),
            minY: Math.min(...corners.map(point => point.y)),
            maxX: Math.max(...corners.map(point => point.x)),
            maxY: Math.max(...corners.map(point => point.y))
        }
    };
}

/** Maps a screen point back into a text stroke's unrotated coordinate space. */
function inverseRotatePoint(point, center, angle) {
    return rotatePoint(point, center, -angle);
}

/**
 * Calculates the bounding box of a stroke.
 * @param {object} stroke - The stroke object.
 * @param {function} measureTextBoundsFn - Exact Canvas text bounds function.
 * @returns {object} { minX, minY, maxX, maxY }
 */
function getStrokeBBox(stroke, measureTextBoundsFn) {
    let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
    const pts = stroke.points;
    const len = pts.length;
    if (len === 0)
        return {
            minX: 0,
            minY: 0,
            maxX: 0,
            maxY: 0
        };

    if (stroke.tool === "text") {
        const textBounds = getTextBBox(stroke, measureTextBoundsFn);
        const frame = getTextTransformFrame(stroke, textBounds);
        minX = frame.bounds.minX;
        minY = frame.bounds.minY;
        maxX = frame.bounds.maxX;
        maxY = frame.bounds.maxY;
    } else if (stroke.tool === "stamp") {
        const radius = stroke.width * Constants.stampRadiusMultiplier + Constants.stampSelectThresholdOffset;
        if (stroke.hasLeaderLine && len >= 2) {
            const bounds = getRectBounds(pts[0], pts[1]);
            minX = bounds.x1 - radius;
            maxX = bounds.x2 + radius;
            minY = bounds.y1 - radius;
            maxY = bounds.y2 + radius;
        } else {
            const p0 = pts[0];
            minX = p0.x - radius;
            maxX = p0.x + radius;
            minY = p0.y - radius;
            maxY = p0.y + radius;
        }
    } else if (stroke.tool === "image") {
        const p0 = pts[0];
        const p1 = pts[len - 1];
        const bounds = getRectBounds(p0, p1);
        minX = bounds.x1;
        minY = bounds.y1;
        maxX = bounds.x2;
        maxY = bounds.y2;
    } else {
        for (let i = 0; i < len; i++) {
            const p = pts[i];
            if (p.x < minX)
                minX = p.x;
            if (p.y < minY)
                minY = p.y;
            if (p.x > maxX)
                maxX = p.x;
            if (p.y > maxY)
                maxY = p.y;
        }
    }
    return {
        minX: minX,
        minY: minY,
        maxX: maxX,
        maxY: maxY
    };
}

/**
 * Finds the index of the stroke under coordinate (mx, my).
 * @param {number} mx - X coordinate.
 * @param {number} my - Y coordinate.
 * @param {array} strokes - List of strokes.
 * @param {function} measureTextBoundsFn - Exact Canvas text bounds function.
 * @returns {number} Stroke index or -1.
 */
function findStrokeAt(mx, my, strokes, measureTextBoundsFn) {
    // Background effects cover large areas. Search regular annotations first,
    // then pixelate, and use Spotlight as the lowest-priority fallback.
    const searchOrder = [];
    for (let i = strokes.length - 1; i >= 0; i--) {
        if (strokes[i].tool !== "spotlight" && strokes[i].tool !== "pixelate")
            searchOrder.push(i);
    }
    for (let i = strokes.length - 1; i >= 0; i--) {
        if (strokes[i].tool === "pixelate")
            searchOrder.push(i);
    }
    for (let i = strokes.length - 1; i >= 0; i--) {
        if (strokes[i].tool === "spotlight")
            searchOrder.push(i);
    }

    for (let orderIdx = 0; orderIdx < searchOrder.length; orderIdx++) {
        const i = searchOrder[orderIdx];
        const stroke = strokes[i];
        if (stroke.points.length === 0)
            continue;

        const threshold = Constants.selectionThresholdBase + stroke.width;
        const thresholdSq = threshold * threshold;

        // Fast bounding box reject check
        const bbox = getStrokeBBox(stroke, measureTextBoundsFn);
        const pad = threshold + 2;
        if (mx < bbox.minX - pad || mx > bbox.maxX + pad || my < bbox.minY - pad || my > bbox.maxY + pad) {
            continue;
        }

        if (stroke.tool === "pen" || stroke.tool === "highlighter") {
            for (let j = 0; j < stroke.points.length - 1; j++) {
                const A = stroke.points[j];
                const B = stroke.points[j + 1];
                if (isPointNearSegment(mx, my, A, B, thresholdSq))
                    return i;
            }
        } else if (stroke.tool === "rect") {
            const p0 = stroke.points[0];
            const p1 = stroke.points[stroke.points.length - 1];
            const bounds = getRectBounds(p0, p1);
            const x1 = bounds.x1;
            const x2 = bounds.x2;
            const y1 = bounds.y1;
            const y2 = bounds.y2;
            if (mx >= x1 - threshold && mx <= x2 + threshold && my >= y1 - threshold && my <= y2 + threshold) {
                const dx = Math.min(Math.abs(mx - x1), Math.abs(mx - x2));
                const dy = Math.min(Math.abs(my - y1), Math.abs(my - y2));
                if (dx <= threshold || dy <= threshold)
                    return i;
            }
        } else if (stroke.tool === "redact") {
            const p0 = stroke.points[0];
            const p1 = stroke.points[stroke.points.length - 1];
            const bounds = getRectBounds(p0, p1);
            const x1 = bounds.x1;
            const x2 = bounds.x2;
            const y1 = bounds.y1;
            const y2 = bounds.y2;
            const shape = stroke.redactShape || "rect";
            if (shape === "ellipse") {
                const rx = Math.max((x2 - x1) / 2, 1);
                const ry = Math.max((y2 - y1) / 2, 1);
                const cx = x1 + rx;
                const cy = y1 + ry;
                const normalized = Math.pow((mx - cx) / rx, 2) + Math.pow((my - cy) / ry, 2);
                if (normalized <= 1.1)
                    return i;
            } else {
                if (mx >= x1 - Constants.rectSelectionPadding && mx <= x2 + Constants.rectSelectionPadding && my >= y1 - Constants.rectSelectionPadding && my <= y2 + Constants.rectSelectionPadding) {
                    return i;
                }
            }
        } else if (stroke.tool === "pixelate" || stroke.tool === "spotlight" || stroke.tool === "image") {
            const p0 = stroke.points[0];
            const p1 = stroke.points[stroke.points.length - 1];
            const bounds = getRectBounds(p0, p1);
            const x1 = bounds.x1;
            const x2 = bounds.x2;
            const y1 = bounds.y1;
            const y2 = bounds.y2;
            if (mx >= x1 - Constants.rectSelectionPadding && mx <= x2 + Constants.rectSelectionPadding && my >= y1 - Constants.rectSelectionPadding && my <= y2 + Constants.rectSelectionPadding) {
                return i;
            }
        } else if (stroke.tool === "ellipse") {
            const p0 = stroke.points[0];
            const p1 = stroke.points[stroke.points.length - 1];
            const bounds = getRectBounds(p0, p1);
            const x1 = bounds.x1;
            const x2 = bounds.x2;
            const y1 = bounds.y1;
            const y2 = bounds.y2;
            const rx = Math.max((x2 - x1) / 2, 1);
            const ry = Math.max((y2 - y1) / 2, 1);
            const cx = x1 + rx;
            const cy = y1 + ry;
            const dx = mx - cx;
            const dy = my - cy;
            const normalized = (dx * dx) / (rx * rx) + (dy * dy) / (ry * ry);
            const gx = dx / (rx * rx);
            const gy = dy / (ry * ry);
            const grad = 2 * Math.sqrt(gx * gx + gy * gy);
            const distPx = grad > 1e-6 ? Math.abs(normalized - 1) / grad : 0;
            if (distPx <= threshold + 4)
                return i;
        } else if (stroke.tool === "arrow" || stroke.tool === "line") {
            const p0 = stroke.points[0];
            const p1 = stroke.points[stroke.points.length - 1];
            if (isPointNearSegment(mx, my, p0, p1, thresholdSq))
                return i;
        } else if (stroke.tool === "stamp") {
            const radius = stroke.width * Constants.stampRadiusMultiplier + Constants.stampSelectThresholdOffset;
            if (stroke.hasLeaderLine && stroke.points.length >= 2) {
                const p0 = stroke.points[0];
                const p1 = stroke.points[1];

                // Check stamp circle at points[1]
                const distStampSq = (mx - p1.x) * (mx - p1.x) + (my - p1.y) * (my - p1.y);
                if (distStampSq <= radius * radius)
                    return i;

                // Check leader line segment points[0] -> points[1]
                if (isPointNearSegment(mx, my, p0, p1, thresholdSq))
                    return i;
            } else {
                const p0 = stroke.points[0];
                const distSq = (mx - p0.x) * (mx - p0.x) + (my - p0.y) * (my - p0.y);
                if (distSq <= radius * radius)
                    return i;
            }
        } else if (stroke.tool === "text") {
            const textBounds = getTextBBox(stroke, measureTextBoundsFn);
            const frame = getTextTransformFrame(stroke, textBounds);
            const local = inverseRotatePoint({
                x: mx,
                y: my
            }, frame.center, frame.angle);
            if (local.x >= textBounds.minX - Constants.ocrSelectionPadding && local.x <= textBounds.maxX + Constants.ocrSelectionPadding && local.y >= textBounds.minY - Constants.ocrSelectionPadding && local.y <= textBounds.maxY + Constants.ocrSelectionPadding) {
                return i;
            }

            if (stroke.isSpeechBubble) {
                const txtPt = stroke.points[1];
                if (stroke.points.length >= 2) {
                    const pTarget = stroke.points[0];
                    const localTarget = inverseRotatePoint(pTarget, frame.center, frame.angle);
                    if (isPointNearSegment(local.x, local.y, txtPt, localTarget, thresholdSq))
                        return i;
                }
            }
        } else if (stroke.tool === "callout" && stroke.points.length === 4) {
            const srcP0 = stroke.points[0];
            const srcP1 = stroke.points[1];
            const dstP0 = stroke.points[2];
            const dstP1 = stroke.points[3];
            const pad = Constants.calloutSelectionPadding;
            if (stroke.calloutShape === "ellipse") {
                const srcCx = (srcP0.x + srcP1.x) / 2;
                const srcCy = (srcP0.y + srcP1.y) / 2;
                const srcRx = Math.abs(srcP1.x - srcP0.x) / 2 + pad;
                const srcRy = Math.abs(srcP1.y - srcP0.y) / 2 + pad;
                let dx = mx - srcCx;
                let dy = my - srcCy;
                if (srcRx > 0 && srcRy > 0 && (dx * dx) / (srcRx * srcRx) + (dy * dy) / (srcRy * srcRy) <= 1)
                    return i;
                const dstCx = (dstP0.x + dstP1.x) / 2;
                const dstCy = (dstP0.y + dstP1.y) / 2;
                const dstRx = Math.abs(dstP1.x - dstP0.x) / 2 + pad;
                const dstRy = Math.abs(dstP1.y - dstP0.y) / 2 + pad;
                dx = mx - dstCx;
                dy = my - dstCy;
                if (dstRx > 0 && dstRy > 0 && (dx * dx) / (dstRx * dstRx) + (dy * dy) / (dstRy * dstRy) <= 1)
                    return i;
            } else {
                const srcBounds = getRectBounds(srcP0, srcP1);
                const dstBounds = getRectBounds(dstP0, dstP1);
                if (mx >= srcBounds.x1 - pad && mx <= srcBounds.x2 + pad && my >= srcBounds.y1 - pad && my <= srcBounds.y2 + pad)
                    return i;
                if (mx >= dstBounds.x1 - pad && mx <= dstBounds.x2 + pad && my >= dstBounds.y1 - pad && my <= dstBounds.y2 + pad)
                    return i;
            }
        }
    }
    return -1;
}

/**
 * Checks if a point (mx, my) is hovering over a resize handle of the given stroke.
 * Returns the handle identifier or "none".
 * Shapes: tl, tr, bl, br, tc, bc, lc, rc
 * Lines: start, end; text: rotate, start, end
 * @param {function} measureTextBoundsFn - Optional callback used for text bounds.
 */
function getStrokeHandleAt(mx, my, stroke, measureTextBoundsFn, viewScale) {
    if (!stroke || !stroke.points || stroke.points.length === 0)
        return "none";
    const inv = 1.0 / Math.max(0.25, viewScale || 1.0);
    const threshold = (Constants.selectionHandleSize + 4) * inv;
    const thresholdSq = threshold * threshold;

    function isNearSquarePoint(pt) {
        return Math.abs(mx - pt.x) <= threshold && Math.abs(my - pt.y) <= threshold;
    }

    function firstNearHandle(handles) {
        for (let i = 0; i < handles.length; i++) {
            if (isNearSquarePoint(handles[i].point))
                return handles[i].name;
        }
        return "none";
    }

    if (stroke.tool === "rect" || stroke.tool === "ellipse" || stroke.tool === "redact" || stroke.tool === "pixelate" || stroke.tool === "spotlight" || stroke.tool === "image") {
        if (stroke.points.length < 2)
            return "none";
        const p0 = stroke.points[0];
        const p1 = stroke.points[stroke.points.length - 1];
        const bounds = getRectBounds(p0, p1);
        const sw = (stroke.tool === "rect" || stroke.tool === "ellipse") ? (stroke.width || 0) : 0;
        const outPad = sw * 0.5 + 4 * inv;
        const x1 = bounds.x1 - outPad;
        const y1 = bounds.y1 - outPad;
        const x2 = bounds.x2 + outPad;
        const y2 = bounds.y2 + outPad;
        const cx = (x1 + x2) / 2;
        const cy = (y1 + y2) / 2;

        return firstNearHandle([
            {
                name: "tl",
                point: {
                    x: x1,
                    y: y1
                }
            },
            {
                name: "tr",
                point: {
                    x: x2,
                    y: y1
                }
            },
            {
                name: "bl",
                point: {
                    x: x1,
                    y: y2
                }
            },
            {
                name: "br",
                point: {
                    x: x2,
                    y: y2
                }
            },
            {
                name: "tc",
                point: {
                    x: cx,
                    y: y1
                }
            },
            {
                name: "bc",
                point: {
                    x: cx,
                    y: y2
                }
            },
            {
                name: "lc",
                point: {
                    x: x1,
                    y: cy
                }
            },
            {
                name: "rc",
                point: {
                    x: x2,
                    y: cy
                }
            }
        ]);
    }

    if (stroke.tool === "line" || stroke.tool === "arrow" || stroke.tool === "highlighter") {
        if (stroke.points.length < 2)
            return "none";
        const p0 = stroke.points[0];
        const p1 = stroke.points[stroke.points.length - 1];
        if (isNearSquarePoint(p0))
            return "start";
        if (isNearSquarePoint(p1))
            return "end";
        return "none";
    }

    if (stroke.tool === "stamp") {
        const hasLeader = stroke.hasLeaderLine && stroke.points.length >= 2;
        const stampPt = hasLeader ? stroke.points[1] : stroke.points[0];
        const stampRadius = stroke.width * Constants.stampRadiusMultiplier + Constants.stampSelectThresholdOffset;
        const dx = mx - stampPt.x;
        const dy = my - stampPt.y;
        if (hasLeader) {
            const anchorPt = stroke.points[0];
            const stampHandlePt = {
                x: stampPt.x - stroke.width * Constants.stampRadiusMultiplier,
                y: stampPt.y - stroke.width * Constants.stampRadiusMultiplier
            };
            if (isNearSquarePoint(anchorPt))
                return "anchor";
            if (isNearSquarePoint(stampHandlePt))
                return "stamp";
            if (dx * dx + dy * dy <= stampRadius * stampRadius)
                return "stampBody";

            if (isPointNearSegment(mx, my, anchorPt, stampPt, thresholdSq))
                return "stampBody";
        } else {
            if (dx * dx + dy * dy <= stampRadius * stampRadius)
                return "stamp";
        }
        return "none";
    }

    if (stroke.tool === "callout" && stroke.points.length === 4) {
        const p0 = stroke.points[0];
        const p1 = stroke.points[1];
        const bounds = getRectBounds(p0, p1);
        const x1 = bounds.x1;
        const y1 = bounds.y1;
        const x2 = bounds.x2;
        const y2 = bounds.y2;
        const cx = (x1 + x2) / 2;
        const cy = (y1 + y2) / 2;

        return firstNearHandle([
            {
                name: "src_tl",
                point: {
                    x: x1,
                    y: y1
                }
            },
            {
                name: "src_tr",
                point: {
                    x: x2,
                    y: y1
                }
            },
            {
                name: "src_bl",
                point: {
                    x: x1,
                    y: y2
                }
            },
            {
                name: "src_br",
                point: {
                    x: x2,
                    y: y2
                }
            },
            {
                name: "src_tc",
                point: {
                    x: cx,
                    y: y1
                }
            },
            {
                name: "src_bc",
                point: {
                    x: cx,
                    y: y2
                }
            },
            {
                name: "src_lc",
                point: {
                    x: x1,
                    y: cy
                }
            },
            {
                name: "src_rc",
                point: {
                    x: x2,
                    y: cy
                }
            }
        ]);
    }

    if (stroke.tool === "text") {
        const textBounds = getTextBBox(stroke, measureTextBoundsFn);
        const frame = getTextTransformFrame(stroke, textBounds);
        const local = inverseRotatePoint({
            x: mx,
            y: my
        }, frame.center, frame.angle);
        const rotationPoint = {
            x: (textBounds.minX + textBounds.maxX) / 2,
            y: textBounds.minY - 24
        };
        if (Math.abs(local.x - rotationPoint.x) <= threshold && Math.abs(local.y - rotationPoint.y) <= threshold) {
            return "rotate";
        }
        if (stroke.isSpeechBubble && stroke.points.length >= 2) {
            if (Math.abs(local.x - stroke.points[0].x) <= threshold && Math.abs(local.y - stroke.points[0].y) <= threshold)
                return "start";
            if (Math.abs(local.x - stroke.points[1].x) <= threshold && Math.abs(local.y - stroke.points[1].y) <= threshold)
                return "end";
        }
        return "none";
    }

    return "none";
}

/**
 * Smooths a polyline using a multi-pass weighted moving average.
 * Each pass replaces every interior point with:
 *   0.25 * prev + 0.5 * current + 0.25 * next
 * Endpoints are kept fixed. Running multiple passes compounds the effect.
 *
 * @param {Array} points - Array of {x, y} points.
 * @param {number} passes - Number of smoothing passes (recommended: 4-8).
 * @returns {Array} New smoothed array of Qt.point objects.
 */
function smoothStrokePoints(points, passes, Qt) {
    if (!points || points.length < 3)
        return points;
    let pts = points;
    for (let p = 0; p < passes; p++) {
        const next = [pts[0]]; // keep start fixed
        for (let i = 1; i < pts.length - 1; i++) {
            next.push(Qt.point(0.25 * pts[i - 1].x + 0.5 * pts[i].x + 0.25 * pts[i + 1].x, 0.25 * pts[i - 1].y + 0.5 * pts[i].y + 0.25 * pts[i + 1].y));
        }
        next.push(pts[pts.length - 1]); // keep end fixed
        pts = next;
    }
    return pts;
}

function getBoundaryColorOrGradient(ctx, rx, ry, rw, rh, offscreenSampler, Qt) {
    if (!offscreenSampler)
        return "transparent";
    const octx = offscreenSampler.getContext("2d");
    const border = 3;
    const sampleX = Math.max(0, Math.min(offscreenSampler.width - 1, rx - border));
    const sampleY = Math.max(0, Math.min(offscreenSampler.height - 1, ry - border));
    const sampleW = Math.max(1, Math.min(offscreenSampler.width - sampleX, rw + border * 2));
    const sampleH = Math.max(1, Math.min(offscreenSampler.height - sampleY, rh + border * 2));

    if (sampleW <= 0 || sampleH <= 0)
        return "transparent";

    let imgData;
    try {
        imgData = octx.getImageData(sampleX, sampleY, sampleW, sampleH);
    } catch (e) {
        return "transparent";
    }
    const data = imgData.data;

    const counts = {};
    let maxCount = 0;
    let dominantColorKey = null;

    for (let y = 0; y < sampleH; y++) {
        for (let x = 0; x < sampleW; x++) {
            const isBorder = (x < border) || (x >= sampleW - border) || (y < border) || (y >= sampleH - border);
            if (isBorder) {
                const idx = (y * sampleW + x) * 4;
                const r = data[idx];
                const g = data[idx + 1];
                const b = data[idx + 2];
                const a = data[idx + 3];
                if (a === 0)
                    continue;

                const qr = Math.round(r / 8) * 8;
                const qg = Math.round(g / 8) * 8;
                const qb = Math.round(b / 8) * 8;

                const key = (qr << 16) | (qg << 8) | qb;
                counts[key] = (counts[key] || 0) + 1;
                if (counts[key] > maxCount) {
                    maxCount = counts[key];
                    dominantColorKey = key;
                }
            }
        }
    }

    if (dominantColorKey === null)
        return "transparent";

    let rSum = 0, gSum = 0, bSum = 0, count = 0;
    for (let y = 0; y < sampleH; y++) {
        for (let x = 0; x < sampleW; x++) {
            const isBorder = (x < border) || (x >= sampleW - border) || (y < border) || (y >= sampleH - border);
            if (isBorder) {
                const idx = (y * sampleW + x) * 4;
                const r = data[idx];
                const g = data[idx + 1];
                const b = data[idx + 2];
                const a = data[idx + 3];
                if (a === 0)
                    continue;

                const qr = Math.round(r / 8) * 8;
                const qg = Math.round(g / 8) * 8;
                const qb = Math.round(b / 8) * 8;
                const key = (qr << 16) | (qg << 8) | qb;
                if (key === dominantColorKey) {
                    rSum += r;
                    gSum += g;
                    bSum += b;
                    count++;
                }
            }
        }
    }

    const finalR = Math.round(rSum / count);
    const finalG = Math.round(gSum / count);
    const finalB = Math.round(bSum / count);
    return Qt.rgba(finalR / 255, finalG / 255, finalB / 255, 1.0);
}

/**
 * Formats a color object into a hex string (#RRGGBB).
 * @param {object} color - The QML color object.
 * @returns {string} The formatted hex string.
 */
function formatHexColor(color) {
    if (!color)
        return "#000000";

    // Coerce to string to see if it represents a valid hex color
    const s = String(color).trim();
    const match = s.match(/^#?([a-fA-F0-9]{3,8})$/);
    if (match) {
        let h = match[1];
        if (h.length === 8) {
            h = h.substring(2);
        } else if (h.length === 3) {
            h = h[0] + h[0] + h[1] + h[1] + h[2] + h[2];
        }
        if (h.length === 6) {
            return "#" + h.toUpperCase();
        }
        return "#000000";
    }

    // Otherwise, check if it is a QML color object (has r, g, b)
    if (color && typeof color === "object" && color.r !== undefined) {
        return rgbToHex(color, true);
    }

    return "#000000";
}

// ─── 6. Stroke data ───────────────────────────────────────────────────────────

const STROKE_COPY_FIELDS = [
    "text", "fontFamily", "isBold", "isItalic", "isUnderline", "lineSpacingRatio",
    "counter", "format", "hasBackground", "cornerRadius", "borderWidth",
    "lineStyle", "arrowLineStyle", "arrowHeadStyle", "redactMode", "redactShape",
    "hasLeaderLine", "isSpeechBubble", "calloutLinkLines", "calloutShape",
    "id", "randomize", "randomSeed", "rotation", "source", "originalAspectRatio", "opacity"
];

function copyStrokeProperties(source, target) {
    if (!source || !target)
        return;
    for (let i = 0; i < STROKE_COPY_FIELDS.length; i++) {
        const key = STROKE_COPY_FIELDS[i];
        if (source[key] !== undefined)
            target[key] = source[key];
    }
}

/**
 * Calculates Euclidean distance between two points {x, y}.
 * @param {object} p1 - First point {x, y}.
 * @param {object} p2 - Second point {x, y}.
 * @returns {number} Distance value.
 */
function distance(p1, p2) {
    if (!p1 || !p2)
        return 0;
    return Math.hypot(p2.x - p1.x, p2.y - p1.y);
}

/**
 * Clamps a numerical value between min and max bounds.
 * @param {number} val - Input value.
 * @param {number} min - Lower bound.
 * @param {number} max - Upper bound.
 * @returns {number} Clamped value.
 */
function clamp(val, min, max) {
    return Math.max(min, Math.min(max, val));
}

/**
 * Returns true when a stroke can render on the lightweight overlay canvas
 * without needing a full baked-layer repaint (pixelate/spotlight sample the base layer).
 * @param {object} stroke - Stroke object.
 * @returns {boolean}
 */
function isOverlaySafe(stroke) {
    return Boolean(stroke) && stroke.tool !== "pixelate" && stroke.tool !== "spotlight";
}

/**
 * Positions a popover horizontally around an anchor while keeping it in bounds.
 * @param {number} containerWidth - Available parent width.
 * @param {number} popoverWidth - Popover width.
 * @param {number} anchorX - Anchor center x.
 * @param {number} margin - Minimum edge margin.
 * @returns {number} Clamped popover x position.
 */
function popoverX(containerWidth, popoverWidth, anchorX, margin) {
    const edgeMargin = margin === undefined ? 10 : margin;
    return clamp(anchorX - popoverWidth / 2, edgeMargin, containerWidth - popoverWidth - edgeMargin);
}

/**
 * Positions a popover above or below an anchor based on toolbar placement.
 * @param {number} containerHeight - Available parent height.
 * @param {number} popoverHeight - Popover height.
 * @param {number} anchorY - Anchor y.
 * @param {string} toolbarPosition - Main toolbar position.
 * @param {number} margin - Minimum edge margin.
 * @param {number} offset - Distance from anchor.
 * @returns {number} Clamped popover y position.
 */
function popoverY(containerHeight, popoverHeight, anchorY, toolbarPosition, margin, offset) {
    const edgeMargin = margin === undefined ? 10 : margin;
    const anchorOffset = offset === undefined ? 20 : offset;
    const targetY = toolbarPosition === "bottom" ? anchorY - popoverHeight - anchorOffset : anchorY + anchorOffset;
    return clamp(targetY, edgeMargin, containerHeight - popoverHeight - edgeMargin);
}

/**
 * Compares two colors case-insensitively.
 * @param {any} a - First color value.
 * @param {any} b - Second color value.
 * @returns {boolean} True when both values represent the same color string.
 */
function colorsEqual(a, b) {
    if (!a || !b)
        return false;
    return a.toString().toLowerCase() === b.toString().toLowerCase();
}

/**
 * Finds the index of a color inside a palette slot list.
 * @param {Array} slots - Color slot array.
 * @param {any} color - Target color value.
 * @returns {number} Matching slot index, or -1 if not found.
 */
function findColorSlotIndex(slots, color) {
    if (!slots || !color)
        return -1;
    return slots.findIndex(slot => colorsEqual(slot, color));
}

/**
 * Computes the destination end point of a callout zoomed relative to its source rect.
 * @param {object} srcP0 - Source rect start point.
 * @param {object} srcP1 - Source rect end point.
 * @param {object} dstP0 - Destination rect start point.
 * @param {number} zoom - Zoom factor (e.g., 2.0 for 200%).
 * @returns {{x: number, y: number}} Destination end point coordinates.
 */
function computeCalloutDestEnd(srcP0, srcP1, dstP0, zoom) {
    return {
        x: dstP0.x + Math.abs(srcP1.x - srcP0.x) * zoom,
        y: dstP0.y + Math.abs(srcP1.y - srcP0.y) * zoom
    };
}

/**
 * Computes shared frame drop-shadow parameters for both live preview and export.
 * @param {number} strength - Shadow strength (0..100).
 * @param {number} w - Frame content width.
 * @param {number} h - Frame content height.
 * @param {number} [scale=1] - Export/display scale divisor.
 * @returns {{opacity: number, blur: number, offsetY: number}} Shadow parameters.
 */
function getFrameShadowParams(strength, w, h, scale) {
    const s = (scale !== undefined && scale > 0) ? scale : 1.0;
    const t = Math.max(0, strength) / 100.0;
    const minSide = Math.min(w, h);
    return {
        opacity: Math.min(0.65, t * 0.55),
        blur: t * (Math.min(48, minSide * 0.15) / s),
        offsetY: t * (Math.min(20, minSide * 0.06) / s)
    };
}

/**
 * Clones a stroke object with its tool-specific properties and supplied points array.
 * @param {object} stroke - Source stroke object.
 * @param {string} fallbackColor - Fallback color string when stroke.color is missing.
 * @param {Array} points - New points array for the clone.
 * @returns {object} Cloned stroke object.
 */
function cloneStroke(stroke, fallbackColor, points) {
    const copy = {
        "tool": stroke.tool,
        "color": stroke.color ? stroke.color.toString() : fallbackColor,
        "width": stroke.width,
        "points": points
    };
    copyStrokeProperties(stroke, copy);
    return copy;
}

/**
 * Returns the next unused stamp id across strokes, respecting a minimum counter.
 * @param {Array} strokes - Current strokes list.
 * @param {number} minId - Current stampIdCounter lower bound.
 * @returns {number} Next unique stamp id.
 */
function getNextStampId(strokes, minId) {
    let maxId = 0;
    for (let i = 0; i < strokes.length; i++) {
        const stroke = strokes[i];
        if (!stroke || stroke.tool !== "stamp")
            continue;
        const id = Number(stroke.id);
        if (isFinite(id))
            maxId = Math.max(maxId, id);
    }
    return Math.max(maxId + 1, minId);
}

/**
 * Applies shared rectangle resize rules used by shapes and callouts.
 * @param {object} p0 - First endpoint.
 * @param {object} p1 - Second endpoint.
 * @param {string} handle - Handle name (tl, tr, bl, br, tc, bc, lc, rc).
 * @param {number} dx - Pointer delta x.
 * @param {number} dy - Pointer delta y.
 * @param {boolean} keepSquare - Lock aspect ratio on corners.
 * @param {number} [targetRatio=1] - Aspect ratio when keepSquare is true.
 * @param {object} qt - Qt global for Qt.point creation.
 * @returns {{start: object, end: object}} Resized endpoints.
 */
function resizeRectEndpoints(p0, p1, handle, dx, dy, keepSquare, targetRatio, qt) {
    let x1 = Math.min(p0.x, p1.x);
    let y1 = Math.min(p0.y, p1.y);
    let x2 = Math.max(p0.x, p1.x);
    let y2 = Math.max(p0.y, p1.y);
    const minSize = 10;

    switch (handle) {
    case "tl":
        x1 = Math.min(x1 + dx, x2 - minSize);
        y1 = Math.min(y1 + dy, y2 - minSize);
        break;
    case "tr":
        x2 = Math.max(x2 + dx, x1 + minSize);
        y1 = Math.min(y1 + dy, y2 - minSize);
        break;
    case "bl":
        x1 = Math.min(x1 + dx, x2 - minSize);
        y2 = Math.max(y2 + dy, y1 + minSize);
        break;
    case "br":
        x2 = Math.max(x2 + dx, x1 + minSize);
        y2 = Math.max(y2 + dy, y1 + minSize);
        break;
    case "tc":
        y1 = Math.min(y1 + dy, y2 - minSize);
        break;
    case "bc":
        y2 = Math.max(y2 + dy, y1 + minSize);
        break;
    case "lc":
        x1 = Math.min(x1 + dx, x2 - minSize);
        break;
    case "rc":
        x2 = Math.max(x2 + dx, x1 + minSize);
        break;
    }

    if (keepSquare && ["tl", "tr", "bl", "br"].indexOf(handle) !== -1) {
        const ratio = (targetRatio && targetRatio > 0) ? targetRatio : 1.0;
        const currentW = x2 - x1;
        const currentH = y2 - y1;
        if (currentW / Math.max(1, currentH) > ratio) {
            const newH = currentW / ratio;
            if (handle === "tl" || handle === "tr")
                y1 = y2 - newH;
            else
                y2 = y1 + newH;
        } else {
            const newW = currentH * ratio;
            if (handle === "tl" || handle === "bl")
                x1 = x2 - newW;
            else
                x2 = x1 + newW;
        }
    }

    return {
        start: qt.point(p0.x > p1.x ? x2 : x1, p0.y > p1.y ? y2 : y1),
        end: qt.point(p0.x > p1.x ? x1 : x2, p0.y > p1.y ? y1 : y2)
    };
}

/**
 * Snaps a point around a fixed origin to the nearest angle step (default 15 degrees).
 * @param {object} point - Target point.
 * @param {object} fixed - Fixed anchor point.
 * @param {object} qt - Qt global for Qt.point creation.
 * @param {number} [stepRad=Math.PI/12] - Angle snap increment in radians.
 * @returns {object} Snapped point.
 */
function snapPointToAngle(point, fixed, qt, stepRad) {
    const dx = point.x - fixed.x;
    const dy = point.y - fixed.y;
    const length = Math.sqrt(dx * dx + dy * dy);
    if (length === 0)
        return point;
    const snapStep = stepRad || (Math.PI / 12);
    const angle = Math.atan2(dy, dx);
    const snapped = Math.round(angle / snapStep) * snapStep;
    return qt.point(fixed.x + length * Math.cos(snapped), fixed.y + length * Math.sin(snapped));
}

/**
 * Formats an SVG path string for a rounded rectangle.
 * @param {number} x - Left edge.
 * @param {number} y - Top edge.
 * @param {number} w - Width.
 * @param {number} h - Height.
 * @param {number} r - Corner radius.
 * @returns {string} SVG path commands.
 */
function roundedRectSvgPath(x, y, w, h, r) {
    if (r <= 0.5)
        return "M" + x + "," + y + "H" + (x + w) + "V" + (y + h) + "H" + x + "Z";
    return "M" + (x + r) + "," + y
        + "H" + (x + w - r)
        + "A" + r + "," + r + " 0 0 1 " + (x + w) + "," + (y + r)
        + "V" + (y + h - r)
        + "A" + r + "," + r + " 0 0 1 " + (x + w - r) + "," + (y + h)
        + "H" + (x + r)
        + "A" + r + "," + r + " 0 0 1 " + x + "," + (y + h - r)
        + "V" + (y + r)
        + "A" + r + "," + r + " 0 0 1 " + (x + r) + "," + y + "Z";
}

/**
 * Builds an OddEvenFill SVG cutout path for spotlight rectangles, merging overlaps.
 * @param {Array} rects - Scaled spotlight rectangles ({x, y, w, h}).
 * @param {number} width - Viewport width.
 * @param {number} height - Viewport height.
 * @param {number} cornerRadius - Scaled corner radius for non-overlapping rects.
 * @returns {string} SVG path string, or empty string if no rects.
 */
function buildSpotlightSvgPath(rects, width, height, cornerRadius) {
    if (!rects || rects.length === 0 || width <= 0 || height <= 0)
        return "";

    let d = "M0,0H" + width + "V" + height + "H0Z";

    let overlaps = false;
    for (let i = 0; i < rects.length && !overlaps; i++) {
        for (let j = i + 1; j < rects.length; j++) {
            const a = rects[i], b = rects[j];
            if (a.x < b.x + b.w && a.x + a.w > b.x && a.y < b.y + b.h && a.y + a.h > b.y) {
                overlaps = true;
                break;
            }
        }
    }
    if (!overlaps) {
        for (let i = 0; i < rects.length; i++) {
            const rc = rects[i];
            const rr = Math.min(cornerRadius, Math.min(rc.w, rc.h) / 2);
            d += roundedRectSvgPath(rc.x, rc.y, rc.w, rc.h, rr);
        }
        return d;
    }

    const ys = [];
    for (let i = 0; i < rects.length; i++)
        ys.push(rects[i].y, rects[i].y + rects[i].h);
    ys.sort((a, b) => a - b);
    for (let i = 0; i < ys.length - 1; i++) {
        const y0 = ys[i], y1 = ys[i + 1];
        if (y1 - y0 <= 0.01)
            continue;
        const intervals = [];
        for (let j = 0; j < rects.length; j++) {
            const rc = rects[j];
            if (rc.y <= y0 + 0.01 && rc.y + rc.h >= y1 - 0.01)
                intervals.push([rc.x, rc.x + rc.w]);
        }
        if (intervals.length === 0)
            continue;
        intervals.sort((a, b) => a[0] - b[0]);
        let curL = intervals[0][0], curR = intervals[0][1];
        for (let j = 1; j < intervals.length; j++) {
            if (intervals[j][0] <= curR + 0.01) {
                if (intervals[j][1] > curR)
                    curR = intervals[j][1];
            } else {
                d += "M" + curL + "," + y0 + "H" + curR + "V" + y1 + "H" + curL + "Z";
                curL = intervals[j][0];
                curR = intervals[j][1];
            }
        }
        d += "M" + curL + "," + y0 + "H" + curR + "V" + y1 + "H" + curL + "Z";
    }
    return d;
}
