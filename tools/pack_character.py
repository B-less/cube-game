"""Packs a character into one mesh with one material, fitted to the game's skeleton.

A character is a list of pieces: (bones, positions, normals, colour, glow, rough, metal,
lit, sway). Positions are in game axes, standing with the arms out, as in rig.json.
Everything the shader needs travels in the vertices, so a whole body is one draw call:
  COLOR   the colour (sRGB), alpha 0 where a friend's colour goes
  UV      glow / 4, roughness
  UV2     metal, how much it flutters
"""
import json, os, struct
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
RIG = json.load(open(os.path.join(HERE, "rig.json")))
BONES = list(RIG)


def rest(bone):
    r, m = RIG[bone], np.eye(4)
    m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = r["x"], r["y"], r["z"], r["at"]
    return m


def weights(chain, p, soft=0.055):
    """Follow one bone, or bend smoothly from each bone of a chain to the next."""
    w = np.zeros((len(p), len(BONES)))
    left = np.ones(len(p))
    for a, b in zip(chain, chain[1:]):
        m = rest(b)
        k = np.clip((p - m[:3, 3]) @ m[:3, 1] / (2 * soft) + .5, 0, 1)
        k = k * k * (3 - 2 * k)
        w[:, BONES.index(a)] = left * (1 - k)
        left = left * k
    w[:, BONES.index(chain[-1])] = left
    return w


def srgb(c):
    c = np.clip(np.asarray(c, float), 0, 1)
    return np.where(c <= .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055)


def save(name, pieces, folder="characters", skin=True):
    """skin=False: a thing that does not bend, such as a weapon. Its pieces have no bones."""
    P, N, C, U, V, W = [], [], [], [], [], []
    for bones, p, n, colour, glow, rough, metal, lit, sway in pieces:
        k = len(p)
        P.append(p), N.append(n)
        C.append(np.tile([*srgb(colour), 0. if lit else 1.], (k, 1)))
        U.append(np.tile([glow / 4, rough], (k, 1)))
        V.append(np.column_stack([np.full(k, metal), np.broadcast_to(sway, k)]))
        W.append(weights(bones, p) if skin else np.eye(1, len(BONES)).repeat(k, 0))
    P, N, C, U, V, W = (np.concatenate(x) for x in (P, N, C, U, V, W))
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
    J = np.argsort(-W, axis=1)[:, :4]
    K = np.take_along_axis(W, J, 1)
    K /= K.sum(1, keepdims=True)
    # the same corner is stored once
    key = np.round(np.column_stack([P * 2e4, N * 200, C * 255, U * 250, V * 250, J, K * 250])).astype(np.int64)
    _, first, index = np.unique(key, axis=0, return_index=True, return_inverse=True)
    index = index.reshape(-1).astype(np.uint32)
    J[K == 0] = 0
    blob, views, accessors = b"", [], []

    def put(a, kind, comp, target=None, norm=False):
        nonlocal blob
        blob += b"\0" * (-len(blob) % 4)
        v = {"buffer": 0, "byteOffset": len(blob), "byteLength": a.nbytes}
        if target:
            v["target"] = target
        views.append(v)
        acc = {"bufferView": len(views) - 1, "componentType": comp, "count": len(a), "type": kind}
        if norm:
            acc["normalized"] = True
        if kind == "VEC3" and not accessors:
            acc["min"], acc["max"] = a.min(0).tolist(), a.max(0).tolist()
        accessors.append(acc)
        blob += a.tobytes()
        return len(accessors) - 1

    f = np.float32
    at = {"POSITION": put(P[first].astype(f), "VEC3", 5126, 34962), "NORMAL": put(N[first].astype(f), "VEC3", 5126, 34962),
          "COLOR_0": put(np.round(C[first] * 255).astype(np.uint8), "VEC4", 5121, 34962, True),
          "TEXCOORD_0": put(U[first].astype(f), "VEC2", 5126, 34962), "TEXCOORD_1": put(V[first].astype(f), "VEC2", 5126, 34962),
          "JOINTS_0": put(J[first].astype(np.uint8), "VEC4", 5121, 34962), "WEIGHTS_0": put(K[first].astype(f), "VEC4", 5126, 34962)}
    ids = put(index, "SCALAR", 5125, 34963)
    binds = put(np.stack([np.linalg.inv(rest(b)).T for b in BONES]).astype(f), "MAT4", 5126)
    nodes = []
    for b in BONES:
        up = RIG[b]["parent"]
        m = np.linalg.inv(rest(up)) @ rest(b) if up in BONES else rest(b)
        kids = [BONES.index(c) for c in BONES if RIG[c]["parent"] == b]
        nodes.append({"name": b, "matrix": np.round(m.T, 7).reshape(-1).tolist(), **({"children": kids} if kids else {})})
    if not skin:
        nodes = []
        for k in ("JOINTS_0", "WEIGHTS_0"):
            del at[k]
    n = len(BONES) if skin else 0
    nodes += [{"name": "Body", "mesh": 0, **({"skin": 0} if skin else {})}, {"name": name, "children": [BONES.index("pelvis"), n] if skin else [0]}]
    g = {"asset": {"version": "2.0", "generator": "tools/pack_character.py"}, "scene": 0, "scenes": [{"nodes": [n + 1]}], "nodes": nodes,
         "meshes": [{"name": name, "primitives": [{"attributes": at, "indices": ids, "material": 0}]}],
         "materials": [{"name": "body", "pbrMetallicRoughness": {"metallicFactor": 0}}],
         **({"skins": [{"joints": list(range(n)), "inverseBindMatrices": binds, "skeleton": 0}]} if skin else {}),
         "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    j = json.dumps(g).encode()
    j += b" " * (-len(j) % 4)
    blob += b"\0" * (-len(blob) % 4)
    out = os.path.join(HERE, "..", "assets", folder, name + ".glb")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, "wb") as h:
        h.write(struct.pack("<4sII", b"glTF", 2, 28 + len(j) + len(blob)) + struct.pack("<I4s", len(j), b"JSON") + j + struct.pack("<I4s", len(blob), b"BIN\0") + blob)
    print("SAVED", name, len(index) // 3, "triangles", len(first), "corners", os.path.getsize(out) // 1024, "KB")
