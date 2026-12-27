"""Which items come from player against player only: rank gear, battleground vendors and battleground quests.

GearPilot has every list twice, with these items and without them.
"""
# Alterac Valley, Warsong Gulch, Arathi Basin
BATTLEGROUNDS = {2597, 3277, 3358}


def old_rank_gear(items):
    """ids of Classic's rank gear: still in the data as "from PvP", but without a vendor or a faction. Forever sells the
    Premier pieces instead."""
    return {item["id"] for item in items if item.get("sources") and all(source == {"pvp": {}} for source in item["sources"])}


def pvp_items(items):
    """ids of the items no source outside of PvP is known for"""
    def fought(kind, details):
        return kind == "pvp" or details.get("zoneId") in BATTLEGROUNDS

    # the quartermasters also stand outside of the battlegrounds: whoever sells something for PvP sells for honor
    vendors = set()
    for item in items:
        sources = [pair for source in item.get("sources", []) for pair in source.items()]
        if any(fought(*pair) for pair in sources):
            vendors.update(details["npcId"] for kind, details in sources if kind == "soldBy" and details.get("npcId"))
    found = set()
    for item in items:
        sources = [pair for source in item.get("sources", []) for pair in source.items() if pair[0] != "rep"]
        if not sources:
            continue
        marked = any(kind == "pvp" for kind, _ in sources) and not any(kind in ("drop", "crafted") for kind, _ in sources)
        if marked or all(fought(kind, d) or kind == "soldBy" and d.get("npcId") in vendors for kind, d in sources):
            found.add(item["id"])
    return found
