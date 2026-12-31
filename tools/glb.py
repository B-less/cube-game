"""Writes simple GLB files: name -> triangles with position, normal, uv, uv2 and colour."""
import json, struct
import numpy as np


def save(path, meshes):
    """meshes: {name: (pos, nor, uv, uv2, rgba)}, arrays with one row for every corner, three to a triangle."""
    blob, views, access, out, nodes = b"", [], [], [], []

    def add(a, kind, comp, target, extra={}):
        nonlocal blob
        blob += b"\0" * (-len(blob) % 4)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": a.nbytes, "target": target})
        blob += a.tobytes()
        access.append({"bufferView": len(views) - 1, "componentType": comp, "count": len(a), "type": kind, **extra})
        return len(access) - 1

    for name, (pos, nor, uv, uv2, rgba) in meshes.items():
        rgba = (np.clip(rgba, 0, 1) * 255 + .5).astype(np.uint8)
        key = np.hstack([pos.round(4), nor.round(2), uv.round(3), uv2.round(2), rgba])
        _, first, back = np.unique(key, axis=0, return_index=True, return_inverse=True)
        f = lambda a: a[first].astype(np.float32)
        P, N = f(pos), f(nor)
        N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-6)
        at = {"POSITION": add(P, "VEC3", 5126, 34962, {"min": P.min(0).tolist(), "max": P.max(0).tolist()}),
              "NORMAL": add(N, "VEC3", 5126, 34962), "TEXCOORD_0": add(f(uv), "VEC2", 5126, 34962),
              "TEXCOORD_1": add(f(uv2), "VEC2", 5126, 34962),
              "COLOR_0": add(rgba[first], "VEC4", 5121, 34962, {"normalized": True})}
        idx = add(back.reshape(-1).astype(np.uint32), "SCALAR", 5125, 34963)
        out.append({"name": name, "primitives": [{"attributes": at, "indices": idx}]})
        nodes.append({"name": name, "mesh": len(out) - 1})
        print("%-10s %6d triangles %6d vertices" % (name, len(pos) // 3, len(P)))
    blob += b"\0" * (-len(blob) % 4)
    j = json.dumps({"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": list(range(len(nodes)))}], "nodes": nodes,
                    "meshes": out, "accessors": access, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}).encode()
    j += b" " * (-len(j) % 4)
    with open(path, "wb") as w:
        w.write(struct.pack("<III", 0x46546C67, 2, 28 + len(j) + len(blob)))
        w.write(struct.pack("<II", len(j), 0x4E4F534A) + j + struct.pack("<II", len(blob), 0x004E4942) + blob)
