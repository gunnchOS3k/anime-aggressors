"""Still reviews of the saved Rosamere blends. Does not rebuild the mesh."""
import math
import os
from pathlib import Path

import bpy
from mathutils import Vector

OUT = Path(os.environ["ROSE_PREVIEW"])
HERE = Path(__file__).resolve().parent
OUT.mkdir(parents=True, exist_ok=True)


def still(name: str) -> None:
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 640
    scene.render.resolution_y = 800
    scene.render.film_transparent = False
    if scene.world is None:
        scene.world = bpy.data.worlds.new("ReviewWorld")
    scene.world.use_nodes = True
    background = scene.world.node_tree.nodes.get("Background")
    if background is not None:
        background.inputs[0].default_value = (0.05, 0.04, 0.07, 1.0)
    scene.render.filepath = str(OUT / name)
    bpy.ops.render.render(write_still=True)
    print("STILL", name, flush=True)


def aim(yaw_deg: float) -> None:
    scene = bpy.context.scene
    for obj in list(bpy.data.objects):
        if obj.type == "CAMERA":
            bpy.data.objects.remove(obj, do_unlink=True)
    data = bpy.data.cameras.new("Review")
    data.type = "ORTHO"
    data.ortho_scale = 2.55
    cam = bpy.data.objects.new("ReviewCam", data)
    bpy.context.collection.objects.link(cam)
    scene.camera = cam
    yaw = math.radians(yaw_deg)
    cam.location = (math.sin(yaw) * 4.2, -math.cos(yaw) * 4.2, 1.15)
    direction = Vector((0.0, 0.0, 0.95)) - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    if bpy.data.lights:
        return
    light_data = bpy.data.lights.new("ReviewKey", "SUN")
    light_data.energy = 3.2
    light = bpy.data.objects.new("ReviewKey", light_data)
    light.rotation_euler = (0.9, 0.2, 0.4)
    bpy.context.collection.objects.link(light)


def expression(name: str) -> None:
    for obj in bpy.data.objects:
        if obj.type != "MESH" or obj.data.shape_keys is None:
            continue
        keys = obj.data.shape_keys.key_blocks
        for block in keys:
            block.value = 1.0 if block.name == name else 0.0
    still("expression-%s.png" % name)


def open_blend(path: Path) -> None:
    bpy.ops.wm.open_mainfile(filepath=str(path))
    scene = bpy.context.scene
    scene.frame_set(0)
    if scene.world is None:
        scene.world = bpy.data.worlds.new("ReviewWorld")


def main() -> None:
    jobs = [
        ("female_BASE.blend", "female-familiar-rose"),
        ("female_FIRST_BLOOM.blend", "female-first-bloom"),
        ("female_EVERLASTING_ORIGIN.blend", "female-everlasting-origin"),
        ("male_BASE.blend", "male-familiar-rose"),
    ]
    faces = [
        "battle_intent", "attack_effort", "pain", "shock", "fear",
        "grief", "determination", "victory", "defeat", "cinematic_closeup",
    ]
    for filename, label in jobs:
        open_blend(HERE / filename)
        for yaw, view in [(0, "front"), (45, "three-quarter"), (90, "side"), (180, "back")]:
            if label != "female-familiar-rose" and view != "front":
                continue
            aim(yaw)
            still("%s-%s.png" % (label, view))
        if label == "female-familiar-rose":
            for face in faces:
                aim(0)
                expression(face)


if __name__ == "__main__":
    main()
