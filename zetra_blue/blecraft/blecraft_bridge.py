"""Zetra Blue <-> Blender bridge.

Blender runs this file itself, in the background (no window):

    blender -b --factory-startup --disable-autoexec [file.blend] --python-exit-code 1 \
            --python blecraft_bridge.py -- '{"mode": "...", ...}'

Modes
  export  the opened .blend  ->  .glb / .gltf   (Blender's own glTF 2.0 exporter, io_scene_gltf2)
  import  a .glb / .gltf / .fbx  ->  a new .blend
  info    print what is inside the opened .blend
  render  render the opened .blend to a PNG (Eevee / Cycles / Workbench)
  script  run a Python file written in Blecraft's Scripting tab

This file only calls Blender's public Python API (bpy). No Blender source is copied into Zetra Blue;
Blender itself (GPL v3) stays a separate program that the user installs.
Result lines start with ZETRA_JSON: so the Godot tool can read them.
"""
import json
import os
import sys

import bpy


def _cfg():
    argv = sys.argv
    if "--" in argv:
        return json.loads(argv[argv.index("--") + 1])
    return {}


def _say(obj):
    print("ZETRA_JSON:" + json.dumps(obj), flush=True)


def _enable(module):
    try:
        import addon_utils
        addon_utils.enable(module, default_set=False)
    except Exception as exc:  # the add-on may already be on, or built in
        print("note: could not enable %s (%s)" % (module, exc))


def _call(op, **kwargs):
    """Calls a Blender operator with only the options that this Blender version still has.
    Blender renames and removes operator options between versions (4.2 to 5.x); unknown ones are skipped
    with a note instead of failing the whole export."""
    try:
        known = set(op.get_rna_type().properties.keys())
    except Exception:
        known = None
    if known is not None:
        for key in list(kwargs):
            if key not in known:
                print("note: this Blender has no option '%s', skipped" % key)
                del kwargs[key]
    return op(**kwargs)


def do_export(cfg):
    _enable("io_scene_gltf2")
    out = cfg["out"]
    os.makedirs(os.path.dirname(out), exist_ok=True)
    fmt = cfg.get("format", "GLB")  # GLB | GLTF_SEPARATE | GLTF_EMBEDDED
    if not hasattr(bpy.ops.export_scene, "gltf"):
        raise RuntimeError("This Blender has no glTF exporter. Enable the 'glTF 2.0 format' add-on in Blender.")
    _call(
        bpy.ops.export_scene.gltf,
        filepath=out,
        export_format=fmt,
        export_yup=bool(cfg.get("yup", True)),
        export_apply=bool(cfg.get("apply", True)),
        export_animations=bool(cfg.get("anim", True)),
        use_selection=bool(cfg.get("selection", False)),
        export_cameras=bool(cfg.get("cameras", False)),
        export_lights=bool(cfg.get("lights", False)),
    )
    if not os.path.exists(out):
        raise RuntimeError("Blender finished but %s was not written" % out)
    _say({"ok": True, "mode": "export", "out": out, "bytes": os.path.getsize(out)})


def do_import(cfg):
    src = cfg["src"]
    out = cfg["out"]
    ext = os.path.splitext(src)[1].lower()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if ext in (".glb", ".gltf"):
        _enable("io_scene_gltf2")
        _call(bpy.ops.import_scene.gltf, filepath=src)
    elif ext == ".fbx":
        # Blender 5.0+ imports FBX with a built-in importer (wm.fbx_import); the old Python one is legacy.
        if hasattr(bpy.ops.wm, "fbx_import"):
            _call(bpy.ops.wm.fbx_import, filepath=src)
        else:
            _enable("io_scene_fbx")
            _call(bpy.ops.import_scene.fbx, filepath=src)
    else:
        raise RuntimeError("Unsupported file type: " + ext)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=out)
    _say({"ok": True, "mode": "import", "out": out, "objects": len(bpy.data.objects)})


def do_info(cfg):
    data = bpy.data
    kinds = {}
    for ob in data.objects:
        kinds[ob.type] = kinds.get(ob.type, 0) + 1
    _say({
        "ok": True,
        "mode": "info",
        "blender": bpy.app.version_string,
        "version": list(bpy.app.version),
        "file": bpy.data.filepath,
        "objects": len(data.objects),
        "object_types": kinds,
        "meshes": len(data.meshes),
        "materials": len(data.materials),
        "images": len(data.images),
        "armatures": len(data.armatures),
        "actions": len(data.actions),
        "scenes": [s.name for s in data.scenes],
    })


def do_render(cfg):
    """Renders the opened .blend to one PNG with Eevee, Cycles or Workbench."""
    scene = bpy.context.scene
    if scene.camera is None:
        raise RuntimeError("This scene has no active camera, so there is nothing to render.")
    engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    want = cfg.get("engine", "EEVEE")
    pick = None
    if want == "CYCLES" and "CYCLES" in engines:
        pick = "CYCLES"
    elif want == "WORKBENCH" and "BLENDER_WORKBENCH" in engines:
        pick = "BLENDER_WORKBENCH"
    else:
        for name in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):  # the id changed in Blender 5.0
            if name in engines:
                pick = name
                break
    if pick:
        scene.render.engine = pick
    scene.render.resolution_x = int(cfg.get("res_x", 1280))
    scene.render.resolution_y = int(cfg.get("res_y", 720))
    scene.render.resolution_percentage = 100
    samples = int(cfg.get("samples", 64))
    try:
        if pick == "CYCLES":
            scene.cycles.samples = samples
        elif pick and pick.startswith("BLENDER_EEVEE"):
            scene.eevee.taa_render_samples = samples
    except Exception as exc:
        print("note: could not set samples (%s)" % exc)
    out = cfg["out"]
    os.makedirs(os.path.dirname(out), exist_ok=True)
    scene.render.image_settings.file_format = "PNG"
    scene.render.use_file_extension = False
    scene.render.filepath = out
    bpy.ops.render.render(write_still=True)
    if not os.path.exists(out):
        raise RuntimeError("Blender finished but %s was not written" % out)
    _say({"ok": True, "mode": "render", "out": out, "engine": scene.render.engine})


def do_script(cfg):
    """Runs a script file the user wrote in the Scripting tab. OUT_BLEND and OUT_GLB are paths it may use."""
    path = cfg["file"]
    with open(path, "r", encoding="utf-8") as fh:
        source = fh.read()
    env = {"__name__": "__main__", "bpy": bpy, "OUT_BLEND": cfg.get("out_blend", ""), "OUT_GLB": cfg.get("out_glb", "")}
    for key in ("OUT_BLEND", "OUT_GLB"):
        if env[key]:
            os.makedirs(os.path.dirname(env[key]), exist_ok=True)
    exec(compile(source, path, "exec"), env)
    _say({"ok": True, "mode": "script"})


def main():
    cfg = _cfg()
    mode = cfg.get("mode", "")
    handlers = {"export": do_export, "import": do_import, "info": do_info, "render": do_render, "script": do_script}
    if mode not in handlers:
        raise RuntimeError("Unknown mode: %r" % mode)
    handlers[mode](cfg)


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        _say({"ok": False, "error": str(exc)})
        raise
