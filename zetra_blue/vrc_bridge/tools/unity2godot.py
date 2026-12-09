#!/usr/bin/env python3
"""unity2godot: translate a .unitypackage into Godot assets + a VRC Bridge manifest.

No Unity, no Godot editor, no third-party packages. Reads the package directly
(gzip'd tar of <guid>/asset, asset.meta, pathname), copies assets into a Godot
project, converts materials to .tres, and mines prefabs/animations for
DynamicBone / PhysBone / collider / viseme / toggle data, writing
<model>_player.vrcbridge.json in the format addons/vrc_bridge reads.

    python unity2godot.py Avatar.unitypackage /path/to/godot_project [--dest unity_import]
"""
import argparse, io, json, os, re, sys, tarfile
from pathlib import PurePosixPath

BUILTIN_GUID = "0000000000000000f000000000000000"       # Unity built-in Standard shader
MODEL_EXT = (".fbx", ".glb", ".gltf", ".obj", ".dae", ".blend")
TEX_EXT = (".png", ".jpg", ".jpeg", ".tga", ".bmp", ".webp", ".exr", ".hdr")
VISEMES = ["sil", "pp", "ff", "th", "dd", "kk", "ch", "ss", "nn", "rr", "aa", "e", "ih", "oh", "ou"]


# ----------------------------------------------------------------- package
def read_package(path):
    """-> {guid: {"path": 'Assets/..', "data": bytes|None, "meta": str}}"""
    items = {}
    with tarfile.open(path, "r:*") as tf:
        for m in tf:
            if not m.isfile():
                continue
            parts = PurePosixPath(m.name.lstrip("./")).parts
            if len(parts) != 2:
                continue
            guid, kind = parts
            blob = tf.extractfile(m).read()
            e = items.setdefault(guid, {"path": None, "data": None, "meta": ""})
            if kind == "pathname":
                e["path"] = blob.decode("utf-8", "replace").splitlines()[0].strip()
            elif kind == "asset":
                e["data"] = blob
            elif kind == "asset.meta":
                e["meta"] = blob.decode("utf-8", "replace")
    return {g: e for g, e in items.items() if e["path"]}


def safe_rel(p):
    parts = [x for x in PurePosixPath(p.replace("\\", "/")).parts if x not in ("", ".", "..", "/")]
    return "/".join(parts)


# ------------------------------------------------------------- Unity YAML
def _scalar(s):
    s = s.strip()
    if s == "":
        return ""
    if s[0] in "\"'" and s[-1] == s[0] and len(s) >= 2:
        return s[1:-1]
    if re.fullmatch(r"-?\d+", s):
        return int(s)
    if re.fullmatch(r"-?(\d+\.\d*|\.\d+|\d+)([eE][-+]?\d+)?|-?inf|nan", s):
        try:
            return float(s)
        except ValueError:
            pass
    return s


def _split_top(s):
    out, depth, cur, q = [], 0, "", None
    for ch in s:
        if q:
            cur += ch
            q = None if ch == q else q
        elif ch in "\"'":
            q = ch; cur += ch
        elif ch in "{[":
            depth += 1; cur += ch
        elif ch in "}]":
            depth -= 1; cur += ch
        elif ch == "," and depth == 0:
            out.append(cur); cur = ""
        else:
            cur += ch
    if cur.strip():
        out.append(cur)
    return out


def _flow(s):
    s = s.strip()
    if s.startswith("{"):
        d = {}
        for part in _split_top(s[1:-1]):
            k, _, v = part.partition(":")
            k = k.strip()
            d[k] = v.strip() if k == "guid" else _flow(v)   # all-digit guids must stay strings
        return d
    if s.startswith("["):
        return [_flow(p) for p in _split_top(s[1:-1])]
    return _scalar(s)


def _value(s):
    s = s.strip()
    return _flow(s) if s[:1] in "{[" else _scalar(s)


def _parse_block(lines, i, indent):
    """Parse a mapping or list whose items sit at `indent`. Returns (value, next_i)."""
    if i >= len(lines):
        return None, i
    is_list = lines[i][1].startswith("- ") or lines[i][1] == "-"
    res = [] if is_list else {}
    while i < len(lines):
        ind, text = lines[i]
        if ind < indent:
            break
        if ind > indent:
            i += 1
            continue
        if is_list:
            if not (text.startswith("- ") or text == "-"):
                break
            rest = text[2:].strip()
            if rest == "":
                v, i = _parse_block(lines, i + 1, lines[i + 1][0]) if i + 1 < len(lines) and lines[i + 1][0] > indent else (None, i + 1)
            elif re.match(r"^[\w\[\]. -]+:(\s|$)", rest) and not rest.startswith(("{", "[")):
                lines[i] = (indent + 2, rest)       # "- key: v" -> mapping item at deeper indent
                v, i = _parse_block(lines, i, indent + 2)
            else:
                v, i = _value(rest), i + 1
            res.append(v)
        else:
            if text.startswith("- "):
                break
            k, sep, rest = text.partition(":")
            if not sep:
                i += 1
                continue
            k, rest = k.strip(), rest.strip()
            if rest == "":
                nxt = i + 1
                if nxt < len(lines) and (lines[nxt][0] > indent or (lines[nxt][0] == indent and lines[nxt][1].startswith("- "))):
                    v, i = _parse_block(lines, nxt, lines[nxt][0])
                else:
                    v, i = "", nxt
            else:
                v, i = _value(rest), i + 1
            res[k] = v
    return res, i


def parse_unity_yaml(text):
    """-> {fileID(int): (classID, {TypeName: {...}})}"""
    docs, cur, hdr = {}, None, None
    for line in text.splitlines():
        m = re.match(r"^--- !u!(\d+) &(-?\d+)", line)
        if m:
            if hdr:
                docs[hdr[1]] = (hdr[0], _finish(cur))
            hdr, cur = (int(m.group(1)), int(m.group(2))), []
        elif cur is not None and not line.startswith(("%", "#")):
            if line.strip():
                cur.append((len(line) - len(line.lstrip(" ")), line.strip()))
    if hdr:
        docs[hdr[1]] = (hdr[0], _finish(cur))
    return docs


def _finish(lines):
    if not lines:
        return {}
    v, _ = _parse_block(list(lines), 0, lines[0][0])
    return v if isinstance(v, dict) else {}


def comp(doc):
    """Return the body of a parsed document (the single top-level mapping's value)."""
    cid, d = doc
    for _, body in d.items():
        return body if isinstance(body, dict) else {}
    return {}


# ----------------------------------------------------------- scene graph
class Prefab:
    def __init__(self, text):
        self.docs = parse_unity_yaml(text)
        self.go_name, self.tf_go, self.go_tf = {}, {}, {}
        for fid, doc in self.docs.items():
            b = comp(doc)
            if doc[0] == 1:
                self.go_name[fid] = str(b.get("m_Name", ""))
            elif doc[0] in (4, 224):
                g = ref(b.get("m_GameObject"))
                self.tf_go[fid] = g
                self.go_tf[g] = fid

    def name_of_transform(self, fid):
        return self.go_name.get(self.tf_go.get(fid), "")

    def monobehaviours(self):
        for fid, doc in self.docs.items():
            if doc[0] == 114:
                yield fid, comp(doc)


def ref(v):
    return v.get("fileID", 0) if isinstance(v, dict) else 0


def vec3(v, default=(0, 0, 0)):
    if isinstance(v, dict):
        return [float(v.get("x", 0)), float(v.get("y", 0)), float(v.get("z", 0))]
    return list(default)


def extract_rig(prefab, manifest, report):
    """Pull DynamicBone / PhysBone / colliders / viseme data out of one prefab."""
    cols_by_fid = {}
    for fid, b in prefab.monobehaviours():
        go = prefab.go_name.get(ref(b.get("m_GameObject")), "")
        if "m_Bound" in b and "m_Radius" in b and "m_Root" not in b:       # DynamicBoneCollider
            cols_by_fid[fid] = {"id": f"{go}_{fid}", "bone": go, "radius": float(b["m_Radius"]),
                                "height": float(b.get("m_Height", 0)) if b.get("m_Height", 0) > 0 else 0.0,
                                "inside_bounds": b.get("m_Bound", 0) == 1, "offset": vec3(b.get("m_Center"))}
        elif "shapeType" in b and "radius" in b and "rootTransform" not in b:  # VRCPhysBoneCollider
            cols_by_fid[fid] = {"id": f"{go}_{fid}", "bone": go, "radius": float(b["radius"]),
                                "height": float(b.get("height", 0)) if b.get("shapeType") == 1 else 0.0,
                                "inside_bounds": bool(b.get("insideBounds", 0)), "offset": vec3(b.get("position"))}
    manifest["colliders"].extend(cols_by_fid.values())

    for fid, b in prefab.monobehaviours():
        go = prefab.go_name.get(ref(b.get("m_GameObject")), "")
        if "m_Root" in b and "m_Damping" in b:                              # DynamicBone
            root = prefab.name_of_transform(ref(b["m_Root"])) or go
            e = {"m_Root": root, "m_Damping": b.get("m_Damping", 0.1), "m_Elasticity": b.get("m_Elasticity", 0.1),
                 "m_Stiffness": b.get("m_Stiffness", 0.1), "m_Inert": b.get("m_Inert", 0.0),
                 "m_Radius": b.get("m_Radius", 0.0), "m_Gravity": vec3(b.get("m_Gravity")),
                 "m_Force": vec3(b.get("m_Force")), "m_EndOffset": vec3(b.get("m_EndOffset"))}
            cl = [cols_by_fid[ref(c)]["id"] for c in b.get("m_Colliders") or [] if ref(c) in cols_by_fid]
            if cl:
                e["colliders"] = cl
            ex = [prefab.name_of_transform(ref(x)) for x in b.get("m_Exclusions") or []]
            if any(ex):
                e["exclude"] = [x for x in ex if x]
            manifest["dynamic_bones"].append(e)
            report["dynamic_bones"] += 1
        elif "rootTransform" in b and ("pull" in b or "spring" in b):         # VRCPhysBone
            root = prefab.name_of_transform(ref(b["rootTransform"])) or go
            e = {"rootTransform": root, "pull": b.get("pull", 0.2), "spring": b.get("spring", 0.2),
                 "immobile": b.get("immobile", 0.0), "stiffness": b.get("stiffness", 0.2),
                 "radius": b.get("radius", 0.0), "gravity": b.get("gravity", 0.0)}
            cl = [cols_by_fid[ref(c)]["id"] for c in b.get("colliders") or [] if ref(c) in cols_by_fid]
            if cl:
                e["colliders"] = cl
            ex = [prefab.name_of_transform(ref(x)) for x in b.get("ignoreTransforms") or []]
            if any(ex):
                e["exclude"] = [x for x in ex if x]
            manifest["physbones"].append(e)
            report["physbones"] += 1
        elif "VisemeBlendShapes" in b:                                       # VRCAvatarDescriptor
            names = b.get("VisemeBlendShapes") or []
            for k, n in zip(VISEMES, names):
                if n:
                    manifest["visemes"][k] = str(n)
            report["visemes"] = len(manifest["visemes"])


# ------------------------------------------------------- animations -> toggles
def extract_toggles(anim_text, clip_name, toggles, seen):
    docs = parse_unity_yaml(anim_text)
    for doc in docs.values():
        if doc[0] != 74:
            continue
        clip = comp(doc)
        for c in clip.get("m_FloatCurves") or []:
            attr, path = str(c.get("attribute", "")), str(c.get("path", ""))
            if not path:
                continue
            mesh = path.split("/")[-1]
            if attr == "m_IsActive":
                key = ("visibility", mesh, "")
                t = {"name": mesh, "type": "visibility", "mesh": mesh}
            elif attr.startswith("blendShape."):
                shape = attr.split(".", 1)[1]
                key = ("blendshape", mesh, shape)
                t = {"name": f"{mesh}: {shape}", "type": "blendshape", "mesh": mesh, "blendshape": shape}
            else:
                continue
            if key not in seen:
                seen.add(key)
                toggles.append(t)


# ------------------------------------------------------------- materials
def tres_color(c):
    c = c if isinstance(c, dict) else {}
    return "Color(%g, %g, %g, %g)" % (c.get("r", 1), c.get("g", 1), c.get("b", 1), c.get("a", 1))


def convert_material(text, guids, dest, out_path_of):
    """-> (tres_text, shader_res_path or None, material_name)"""
    docs = parse_unity_yaml(text)
    mat = next((comp(d) for d in docs.values() if d[0] == 21), {})
    name = str(mat.get("m_Name", "Material"))
    sg = (mat.get("m_Shader") or {}).get("guid", "")
    saved = mat.get("m_SavedProperties") or {}
    texs = {}
    for ent in saved.get("m_TexEnvs") or []:
        for k, v in ent.items():
            t = (v.get("m_Texture") or {}) if isinstance(v, dict) else {}
            if t.get("guid") in guids:
                texs[k] = t["guid"]
    colors, floats = {}, {}
    for ent in saved.get("m_Colors") or []:
        colors.update(ent)
    for ent in saved.get("m_Floats") or []:
        floats.update(ent)
    shader_res = None
    if sg and sg != BUILTIN_GUID and sg in guids and guids[sg]["path"].lower().endswith(".shader"):
        shader_res = out_path_of(sg)

    ext, body, n = [], [], 1
    def tex(slot):
        nonlocal n
        g = texs.get(slot)
        if not g:
            return None
        ext.append('[ext_resource type="Texture2D" path="%s" id="%d"]' % (out_path_of(g), n))
        n += 1
        return n - 1
    albedo = tex("_MainTex") or tex("_BaseMap")
    normal = tex("_BumpMap")
    emis = tex("_EmissionMap")
    body.append('albedo_color = %s' % tres_color(colors.get("_Color", colors.get("_BaseColor"))))
    if albedo:
        body.append('albedo_texture = ExtResource("%d")' % albedo)
    if normal:
        body += ['normal_enabled = true', 'normal_texture = ExtResource("%d")' % normal]
    if emis or colors.get("_EmissionColor", {}).get("r", 0) > 0:
        body += ['emission_enabled = true', 'emission = %s' % tres_color(colors.get("_EmissionColor"))]
        if emis:
            body.append('emission_texture = ExtResource("%d")' % emis)
    if "_Metallic" in floats:
        body.append("metallic = %g" % floats["_Metallic"])
    if "_Glossiness" in floats:
        body.append("roughness = %g" % (1.0 - floats["_Glossiness"]))
    if floats.get("_Mode", 0) in (1, 2, 3):                   # cutout / fade / transparent
        body.append("transparency = %d" % (2 if floats["_Mode"] == 1 else 1))
        if floats["_Mode"] == 1:
            body.append("alpha_scissor_threshold = %g" % floats.get("_Cutoff", 0.5))
    if floats.get("_Cull") == 0:
        body.append("cull_mode = 2")
    head = '[gd_resource type="StandardMaterial3D" load_steps=%d format=3]\n\n' % (len(ext) + 1)
    return head + "\n".join(ext) + ("\n\n" if ext else "") + '[resource]\nresource_name = "%s"\n' % name + "\n".join(body) + "\n", shader_res, name


# ----------------------------------------------------------------- main
def convert(pkg_path, project, dest="unity_import", log=print):
    guids = read_package(pkg_path)
    out_rel = {g: f"{dest}/{safe_rel(e['path'])}" for g, e in guids.items()}
    res = lambda g: "res://" + out_rel[g]
    report = {"dynamic_bones": 0, "physbones": 0, "visemes": 0, "materials": 0, "files": 0, "warnings": []}
    manifest = {"format": "vrc_bridge/1", "avatar": "", "unity_addons":
                {"gogoloco": False, "gogoloco_nsfw": False, "vrcfury": False, "modular_avatar": False},
                "dynamic_bones": [], "physbones": [], "colliders": [], "shaders": {}, "toggles": [], "visemes": {}}

    # 1. copy assets
    for g, e in guids.items():
        if e["data"] is None:
            continue
        low = e["path"].lower()
        if low.endswith((".cs", ".dll", ".meta")):
            continue
        dst = os.path.join(project, out_rel[g])
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        with open(dst, "wb") as f:
            f.write(e["data"])
        report["files"] += 1
        if low.endswith((".psd", ".tif", ".tiff")):
            report["warnings"].append(f"{e['path']}: Godot can't import this texture format; convert to PNG.")

    # 2. unity add-ons present in the package
    blob = " ".join(e["path"].lower() for e in guids.values())
    ad = manifest["unity_addons"]
    ad["gogoloco"] = "gogoloco" in blob or "goloco" in blob
    ad["vrcfury"] = "vrcfury" in blob
    ad["modular_avatar"] = "modularavatar" in blob or "nadena" in blob
    if ad["gogoloco"] and "nsfw" in blob:
        ad["gogoloco"], ad["gogoloco_nsfw"] = False, True      # they conflict; keep one

    # 3. materials -> .tres (+ shader map)
    for g, e in guids.items():
        if e["data"] is None or not e["path"].lower().endswith(".mat"):
            continue
        tres, shader_res, name = convert_material(e["data"].decode("utf-8", "replace"), guids, dest, res)
        dst = os.path.join(project, os.path.splitext(out_rel[g])[0] + ".tres")
        with open(dst, "w", encoding="utf-8") as f:
            f.write(tres)
        report["materials"] += 1
        if shader_res:
            manifest["shaders"][name] = shader_res

    # 4. prefabs -> rig data, animations -> toggles
    seen = set()
    for g, e in guids.items():
        if e["data"] is None:
            continue
        low = e["path"].lower()
        try:
            if low.endswith(".prefab"):
                extract_rig(Prefab(e["data"].decode("utf-8", "replace")), manifest, report)
            elif low.endswith(".anim"):
                extract_toggles(e["data"].decode("utf-8", "replace"), os.path.basename(low), manifest["toggles"], seen)
        except Exception as ex:                                  # keep going on odd files
            report["warnings"].append(f"{e['path']}: could not parse ({ex}).")

    # 5. write the manifest where Avatar Importer's scene will sit: <model>_player.vrcbridge.json
    models = sorted((g for g in guids if guids[g]["path"].lower().endswith(MODEL_EXT) and guids[g]["data"] is not None),
                    key=lambda g: -len(guids[g]["data"]))
    if models:
        mpath = out_rel[models[0]]
        base = os.path.splitext(mpath)[0]
        manifest["avatar"] = os.path.basename(base)
        report["model"] = "res://" + mpath
    else:
        base = f"{dest}/{os.path.splitext(os.path.basename(pkg_path))[0]}"
        manifest["avatar"] = os.path.basename(base)
        report["warnings"].append("No model file (fbx/glb/...) found in the package.")
    mf = os.path.join(project, base + "_player.vrcbridge.json")
    with open(mf, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent="\t")
    report["manifest"] = "res://" + base + "_player.vrcbridge.json"
    with open(os.path.join(project, base + ".unity2godot_report.json"), "w", encoding="utf-8") as f:
        json.dump(report, f, indent="\t")
    return report


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("package")
    ap.add_argument("project", help="Godot project folder (contains project.godot)")
    ap.add_argument("--dest", default="unity_import", help="folder inside the project (default: unity_import)")
    a = ap.parse_args()
    if not os.path.exists(os.path.join(a.project, "project.godot")):
        print("warning: no project.godot in %s" % a.project, file=sys.stderr)
    r = convert(a.package, a.project, a.dest)
    print(json.dumps(r, indent=2))


if __name__ == "__main__":
    main()
