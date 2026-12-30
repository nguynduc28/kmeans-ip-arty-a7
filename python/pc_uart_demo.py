#!/usr/bin/env python3
"""
PC UART Interactive Demo for FPGA kmeans_ip (Arty A7-35 @ 115200 baud)
Reads TRAINED_CENTROIDS from src_sw/kmeans_dataset.h and compares FPGA output
against Python bit-exact reference model.
"""

import argparse
from pathlib import Path
import re
import time
import serial

from train_kmeans import hw_classify_point


DEFAULT_HEADER = Path(__file__).resolve().parent.parent / "sw" / "kmeans_dataset.h"


def load_centroids_from_header(header_path: Path | str) -> list[tuple[int, int]]:
    with open(header_path, "r", encoding="utf-8") as f:
        txt = f.read()
    m = re.search(r"TRAINED_CENTROIDS\[4\]\[2\]\s*=\s*\{(.*?)\};", txt, re.S)
    if not m:
        raise ValueError("TRAINED_CENTROIDS not found in header")
    pairs = re.findall(r"\{\s*(-?\d+)\s*,\s*(-?\d+)\s*\}", m.group(1))
    return [(int(x), int(y)) for x, y in pairs]


def main() -> None:
    parser = argparse.ArgumentParser(description="PC UART demo for kmeans_ip")
    parser.add_argument("--port", required=True, help="Serial port (e.g. COM15)")
    parser.add_argument("--baud", type=int, default=115200, help="Baud rate (default 115200)")
    parser.add_argument("--send-batch", action="store_true", help="Send sample points automatically")
    args = parser.parse_args()

    centroids = load_centroids_from_header(DEFAULT_HEADER)
    print("Loaded int8 centroids:", centroids)

    with serial.Serial(args.port, args.baud, timeout=0.5) as ser:
        time.sleep(0.2)
        if ser.in_waiting:
            print(ser.read(ser.in_waiting).decode(errors="replace"), end="")

        if args.send_batch:
            samples = [(-70, -60), (70, -55), (-60, 65), (65, 65), (-128, -128), (127, 127)]
            for x, y in samples:
                cid, md2, _ = hw_classify_point(x, y, centroids)
                cmd = f"{x} {y}\r\n".encode()
                ser.write(cmd)
                time.sleep(0.15)
                resp = ser.read(ser.in_waiting).decode(errors="replace").strip()
                print(f"Sent ({x},{y}) | Python golden: C{cid} dist2={md2} | FPGA: {resp}")
            return

        print("Enter '<x> <y>' in [-128..127], 'r' (re-test), 'u' (on-chip update), 's' (stats), 'q' (quit):")
        while True:
            user_in = input("> ").strip()
            if user_in.lower() == "q":
                break
            if not user_in:
                continue
            parts = user_in.split()
            if len(parts) == 2:
                try:
                    x, y = int(parts[0]), int(parts[1])
                    if -128 <= x <= 127 and -128 <= y <= 127:
                        cid, md2, _ = hw_classify_point(x, y, centroids)
                        print(f"[Python Ref] Cluster {cid}, dist2={md2}")
                except ValueError:
                    pass
            ser.write((user_in + "\r\n").encode())
            time.sleep(0.2)
            if ser.in_waiting:
                print(ser.read(ser.in_waiting).decode(errors="replace"))


if __name__ == "__main__":
    main()
