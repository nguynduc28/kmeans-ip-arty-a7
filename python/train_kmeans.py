#!/usr/bin/env python3
"""
K-Means 2D (int8, 4 centroids) PC Training & Bit-Exact Hardware Reference Model
Student: Nguyen Trung Duc (DT070111) - kmeans_ip
"""

from pathlib import Path
import numpy as np


INIT_CENTROIDS = np.array(
    [
        [-10, -10],
        [10, -10],
        [-10, 10],
        [10, 10],
    ],
    dtype=np.int32,
)


def hw_dist2(px: int, py: int, cx: int, cy: int) -> int:
    """9-bit signed delta squared sum -> 18-bit unsigned (max 130050)."""
    dx = int(px) - int(cx)
    dy = int(py) - int(cy)
    return dx * dx + dy * dy


def hw_classify_point(px: int, py: int, centroids) -> tuple[int, int, list[int]]:
    """
    Bit-exact match to kmeans_core.vhd 2-level comparison tree using '<=':
    Compare (0,1) -> best01 (0 wins ties), (2,3) -> best23 (2 wins ties),
    then (best01, best23) -> winner (lowest cluster_id 0 < 1 < 2 < 3 wins ties).
    """
    d = [hw_dist2(px, py, centroids[k][0], centroids[k][1]) for k in range(4)]

    if d[0] <= d[1]:
        b01_id, b01_d = 0, d[0]
    else:
        b01_id, b01_d = 1, d[1]

    if d[2] <= d[3]:
        b23_id, b23_d = 2, d[2]
    else:
        b23_id, b23_d = 3, d[3]

    if b01_d <= b23_d:
        return b01_id, b01_d, d
    return b23_id, b23_d, d


def c_round_div(sum_val: int, cnt: int) -> int:
    """Matches C truncated integer rounding toward nearest integer."""
    if cnt <= 0:
        return 0
    if sum_val >= 0:
        q = (sum_val + (cnt // 2)) // cnt
    else:
        q = -((-sum_val + (cnt // 2)) // cnt)
    return max(-128, min(127, q))


def hw_run_batch(points, centroids):
    """Run hardware bit-exact classification + accumulator update across a batch."""
    labels = []
    min_dists = []
    sum_x = [0, 0, 0, 0]
    sum_y = [0, 0, 0, 0]
    cnt = [0, 0, 0, 0]
    for px, py in points:
        cid, md2, _ = hw_classify_point(int(px), int(py), centroids)
        labels.append(cid)
        min_dists.append(md2)
        sum_x[cid] += int(px)
        sum_y[cid] += int(py)
        cnt[cid] += 1
    return labels, min_dists, sum_x, sum_y, cnt, len(points)


def find_equidistant_tie_point(centroids) -> tuple[int, int] | None:
    """Find an int8 point where dist2 to centroid 0 == centroid 1 == min_dist2."""
    xs = np.arange(-128, 128, dtype=np.int32)[:, None]
    ys = np.arange(-128, 128, dtype=np.int32)[None, :]
    d = []
    for k in range(4):
        dx = xs - int(centroids[k][0])
        dy = ys - int(centroids[k][1])
        d.append(dx * dx + dy * dy)
    tie_mask = (d[0] == d[1]) & (d[0] <= d[2]) & (d[0] <= d[3])
    coords = np.argwhere(tie_mask)
    if len(coords) > 0:
        mid_x = (int(centroids[0][0]) + int(centroids[1][0])) // 2
        mid_y = (int(centroids[0][1]) + int(centroids[1][1])) // 2
        pts = [(int(xs[r, 0]), int(ys[0, c])) for r, c in coords]
        pts.sort(key=lambda p: (p[0] - mid_x) ** 2 + (p[1] - mid_y) ** 2)
        return pts[0]
    return None


def train_float_and_int8(train_pts: np.ndarray):
    """Train K-Means in float64 from INIT_CENTROIDS, then quantize centroids to int8."""
    c_float = INIT_CENTROIDS.astype(np.float64).copy()
    pts_f = train_pts.astype(np.float64)

    float_iters = 0
    float_labels = None
    for it in range(1, 50):
        float_iters = it
        dists = np.sum((pts_f[:, None, :] - c_float[None, :, :]) ** 2, axis=2)
        labels = np.argmin(dists, axis=1)
        new_c = c_float.copy()
        for k in range(4):
            mask = labels == k
            if np.any(mask):
                new_c[k] = np.mean(pts_f[mask], axis=0)
        if np.allclose(new_c, c_float, atol=1e-9):
            float_labels = labels
            break
        c_float = new_c
    else:
        dists = np.sum((pts_f[:, None, :] - c_float[None, :, :]) ** 2, axis=2)
        float_labels = np.argmin(dists, axis=1)

    c_int8 = np.clip(np.rint(c_float), -128, 127).astype(np.int32)
    return c_float, c_int8, float_labels, float_iters


def _marker_svg(
    shape: str,
    x: float,
    y: float,
    r: float,
    fill: str,
    fill_opacity: float = 0.85,
    stroke: str = "none",
    stroke_width: float = 0.0,
) -> str:
    """Return SVG element for distinct geometric markers (circle, triangle, square, diamond)."""
    st = f' stroke="{stroke}" stroke-width="{stroke_width:.2f}"' if stroke != "none" else ""
    if shape == "circle":
        return f'  <circle cx="{x:.2f}" cy="{y:.2f}" r="{r:.2f}" fill="{fill}" fill-opacity="{fill_opacity:.2f}"{st}/>'
    if shape == "triangle":
        h = r * 1.18
        w = r * 1.12
        pts = f"{x:.2f},{y-h:.2f} {x-w:.2f},{y+h*0.78:.2f} {x+w:.2f},{y+h*0.78:.2f}"
        return f'  <polygon points="{pts}" fill="{fill}" fill-opacity="{fill_opacity:.2f}"{st}/>'
    if shape == "square":
        s = r * 1.65
        return f'  <rect x="{x-s/2:.2f}" y="{y-s/2:.2f}" width="{s:.2f}" height="{s:.2f}" fill="{fill}" fill-opacity="{fill_opacity:.2f}"{st}/>'
    # diamond
    d = r * 1.24
    pts = f"{x:.2f},{y-d:.2f} {x+d:.2f},{y:.2f} {x:.2f},{y+d:.2f} {x-d:.2f},{y:.2f}"
    return f'  <polygon points="{pts}" fill="{fill}" fill-opacity="{fill_opacity:.2f}"{st}/>'


def generate_svg(
    svg_path: Path,
    test_points: list[tuple[int, int]],
    labels: list[int],
    init_c: np.ndarray,
    trained_c: np.ndarray,
) -> None:
    """Generate clean Vietnamese vector plot without overlapping labels or slide title."""
    # Muted high-contrast palette + 4 distinct geometric shapes (readable in color & B&W print)
    colors = ["#1d4ed8", "#b91c1c", "#15803d", "#b45309"]
    shapes = ["circle", "triangle", "square", "diamond"]

    W, H = 700, 665
    PAD_L, PAD_R, PAD_T, PAD_B = 68, 28, 22, 118
    PW = W - PAD_L - PAD_R
    PH = H - PAD_T - PAD_B

    def sx(x: float) -> float:
        return PAD_L + ((x + 128.0) / 255.0) * PW

    def sy(y: float) -> float:
        return PAD_T + ((127.0 - y) / 255.0) * PH

    lines = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">',
        '  <rect width="100%" height="100%" fill="#ffffff"/>',
        f'  <rect x="{PAD_L}" y="{PAD_T}" width="{PW}" height="{PH}" fill="#fafafa" stroke="#475569" stroke-width="1.3"/>',
    ]

    # Grid lines and ticks
    for val in [-128, -64, 0, 64, 127]:
        gx = sx(val)
        gy = sy(val)
        stroke = "#64748b" if val == 0 else "#cbd5e1"
        sw = "1.2" if val == 0 else "0.8"
        dash = "" if val == 0 else ' stroke-dasharray="3,3"'
        lines.append(f'  <line x1="{gx:.1f}" y1="{PAD_T}" x2="{gx:.1f}" y2="{PAD_T+PH}" stroke="{stroke}" stroke-width="{sw}"{dash}/>')
        lines.append(f'  <line x1="{PAD_L}" y1="{gy:.1f}" x2="{PAD_L+PW}" y2="{gy:.1f}" stroke="{stroke}" stroke-width="{sw}"{dash}/>')
        lines.append(f'  <text x="{gx:.1f}" y="{PAD_T+PH+18}" text-anchor="middle" font-family="Segoe UI, Arial, sans-serif" font-size="11.5" fill="#1e293b">{val}</text>')
        lines.append(f'  <text x="{PAD_L-9}" y="{gy+4:.1f}" text-anchor="end" font-family="Segoe UI, Arial, sans-serif" font-size="11.5" fill="#1e293b">{val}</text>')

    lines.append(f'  <text x="{PAD_L+PW/2:.1f}" y="{PAD_T+PH+40}" text-anchor="middle" font-family="Segoe UI, Arial, sans-serif" font-size="12.5" font-weight="bold" fill="#0f172a">Tọa độ X (int8)</text>')
    lines.append(f'  <text x="19" y="{PAD_T+PH/2:.1f}" text-anchor="middle" font-family="Segoe UI, Arial, sans-serif" font-size="12.5" font-weight="bold" fill="#0f172a" transform="rotate(-90 19 {PAD_T+PH/2:.1f})">Tọa độ Y (int8)</text>')

    # Plot 120 Gaussian points first, then 8 edge/corner/tie points with dark outline
    for idx, ((px, py), cid) in enumerate(zip(test_points, labels)):
        if idx >= 120:
            continue
        lines.append(_marker_svg(shapes[cid], sx(px), sy(py), 4.0, colors[cid], fill_opacity=0.80))

    for idx in range(120, len(test_points)):
        px, py = test_points[idx]
        cid = labels[idx]
        lines.append(
            _marker_svg(
                shapes[cid],
                sx(px),
                sy(py),
                5.3,
                colors[cid],
                fill_opacity=0.98,
                stroke="#0f172a",
                stroke_width=1.4,
            )
        )

    # Label equidistant tie point idx=124 in empty space below it
    tpx, tpy = test_points[124]
    txp, typ = sx(tpx), sy(tpy)
    lines.append(f'  <line x1="{txp:.1f}" y1="{typ+6:.1f}" x2="{txp:.1f}" y2="{typ+22:.1f}" stroke="#0f172a" stroke-width="1.0"/>')
    lines.append(f'  <rect x="{txp-64:.1f}" y="{typ+21:.1f}" width="128" height="19" rx="2" fill="#ffffff" fill-opacity="0.92" stroke="#64748b" stroke-width="0.7"/>')
    lines.append(f'  <text x="{txp:.1f}" y="{typ+34:.1f}" text-anchor="middle" font-family="Segoe UI, Arial, sans-serif" font-size="10.5" fill="#0f172a">Điểm hòa ({tpx}, {tpy}) → C0</text>')

    # Plot INIT_CENTROIDS (hollow dashed squares) and TRAINED_CENTROIDS (white circle + X)
    # Offset callouts placed strictly outside point clouds to prevent collisions
    callout_pos = [
        (-68, -108),  # C0 below C0 cloud
        (64, -108),   # C1 below C1 cloud
        (-64, 113),   # C2 above C2 cloud
        (65, 16),     # C3 clear space below C3 cloud
    ]
    for k in range(4):
        ix, iy = sx(init_c[k][0]), sy(init_c[k][1])
        lines.append(f'  <rect x="{ix-5.5:.1f}" y="{iy-5.5:.1f}" width="11" height="11" fill="#ffffff" fill-opacity="0.6" stroke="{colors[k]}" stroke-width="1.8" stroke-dasharray="2.5,1.5"/>')

        cx, cy = float(trained_c[k][0]), float(trained_c[k][1])
        tx, ty = sx(cx), sy(cy)
        lx, ly = sx(callout_pos[k][0]), sy(callout_pos[k][1])
        lines.append(f'  <line x1="{tx:.1f}" y1="{ty:.1f}" x2="{lx:.1f}" y2="{ly:.1f}" stroke="#334155" stroke-width="1.0" stroke-dasharray="2,2"/>')

        lines.append(f'  <circle cx="{tx:.1f}" cy="{ty:.1f}" r="8.5" fill="#ffffff" stroke="#0f172a" stroke-width="2.2"/>')
        lines.append(f'  <circle cx="{tx:.1f}" cy="{ty:.1f}" r="6.8" fill="none" stroke="{colors[k]}" stroke-width="1.6"/>')
        lines.append(f'  <line x1="{tx-4.5:.1f}" y1="{ty-4.5:.1f}" x2="{tx+4.5:.1f}" y2="{ty+4.5:.1f}" stroke="#0f172a" stroke-width="2.0"/>')
        lines.append(f'  <line x1="{tx-4.5:.1f}" y1="{ty+4.5:.1f}" x2="{tx+4.5:.1f}" y2="{ty-4.5:.1f}" stroke="#0f172a" stroke-width="2.0"/>')

        lbl = f"C{k} ({int(cx)}, {int(cy)})"
        bw = 94
        bh = 20
        lines.append(f'  <rect x="{lx-bw/2:.1f}" y="{ly-bh/2:.1f}" width="{bw}" height="{bh}" rx="2" fill="#ffffff" fill-opacity="0.95" stroke="{colors[k]}" stroke-width="1.1"/>')
        lines.append(f'  <text x="{lx:.1f}" y="{ly+4:.1f}" text-anchor="middle" font-family="Segoe UI, Arial, sans-serif" font-size="11" font-weight="bold" fill="#0f172a">{lbl}</text>')

    # Legend box (2 clean rows, Vietnamese)
    leg_y = PAD_T + PH + 54
    lines.append(f'  <rect x="{PAD_L}" y="{leg_y}" width="{PW}" height="52" rx="3" fill="#ffffff" stroke="#cbd5e1" stroke-width="1.0"/>')

    row1_y = leg_y + 18
    col_step = PW / 4.0
    for k in range(4):
        mx = PAD_L + 16 + k * col_step
        lines.append(_marker_svg(shapes[k], mx, row1_y - 3, 4.5, colors[k], fill_opacity=0.9))
        lines.append(f'  <text x="{mx+10:.1f}" y="{row1_y+1:.1f}" font-family="Segoe UI, Arial, sans-serif" font-size="11" fill="#0f172a">Cụm {k} ({trained_c[k][0]}, {trained_c[k][1]})</text>')

    row2_y = leg_y + 40
    # Symbol 1: INIT_CENTROIDS
    x1 = PAD_L + 16
    lines.append(f'  <rect x="{x1-5:.1f}" y="{row2_y-8:.1f}" width="10" height="10" fill="none" stroke="#334155" stroke-width="1.6" stroke-dasharray="2.5,1.5"/>')
    lines.append(f'  <text x="{x1+10:.1f}" y="{row2_y+1:.1f}" font-family="Segoe UI, Arial, sans-serif" font-size="10.8" fill="#0f172a">Tâm khởi tạo INIT_CENTROIDS</text>')

    # Symbol 2: TRAINED_CENTROIDS
    x2 = PAD_L + 225
    lines.append(f'  <circle cx="{x2:.1f}" cy="{row2_y-3:.1f}" r="6.5" fill="#ffffff" stroke="#0f172a" stroke-width="1.8"/>')
    lines.append(f'  <line x1="{x2-3.5:.1f}" y1="{row2_y-6.5:.1f}" x2="{x2+3.5:.1f}" y2="{row2_y+0.5:.1f}" stroke="#0f172a" stroke-width="1.6"/>')
    lines.append(f'  <line x1="{x2-3.5:.1f}" y1="{row2_y+0.5:.1f}" x2="{x2+3.5:.1f}" y2="{row2_y-6.5:.1f}" stroke="#0f172a" stroke-width="1.6"/>')
    lines.append(f'  <text x="{x2+11:.1f}" y="{row2_y+1:.1f}" font-family="Segoe UI, Arial, sans-serif" font-size="10.8" fill="#0f172a">Tâm huấn luyện</text>')

    # Symbol 3: 8 edge / tie points
    x3 = PAD_L + 370
    lines.append(f'  <circle cx="{x3:.1f}" cy="{row2_y-3:.1f}" r="4.8" fill="#94a3b8" stroke="#0f172a" stroke-width="1.4"/>')
    lines.append(f'  <text x="{x3+10:.1f}" y="{row2_y+1:.1f}" font-family="Segoe UI, Arial, sans-serif" font-size="10.8" fill="#0f172a">8 điểm góc / biên hòa (viền đậm)</text>')

    lines.append("</svg>")
    svg_path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> None:
    rng = np.random.default_rng(42)

    # 120 points across 4 distinct Gaussian-like clusters in int8 [-128, 127]
    centers = [(-68, -62), (66, -58), (-64, 62), (64, 64)]
    clusters = []
    for cx, cy in centers:
        pts = np.column_stack(
            [
                np.clip(np.rint(rng.normal(cx, 15.0, size=30)), -128, 127),
                np.clip(np.rint(rng.normal(cy, 15.0, size=30)), -128, 127),
            ]
        ).astype(np.int32)
        clusters.append(pts)
    train_pts = np.vstack(clusters)

    c_float, c_int8, float_labels, float_iters = train_float_and_int8(train_pts)

    tie_pt = find_equidistant_tie_point(c_int8)
    if tie_pt is None:
        raise RuntimeError("No equidistant int8 tie point found between C0 and C1!")

    hw_train_labels, _, _, _, _, _ = hw_run_batch(train_pts, c_int8)
    agree = sum(int(fl) == int(hl) for fl, hl in zip(float_labels, hw_train_labels))
    agree_pct = 100.0 * agree / len(train_pts)

    edge_points = [
        (-128, -128),
        (127, 127),
        (-128, 127),
        (127, -128),
        tie_pt,
        (0, 0),
        (int(c_int8[2][0]), int(c_int8[2][1])),
        (int(c_int8[3][0]), int(c_int8[3][1])),
    ]

    all_points: list[tuple[int, int]] = [(int(p[0]), int(p[1])) for p in train_pts] + edge_points
    assert len(all_points) == 128

    g_labels, g_dist2, g_sum_x, g_sum_y, g_cnt, g_total = hw_run_batch(all_points, c_int8)

    _, _, tie_d = hw_classify_point(tie_pt[0], tie_pt[1], c_int8)
    assert tie_d[0] == tie_d[1], f"Tie check failed: d={tie_d}"
    assert g_labels[124] == 0, f"Expected cluster 0 on C0==C1 tie, got {g_labels[124]}"

    curr_c = [[int(INIT_CENTROIDS[k][0]), int(INIT_CENTROIDS[k][1])] for k in range(4)]
    onchip_iters = 0
    for it in range(1, 11):
        onchip_iters = it
        _, _, sx, sy, cnt, _ = hw_run_batch(all_points, curr_c)
        next_c = []
        for k in range(4):
            if cnt[k] > 0:
                next_c.append([c_round_div(sx[k], cnt[k]), c_round_div(sy[k], cnt[k])])
            else:
                next_c.append([curr_c[k][0], curr_c[k][1]])
        if next_c == curr_c:
            break
        curr_c = next_c

    root_dir = Path(__file__).resolve().parent.parent
    header_path = root_dir / "sw" / "kmeans_dataset.h"
    svg_path = root_dir / "python" / "kmeans_clusters.svg"
    png_path = root_dir / "report_latex" / "hinh" / "fig_python_clusters.png"
    header_path.parent.mkdir(parents=True, exist_ok=True)
    svg_path.parent.mkdir(parents=True, exist_ok=True)
    png_path.parent.mkdir(parents=True, exist_ok=True)

    with open(header_path, "w", encoding="utf-8") as f:
        f.write("/* Auto-generated by python/train_kmeans.py (seed=42) */\n")
        f.write("/* Student: Nguyen Trung Duc (DT070111) - Group J kmeans_ip */\n")
        f.write("#ifndef KMEANS_DATASET_H\n")
        f.write("#define KMEANS_DATASET_H\n\n")
        f.write("#include <stdint.h>\n\n")
        f.write(f"#define NUM_TEST_POINTS {len(all_points)}\n")
        f.write("#define TIE_POINT_INDEX 124\n")
        f.write(f"#define GOLDEN_TOTAL_PTS {g_total}U\n\n")

        f.write("static const int8_t INIT_CENTROIDS[4][2] = {\n")
        for k in range(4):
            comma = "," if k < 3 else ""
            f.write(f"    {{{int(INIT_CENTROIDS[k][0])}, {int(INIT_CENTROIDS[k][1])}}}{comma}\n")
        f.write("};\n\n")

        f.write("static const int8_t TRAINED_CENTROIDS[4][2] = {\n")
        for k in range(4):
            comma = "," if k < 3 else ""
            f.write(f"    {{{int(c_int8[k][0])}, {int(c_int8[k][1])}}}{comma}\n")
        f.write("};\n\n")

        f.write("static const int8_t TEST_POINTS[NUM_TEST_POINTS][2] = {\n")
        for i, (px, py) in enumerate(all_points):
            comma = "," if i < len(all_points) - 1 else ""
            f.write(f"    {{{px}, {py}}}{comma}\n")
        f.write("};\n\n")

        f.write("static const uint8_t GOLDEN_LABELS[NUM_TEST_POINTS] = {\n    ")
        for i, lbl in enumerate(g_labels):
            sep = "," if i < len(g_labels) - 1 else ""
            nl = "\n    " if (i % 16 == 15 and i < len(g_labels) - 1) else (" " if sep else "")
            f.write(f"{lbl}{sep}{nl}")
        f.write("\n};\n\n")

        f.write("static const uint32_t GOLDEN_DIST2[NUM_TEST_POINTS] = {\n    ")
        for i, md in enumerate(g_dist2):
            sep = "," if i < len(g_dist2) - 1 else ""
            nl = "\n    " if (i % 8 == 7 and i < len(g_dist2) - 1) else (" " if sep else "")
            f.write(f"{md}U{sep}{nl}")
        f.write("\n};\n\n")

        f.write("static const int32_t GOLDEN_SUM_X[4] = { " + ", ".join(str(v) for v in g_sum_x) + " };\n")
        f.write("static const int32_t GOLDEN_SUM_Y[4] = { " + ", ".join(str(v) for v in g_sum_y) + " };\n")
        f.write("static const uint32_t GOLDEN_CNT[4] = { " + ", ".join(f"{v}U" for v in g_cnt) + " };\n\n")
        f.write("#endif /* KMEANS_DATASET_H */\n")

    generate_svg(svg_path, all_points, g_labels, INIT_CENTROIDS, c_int8)

    png_exported = False
    try:
        import pymupdf

        doc = pymupdf.open(str(svg_path))
        doc[0].get_pixmap(dpi=240).save(str(png_path))
        doc.close()
        png_exported = True
    except ImportError:
        pass

    print("=== K-Means PC Training & Hardware Golden Verification ===")
    print(f"Float convergence iterations : {float_iters}")
    print("Float centroids              :", [tuple(round(float(v), 2) for v in row) for row in c_float])
    print("Quantized int8 centroids     :", [(int(r[0]), int(r[1])) for r in c_int8])
    print(f"Float vs int8 label match    : {agree}/{len(train_pts)} ({agree_pct:.2f}%)")
    print(f"Equidistant tie test point   : {tie_pt} -> dist2={tie_d} -> winner=C{g_labels[124]}")
    print(f"128-pt Golden SUM_X          : {g_sum_x}")
    print(f"128-pt Golden SUM_Y          : {g_sum_y}")
    print(f"128-pt Golden CNT            : {g_cnt} (TOTAL={g_total})")
    print(f"On-chip int8 update iters    : {onchip_iters} -> final={curr_c}")
    print(f"Exported header              : {header_path}")
    print(f"Exported plot (SVG)          : {svg_path}")
    if png_exported:
        print(f"Exported plot (PNG)          : {png_path}")


if __name__ == "__main__":
    main()
