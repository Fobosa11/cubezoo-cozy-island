"""Convert the supplied Meshy USDZ island to an unlit-color GLB for Godot.

The USDZ contains a single untextured mesh (no materials), so we bake a soft
pastel palette from height and surface direction. This keeps the diorama
readable after import while still letting Godot apply its own lighting and
StandardMaterial3D vertex-color albedo.

Requires: pip install usd-core trimesh
Usage: python tools/convert_island_usdz.py [input.usdz] [output.glb]
"""

from __future__ import annotations

import os
import sys

import numpy as np
import trimesh
from pxr import Usd, UsdGeom
from trimesh.visual.material import PBRMaterial


DEFAULT_USDZ = os.path.expanduser(
    r"~/Downloads/Meshy_AI_Whimsical_Island_Haven_20261206_generate.usdz"
)
DEFAULT_GLB = os.path.join(os.path.dirname(__file__), "..", "assets", "models", "island_diorama.glb")


def srgb(hex_value: str) -> np.ndarray:
    value = hex_value.lstrip("#")
    return np.array([int(value[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], dtype=np.float32)


GRASS = srgb("#8ED99B")
GRASS_DARK = srgb("#71BF80")
WATER = srgb("#72C9DB")
SAND = srgb("#E8CFA0")
DIRT = srgb("#A97A57")
DIRT_DARK = srgb("#7C5B43")
WOOD = srgb("#C99767")
CREAM = srgb("#F4E5C8")
LAVENDER = srgb("#B79BDF")
ROOF = srgb("#9A7BC9")


def _mix(a: np.ndarray, b: np.ndarray, t: float) -> np.ndarray:
    return a * (1.0 - t) + b * t


def make_vertex_colors(vertices: np.ndarray, normals: np.ndarray) -> np.ndarray:
    colors = np.zeros((len(vertices), 4), dtype=np.uint8)
    for index, (vertex, normal) in enumerate(zip(vertices, normals)):
        x, y, z = float(vertex[0]), float(vertex[1]), float(vertex[2])
        ny = abs(float(normal[1]))
        upward = ny > 0.30

        if upward:
            if y < -0.175 and ny > 0.62:
                color = WATER
            elif y < 0.24:
                variation = 0.5 + 0.5 * np.sin(x * 31.0 + z * 17.0)
                color = _mix(GRASS, GRASS_DARK, 0.14 + 0.30 * variation)
                if y > 0.16:
                    color = _mix(color, SAND, 0.18)
            else:
                color = _mix(GRASS, CREAM, 0.42)
        else:
            if y < -0.19:
                color = DIRT_DARK
            elif y < 0.045:
                color = _mix(DIRT, DIRT_DARK, 0.15 + 0.25 * (0.5 + 0.5 * np.sin(x * 19.0 - z * 23.0)))
            elif y < 0.16:
                color = _mix(WOOD, DIRT, 0.35)
            elif y < 0.265:
                color = CREAM
            else:
                color = _mix(LAVENDER, ROOF, 0.35)

        # A tiny deterministic tint breaks up otherwise perfectly flat voxels.
        variation = 0.94 + 0.06 * (0.5 + 0.5 * np.sin(x * 73.0 + y * 51.0 + z * 37.0))
        color = np.clip(color * variation, 0.0, 1.0)
        colors[index, :3] = (color * 255.0).astype(np.uint8)
        colors[index, 3] = 255
    return colors


def main() -> int:
    usdz = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else DEFAULT_USDZ)
    output = os.path.abspath(sys.argv[2] if len(sys.argv) > 2 else DEFAULT_GLB)
    if not os.path.isfile(usdz):
        print(f"USDZ not found: {usdz}", file=sys.stderr)
        return 1

    stage = Usd.Stage.Open(usdz)
    mesh_prim = None
    for prim in stage.Traverse():
        if prim.IsA(UsdGeom.Mesh):
            mesh_prim = prim
            break
    if mesh_prim is None:
        print("No mesh in USDZ", file=sys.stderr)
        return 2

    usd_mesh = UsdGeom.Mesh(mesh_prim)
    vertices = np.array(usd_mesh.GetPointsAttr().Get(), dtype=np.float32)
    faces = np.array(usd_mesh.GetFaceVertexIndicesAttr().Get(), dtype=np.int32).reshape(-1, 3)
    mesh = trimesh.Trimesh(vertices=vertices, faces=faces, process=False, validate=False)
    mesh.fix_normals(multibody=True)
    normals = mesh.vertex_normals

    colors = make_vertex_colors(mesh.vertices, normals)
    mesh.visual = trimesh.visual.ColorVisuals(vertex_colors=colors)
    material = PBRMaterial(
        baseColorFactor=[1.0, 1.0, 1.0, 1.0],
        metallicFactor=0.0,
        roughnessFactor=0.88,
        doubleSided=True,
    )
    mesh.visual.material = material
    mesh.export(output)

    print(f"Saved {output} ({os.path.getsize(output)} bytes, {len(mesh.vertices)} verts, {len(mesh.faces)} tris)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
