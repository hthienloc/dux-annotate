.pragma library

function metrics(gridW, gap) {
    const safeW = Math.max(0, gridW);
    const cols = safeW >= 620 ? 3 : 2;
    const cellTileW = Math.max(0, (safeW - gap * (cols - 1)) / cols);
    const tileH = Math.round(Math.max(140, cellTileW) * 10 / 16);
    const cellW = cols > 0 ? Math.floor(safeW / cols) : 0;
    return {
        "cols": cols,
        "gap": gap,
        "cellTileW": cellTileW,
        "tileH": tileH,
        "cellW": cellW
    };
}

function tileInnerX(m, colIdx) {
    return Math.max(0, colIdx * (m.cellW - m.cellTileW) / Math.max(1, m.cols - 1));
}

function tileOffset(m, index) {
    const colIdx = index % m.cols;
    const rowIdx = Math.floor(index / m.cols);
    return {
        "x": colIdx * m.cellW + tileInnerX(m, colIdx),
        "y": rowIdx * (m.tileH + m.gap)
    };
}
