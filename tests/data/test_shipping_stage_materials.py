#!/usr/bin/env python3
"""Shipping-stage material contract. Does not launch Godot."""

import hashlib
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MATERIAL = ROOT / "game-godot/data/runtime/shipping_stage_materials.json"
STAGES = ROOT / "game-godot/data/stages"
GEOMETRY_KEYS = (
    "mainPlatform",
    "sidePlatforms",
    "spawnPoints",
    "blastZones",
    "ledges",
    "hazardSockets",
)
EXPECTED_GEOMETRY = {
    "training-grid": "6532da1156cf9a39cf208cccc6bdd3c7908ad127c27adfb0d2d5729cfb0f185c",
    "skyline-arena": "504b1dd69064578fc1f49ecf0750a124f843010dfd806000cb56a459c93d49f0",
    "neon-rooftops": "b2de1362f33ebb96adc94d57dc539cbb4650d01c9a11d822252ef0287ef090d3",
    "cascade-foundry": "ab7cc82504ee958ba3d53107f86f8dae2400d5edeb947380bbdfe90356ded4d2",
    "void-pier": "b8f43dc672a36ac0d340428feff9c062448b0ff044e70ab49e44a73e97e47214",
    "ember-courtyard": "7929f5575825adc54af66d76d0fd4f617bba178a5cc69e1c39184b11db0628c0",
}
GOLD = ("celestial", "quiet-gold", "#c9a227", "#d4af37", "#ffd700")


def geometry_sha(stage):
    geom = {key: stage.get(key) for key in GEOMETRY_KEYS}
    blob = json.dumps(geom, sort_keys=True, separators=(",", ":")).encode()
    return hashlib.sha256(blob).hexdigest()


def main():
    checks = 0
    doc = json.loads(MATERIAL.read_text())
    assert doc["HUMAN_ART_APPROVED"] is False
    assert doc["schema"] == "shipping_stage_materials_v1"
    stages = doc["stages"]
    assert list(stages) == list(EXPECTED_GEOMETRY)
    checks += 3
    surfaces = []
    motifs = []
    blob = json.dumps(doc).lower()
    for token in GOLD:
        assert token not in blob, token
        checks += 1
    for stage_id, expected in EXPECTED_GEOMETRY.items():
        row = stages[stage_id]
        stage = json.loads((STAGES / f"{stage_id}.json").read_text())
        assert stage["displayName"] == row["displayName"]
        assert geometry_sha(stage) == expected
        assert row["motif"]
        assert row["surface"] in {"grid", "metal", "neon", "brick", "wood", "stone"}
        assert len(row["albedo"]) == 3
        assert all(0.0 <= float(channel) <= 1.0 for channel in row["albedo"])
        assert 0.0 <= float(row["roughness"]) <= 1.0
        surfaces.append(row["surface"])
        motifs.append(row["motif"])
        checks += 6
    assert len(set(surfaces)) == 6
    assert len(set(motifs)) == 6
    assert surfaces[1] != surfaces[2]
    checks += 3
    print(f"SHIPPING_STAGE_MATERIALS PASS checks={checks}")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except AssertionError as exc:
        print(f"SHIPPING_STAGE_MATERIALS FAIL {exc}")
        sys.exit(1)
