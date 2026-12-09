"""Builds a small synthetic .unitypackage for testing (realistic Unity YAML)."""
import io, tarfile, sys

PREFAB = """%YAML 1.1
%TAG !u! tag:unity3d.com,2011:
--- !u!1 &100
GameObject:
  m_ObjectHideFlags: 0
  m_Component:
  - component: {fileID: 101}
  m_Name: Tail_01
  m_IsActive: 1
--- !u!4 &101
Transform:
  m_GameObject: {fileID: 100}
  m_LocalPosition: {x: 0, y: 1, z: 0}
  m_Children: []
--- !u!1 &200
GameObject:
  m_Component:
  - component: {fileID: 201}
  - component: {fileID: 202}
  m_Name: Head
--- !u!4 &201
Transform:
  m_GameObject: {fileID: 200}
--- !u!114 &202
MonoBehaviour:
  m_GameObject: {fileID: 200}
  m_Script: {fileID: 11500000, guid: aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa, type: 3}
  m_Radius: 0.1
  m_Height: 0.3
  m_Center: {x: 0, y: 0.05, z: 0}
  m_Direction: 0
  m_Bound: 0
--- !u!1 &300
GameObject:
  m_Component:
  - component: {fileID: 301}
  - component: {fileID: 302}
  m_Name: Armature
--- !u!4 &301
Transform:
  m_GameObject: {fileID: 300}
--- !u!114 &302
MonoBehaviour:
  m_GameObject: {fileID: 300}
  m_Script: {fileID: 11500000, guid: bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb, type: 3}
  m_Root: {fileID: 101}
  m_Damping: 0.2
  m_Elasticity: 0.15
  m_Stiffness: 0.3
  m_Inert: 0
  m_Radius: 0.03
  m_Gravity: {x: 0, y: -0.1, z: 0}
  m_Force: {x: 0, y: 0, z: 0}
  m_EndOffset: {x: 0, y: 0, z: 0}
  m_Colliders:
  - {fileID: 202}
  m_Exclusions: []
--- !u!1 &400
GameObject:
  m_Component:
  - component: {fileID: 401}
  - component: {fileID: 402}
  m_Name: Avatar
--- !u!4 &401
Transform:
  m_GameObject: {fileID: 400}
--- !u!114 &402
MonoBehaviour:
  m_GameObject: {fileID: 400}
  m_Script: {fileID: -1, guid: cccccccccccccccccccccccccccccccc, type: 3}
  VisemeBlendShapes:
  - vrc.v_sil
  - vrc.v_pp
  - vrc.v_ff
  - vrc.v_th
  - vrc.v_dd
  - vrc.v_kk
  - vrc.v_ch
  - vrc.v_ss
  - vrc.v_nn
  - vrc.v_rr
  - vrc.v_aa
  - vrc.v_e
  - vrc.v_ih
  - vrc.v_oh
  - vrc.v_ou
--- !u!1 &500
GameObject:
  m_Component:
  - component: {fileID: 501}
  - component: {fileID: 502}
  m_Name: HairRoot
--- !u!4 &501
Transform:
  m_GameObject: {fileID: 500}
--- !u!114 &502
MonoBehaviour:
  m_GameObject: {fileID: 500}
  m_Script: {fileID: -1, guid: dddddddddddddddddddddddddddddddd, type: 3}
  rootTransform: {fileID: 501}
  pull: 0.3
  spring: 0.7
  immobile: 0.1
  stiffness: 0.2
  radius: 0.02
  gravity: 0.05
  colliders: []
  ignoreTransforms: []
"""

MAT = """%YAML 1.1
%TAG !u! tag:unity3d.com,2011:
--- !u!21 &2100000
Material:
  m_Name: Body
  m_Shader: {fileID: 4800000, guid: 11111111111111111111111111111111, type: 3}
  m_SavedProperties:
    serializedVersion: 3
    m_TexEnvs:
    - _MainTex:
        m_Texture: {fileID: 2800000, guid: 22222222222222222222222222222222, type: 3}
        m_Scale: {x: 1, y: 1}
    - _BumpMap:
        m_Texture: {fileID: 0}
    m_Floats:
    - _Metallic: 0.1
    - _Glossiness: 0.6
    m_Colors:
    - _Color: {r: 1, g: 0.8, b: 0.8, a: 1}
    - _EmissionColor: {r: 0, g: 0, b: 0, a: 1}
"""

ANIM_HAT = """%YAML 1.1
%TAG !u! tag:unity3d.com,2011:
--- !u!74 &7400000
AnimationClip:
  m_Name: HatOn
  m_FloatCurves:
  - curve:
      serializedVersion: 2
      m_Curve:
      - serializedVersion: 3
        time: 0
        value: 1
    attribute: m_IsActive
    path: Armature/Hat
    classID: 1
  - curve:
      m_Curve:
      - time: 0
        value: 100
    attribute: blendShape.Smile
    path: Body/Face
    classID: 137
"""

SHADER = 'Shader "Test/Toon" {\n Properties { _Color ("C", Color) = (1,1,1,1) }\n SubShader { Pass { CGPROGRAM\n fixed4 frag (v2f i) : SV_Target { return _Color; }\n ENDCG } } }\n'

def build(out):
    files = {
      "g_prefab": ("Assets/Fox/Fox.prefab", PREFAB.encode()),
      "g_mat": ("Assets/Fox/Body.mat", MAT.encode()),
      "11111111111111111111111111111111": ("Assets/Fox/Toon.shader", SHADER.encode()),
      "22222222222222222222222222222222": ("Assets/Fox/body.png", b"\x89PNG fake"),
      "g_model": ("Assets/Fox/Fox.fbx", b"FBX-FAKE" * 50),
      "g_anim": ("Assets/Fox/HatOn.anim", ANIM_HAT.encode()),
      "g_gogo": ("Assets/GoGo/GoGoLoco/Controller.controller", b"x"),
    }
    with tarfile.open(out, "w:gz") as tf:
        for g, (p, data) in files.items():
            for name, blob in (("asset", data), ("pathname", p.encode()), ("asset.meta", b"fileFormatVersion: 2\nguid: " + g.encode())):
                ti = tarfile.TarInfo(f"{g}/{name}"); ti.size = len(blob)
                tf.addfile(ti, io.BytesIO(blob))

if __name__ == "__main__":
    build(sys.argv[1] if len(sys.argv) > 1 else "test.unitypackage")
