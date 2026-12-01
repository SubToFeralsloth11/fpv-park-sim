#!/usr/bin/env python3
"""Download the CC0 assets used by the world (Poly Haven + ambientCG). Idempotent."""
import io, json, os, sys, urllib.request, zipfile
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets")
UA = {"User-Agent": "fpv-park-sim-fetch/1.0"}

HDRI = "kloofendal_48d_partly_cloudy_puresky"
MODELS = [
    "painted_wooden_bench", "street_lamp_01", "metal_trash_can", "outdoor_table_chair_set_01",
    "planter_box_01", "shrub_03", "fern_02", 
    "tree_stump_01", "rollershutter_door", "Barrel_01",
    "wooden_crate_01", "trashbag", "hanging_industrial_lamp", "modern_ceiling_lamp_01", "Sofa_01",
    
    "Shelf_01", "WetFloorSign_01", "fire_hydrant", "plastic_crate_01",
    "round_wooden_table_02", "metal_stool_02", "modern_arm_chair_01",
    "modern_coffee_table_01", "mid_century_lounge_chair", "potted_plant_04", "flower_empodium",
    "planter_box_02", "wooden_picnic_table", "painted_wooden_chair_01",
]
# name -> (ambientCG id, resolution)
TEXTURES = {
    "grass": ("Grass004", "2K"), "dirt": ("Ground037", "2K"), "gravel": ("Gravel023", "2K"),
    "paving": ("PavingStones070", "2K"), "concrete_raw": ("Concrete034", "2K"),
    "concrete_smooth": ("Concrete031", "2K"), "plaster": ("Plaster001", "2K"),
    "woodfloor": ("WoodFloor051", "2K"), "tiles": ("Tiles107", "2K"), "bark": ("Bark012", "2K"),
    "leaf": ("LeafSet023", "2K"), "asphalt": ("Asphalt031", "2K"), "rock": ("Rock030", "2K"),
    "facade": ("Facade006", "1K"),
}
KEEP = ("_Color", "_NormalGL", "_Roughness", "_AmbientOcclusion", "_Opacity")


def get(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120).read()


def save(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)


def fetch_model(mid):
    dst = os.path.join(ROOT, "models", mid)
    if os.path.isdir(dst):
        return mid + " (cached)"
    info = json.loads(get("https://api.polyhaven.com/files/" + mid))["gltf"]["1k"]["gltf"]
    save(os.path.join(dst, mid + ".gltf"), get(info["url"]))
    for rel, inc in info.get("include", {}).items():
        save(os.path.join(dst, rel), get(inc["url"]))
    return mid


def fetch_tex(name):
    aid, res = TEXTURES[name]
    dst = os.path.join(ROOT, "textures", name)
    if os.path.isdir(dst):
        return name + " (cached)"
    z = zipfile.ZipFile(io.BytesIO(get("https://ambientcg.com/get?file=%s_%s-JPG.zip" % (aid, res))))
    for n in z.namelist():
        for k in KEEP:
            if k in n and n.endswith(".jpg"):
                save(os.path.join(dst, name + k.lower() + ".jpg"), z.read(n))
    return name + " <- " + aid


def fetch_hdri():
    dst = os.path.join(ROOT, "hdri", HDRI + "_4k.hdr")
    if os.path.exists(dst):
        return "hdri (cached)"
    url = json.loads(get("https://api.polyhaven.com/files/" + HDRI))["hdri"]["4k"]["hdr"]["url"]
    save(dst, get(url))
    return "hdri"


def safe(fn, arg):
    try:
        return fn(arg) if arg is not None else fn()
    except Exception as e:  # report and keep going; missing assets are listed at the end
        return "FAIL %s %s: %s" % (fn.__name__, arg, e)


if __name__ == "__main__":
    jobs = [(fetch_hdri, None)] + [(fetch_tex, t) for t in TEXTURES] + [(fetch_model, m) for m in MODELS]
    with ThreadPoolExecutor(8) as ex:
        for r in ex.map(lambda j: safe(*j), jobs):
            print(r, flush=True)
