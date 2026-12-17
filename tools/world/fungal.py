"""Biome 5, Glow Forest: the authored layout (being built).

Continues the tunnel from the top of level 4. Same rules as mossbed.py (read
its header): rooms, each with its own layout and idea; every new mechanic
mixed with older ones from the second segment on; searches for every timed
input (windows measured), must_fail blocks proving each room needs its skill,
must_work blocks proving every pit has a way back.
Plan: tools/segments.json (B05-S01 onward).
"""


def build(world, t) -> list:
    """Continues tunnel t from the top of Biome 4. Returns the spans whose deep
    rock must be left alone (open views), like hearth.build."""
    return []
