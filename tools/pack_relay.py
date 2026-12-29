"""Relay, made by GPT (tools/relay_runner.glb), as one mesh on the game's skeleton.
    python3 tools/pack_relay.py
"""
import json, os, struct
import numpy as np
import pack_character as pack

d = open(os.path.join(pack.HERE, "relay_runner.glb"), "rb").read()
size = struct.unpack("<I", d[12:16])[0]
g, raw = json.loads(d[20:20 + size]), d[28 + size:]
KIND = {5120: "i1", 5121: "u1", 5122: "<i2", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def read(i):
    a = g["accessors"][i]
    v = g["bufferViews"][a["bufferView"]]
    return np.frombuffer(raw, KIND[a["componentType"]], a["count"] * WIDE[a["type"]], v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(a["count"], -1)


skin = g["skins"][0]
names = [g["nodes"][j]["name"] for j in skin["joints"]]
bind = read(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
pieces = []
for mesh in g["meshes"]:
    for p in mesh["primitives"]:
        a = p["attributes"]
        i = read(p["indices"]).reshape(-1)
        joint = read(a["JOINTS_0"])[np.arange(len(read(a["JOINTS_0"]))), read(a["WEIGHTS_0"]).argmax(1)]
        assert len(set(joint)) == 1, "a piece must follow one bone"
        bone = names[joint[0]]
        m = pack.rest(bone) @ bind[joint[0]] # from GPT's pose to ours
        pos = read(a["POSITION"])[i] @ m[:3, :3].T + m[:3, 3]
        n = read(a["NORMAL"])[i] @ m[:3, :3].T
        k = g["materials"][p["material"]]
        b = k["pbrMetallicRoughness"]
        glow = k.get("extensions", {}).get("KHR_materials_emissive_strength", {}).get("emissiveStrength", 1.0) if "emissiveFactor" in k else 0.0
        pieces.append(([bone], pos, n, b["baseColorFactor"][:3], glow, b.get("roughnessFactor", 1), b.get("metallicFactor", 1), k["name"] == "mint", 0.0))
if __name__ == "__main__":
    pack.save("relay", pieces)
    for bone in pack.BONES:
        q = [x[1] for x in pieces if x[0] == [bone]]
        if q:
            q = np.concatenate(q)
            print(f"{bone:12s}", q.min(0).round(3), q.max(0).round(3))
    print({m["name"]: m.get("emissiveFactor") for m in g["materials"] if "emissiveFactor" in m}, [m["name"] for m in g["materials"]])
