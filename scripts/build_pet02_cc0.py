#!/usr/bin/env python3
"""Bake pet_02 CC0 OBJ + 1024 albedo into Luau tables for the sample pack.

Keeps per-face-corner UV indices from the OBJ. Does not split by material.
"""

from __future__ import annotations

import hashlib
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ASSET = ROOT / "assets" / "pet02-cc0"
OUT = ROOT / "src" / "ReplicatedStorage" / "Pet02Cc0"
EXPECTED_GLB = "23b9d32796651b697cb88db5f552c4a467be4be1b51e8614e638208739dbffd6"
TARGET_HEIGHT = 3.6  # studs; readable next to the 3–4 stud lobby statues


def sha256(path: Path) -> str:
	h = hashlib.sha256()
	h.update(path.read_bytes())
	return h.hexdigest()


def parse_obj(path: Path):
	verts: list[tuple[float, float, float]] = []
	uvs: list[tuple[float, float]] = []
	norms: list[tuple[float, float, float]] = []
	faces: list[list[tuple[int, int, int]]] = []
	with path.open() as fh:
		for line in fh:
			if line.startswith("v "):
				x, y, z = map(float, line.split()[1:4])
				verts.append((x, y, z))
			elif line.startswith("vt "):
				u, v = map(float, line.split()[1:3])
				uvs.append((u, v))
			elif line.startswith("vn "):
				x, y, z = map(float, line.split()[1:4])
				norms.append((x, y, z))
			elif line.startswith("f "):
				corners = []
				for tok in line.split()[1:]:
					bits = tok.split("/")
					vi = int(bits[0])
					ti = int(bits[1]) if len(bits) > 1 and bits[1] else 0
					ni = int(bits[2]) if len(bits) > 2 and bits[2] else 0
					corners.append((vi, ti, ni))
				if len(corners) != 3:
					raise SystemExit(f"expected triangles, got {len(corners)}")
				faces.append(corners)
	return verts, uvs, norms, faces


def fmt_nums(values: list[float], per_line: int = 12) -> str:
	chunks = []
	line: list[str] = []
	for i, value in enumerate(values, 1):
		line.append(f"{value:.6f}")
		if i % per_line == 0:
			chunks.append("\t\t" + ", ".join(line) + ",")
			line = []
	if line:
		chunks.append("\t\t" + ", ".join(line) + ",")
	return "\n".join(chunks)


def fmt_ints(values: list[int], per_line: int = 18) -> str:
	chunks = []
	line: list[str] = []
	for i, value in enumerate(values, 1):
		line.append(str(value))
		if i % per_line == 0:
			chunks.append("\t\t" + ", ".join(line) + ",")
			line = []
	if line:
		chunks.append("\t\t" + ", ".join(line) + ",")
	return "\n".join(chunks)


def decode_png_rgba(path: Path) -> tuple[int, int, bytes]:
	data = path.read_bytes()
	if data[:8] != b"\x89PNG\r\n\x1a\n":
		raise SystemExit(f"not a PNG: {path}")
	pos = 8
	idat = b""
	width = height = color = None
	while pos < len(data):
		length = struct.unpack(">I", data[pos : pos + 4])[0]
		ctype = data[pos + 4 : pos + 8]
		chunk = data[pos + 8 : pos + 8 + length]
		if ctype == b"IHDR":
			width, height, bit_depth, color, _comp, _filt, interlace = struct.unpack(">IIBBBBB", chunk)
			if bit_depth != 8 or interlace != 0 or color not in (2, 6):
				raise SystemExit("albedo PNG must be 8-bit RGB/RGBA non-interlaced")
		elif ctype == b"IDAT":
			idat += chunk
		elif ctype == b"IEND":
			break
		pos += 12 + length
	if width is None or height is None or color is None:
		raise SystemExit("PNG missing IHDR")
	raw = zlib.decompress(idat)
	bpp = 4 if color == 6 else 3
	stride = width * bpp
	prev = bytearray(stride)
	out = bytearray()
	i = 0

	def paeth(a: int, b: int, c: int) -> int:
		p = a + b - c
		pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
		if pa <= pb and pa <= pc:
			return a
		if pb <= pc:
			return b
		return c

	for _y in range(height):
		filt = raw[i]
		i += 1
		row = bytearray(raw[i : i + stride])
		i += stride
		if filt == 1:
			for x in range(stride):
				left = row[x - bpp] if x >= bpp else 0
				row[x] = (row[x] + left) & 255
		elif filt == 2:
			for x in range(stride):
				row[x] = (row[x] + prev[x]) & 255
		elif filt == 3:
			for x in range(stride):
				left = row[x - bpp] if x >= bpp else 0
				row[x] = (row[x] + ((left + prev[x]) // 2)) & 255
		elif filt == 4:
			for x in range(stride):
				left = row[x - bpp] if x >= bpp else 0
				up = prev[x]
				ul = prev[x - bpp] if x >= bpp else 0
				row[x] = (row[x] + paeth(left, up, ul)) & 255
		elif filt != 0:
			raise SystemExit(f"bad PNG filter {filt}")
		if bpp == 4:
			out.extend(row)
		else:
			for x in range(0, stride, 3):
				out.extend((row[x], row[x + 1], row[x + 2], 255))
		prev = row
	return width, height, bytes(out)


def rle_palette(rgba: bytes) -> tuple[list[int], list[int]]:
	palette: list[tuple[int, int, int, int]] = []
	index: dict[tuple[int, int, int, int], int] = {}
	runs: list[int] = []
	prev = None
	count = 0
	for i in range(0, len(rgba), 4):
		pix = (rgba[i], rgba[i + 1], rgba[i + 2], rgba[i + 3])
		if pix not in index:
			index[pix] = len(palette) + 1
			palette.append(pix)
		pid = index[pix]
		if pid == prev and count < 65535:
			count += 1
		else:
			if prev is not None:
				runs.extend((count, prev))
			prev = pid
			count = 1
	if prev is not None:
		runs.extend((count, prev))
	flat_pal: list[int] = []
	for pix in palette:
		flat_pal.extend(pix)
	return flat_pal, runs


def main() -> None:
	glb = ASSET / "pet_02_spark_fox_cc0.glb"
	obj = ASSET / "pet_02_spark_fox_cc0.obj"
	png = ASSET / "pet_02_spark_fox_albedo_1024.png"
	got = sha256(glb)
	if got != EXPECTED_GLB:
		raise SystemExit(f"GLB sha256 mismatch: {got}")

	verts, uvs, norms, faces = parse_obj(obj)
	ys = [v[1] for v in verts]
	min_y, max_y = min(ys), max(ys)
	if abs(min_y) > 1e-6:
		raise SystemExit(f"expected OBJ min Y = 0 (feet), got {min_y}")
	height = max_y - min_y
	scale = TARGET_HEIGHT / height

	# This CC0 OBJ is Y-up, feet at Y=0, snout toward +X. Map 1:1 into Roblox Y-up.
	# Keep original winding: top faces already point +Y, snout faces already point +X.
	# Flip V: OBJ origin is bottom-left; Roblox EditableMesh UV origin is top-left.
	out_verts: list[float] = []
	for x, y, z in verts:
		out_verts.extend((x * scale, (y - min_y) * scale, z * scale))

	out_uvs: list[float] = []
	for u, v in uvs:
		out_uvs.extend((u, 1.0 - v))

	out_norms: list[float] = []
	for x, y, z in norms:
		out_norms.extend((x, y, z))

	face_ints: list[int] = []
	for corners in faces:
		for vi, ti, ni in corners:
			if ti <= 0 or ni <= 0:
				raise SystemExit("OBJ face is missing UV or normal; refusing to drop texture coords")
			face_ints.extend((vi, ti, ni))

	OUT.mkdir(parents=True, exist_ok=True)
	mesh_path = OUT / "Mesh.lua"
	mesh_path.write_text(
		"\n".join(
			[
				"--!strict",
				"-- Generated by scripts/build_pet02_cc0.py. Do not edit by hand.",
				"-- Source: assets/pet02-cc0/pet_02_spark_fox_cc0.obj",
				f"-- GLB sha256 {EXPECTED_GLB}",
				"-- Axes: OBJ Y-up, min Y = 0, facing +X. Scale to TARGET_HEIGHT studs.",
				"-- UVs are per face corner; V flipped for Roblox top-left origin.",
				"return {",
				f"\tvertexCount = {len(verts)},",
				f"\tuvCount = {len(uvs)},",
				f"\tnormalCount = {len(norms)},",
				f"\tfaceCount = {len(faces)},",
				f"\tscale = {scale:.6f},",
				f"\theight = {TARGET_HEIGHT:.6f},",
				'\tsourceGlbSha256 = "23b9d32796651b697cb88db5f552c4a467be4be1b51e8614e638208739dbffd6",',
				"\tvertices = {",
				fmt_nums(out_verts),
				"\t},",
				"\tuvs = {",
				fmt_nums(out_uvs),
				"\t},",
				"\tnormals = {",
				fmt_nums(out_norms),
				"\t},",
				"\t-- Packed as vi, ti, ni for each of 3 corners.",
				"\tfaces = {",
				fmt_ints(face_ints),
				"\t},",
				"}",
				"",
			]
		),
		encoding="utf-8",
	)

	width, height, rgba = decode_png_rgba(png)
	if width != 1024 or height != 1024:
		raise SystemExit(f"expected 1024 albedo, got {width}x{height}")
	palette, runs = rle_palette(rgba)
	albedo_path = OUT / "Albedo.lua"
	albedo_path.write_text(
		"\n".join(
			[
				"--!strict",
				"-- Generated by scripts/build_pet02_cc0.py. Do not edit by hand.",
				"-- 1024x1024 derived albedo, palette + RLE of the PNG pixels.",
				"-- EditableImage max is 1024. Client rebuilds the RGBA buffer locally.",
				"return {",
				"\twidth = 1024,",
				"\theight = 1024,",
				f'\tsha256 = "{sha256(png)}",',
				f"\tpaletteCount = {len(palette) // 4},",
				f"\trunCount = {len(runs) // 2},",
				"\tpalette = {",
				fmt_ints(palette, 16),
				"\t},",
				"\t-- Packed as count, paletteIndex (1-based).",
				"\truns = {",
				fmt_ints(runs, 16),
				"\t},",
				"}",
				"",
			]
		),
		encoding="utf-8",
	)
	print(f"wrote {mesh_path} ({mesh_path.stat().st_size} bytes)")
	print(f"wrote {albedo_path} ({albedo_path.stat().st_size} bytes)")
	print(f"verts={len(verts)} uvs={len(uvs)} norms={len(norms)} faces={len(faces)} scale={scale:.4f}")


if __name__ == "__main__":
	main()
