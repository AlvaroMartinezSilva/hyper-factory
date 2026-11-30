"""Classify every recipe in a runtime census dump by the special mechanics Hyper Factory must model.

Usage: python -I analyze.py <py-module-census.json> <out_dir>
Writes census-recipes.csv (one row per flagged recipe) and census-summary.json.
Heuristics are explicit and conservative; anything flagged needs a native fixture before it is supported.
"""
import csv, json, sys
from collections import Counter, defaultdict
from pathlib import Path

VANILLA_MODULE_CATEGORIES = {"speed", "efficiency", "productivity", "quality"}
NEAR_ZERO_SPEED = -0.99   # base_effect.speed at or below this: machine is ~stopped without modules
TINY_CRAFTING_SPEED = 0.01

def as_list(v):
    if v is None: return []
    if isinstance(v, dict): return list(v.keys())   # table_to_json of an empty Lua table yields {}
    return v

def allowed(effects, name):
    """Factorio allowed_effects: dict effect->bool or None (=all allowed)."""
    if not effects: return True
    if isinstance(effects, dict): return bool(effects.get(name, False))
    return name in effects

def module_effects(m):
    return {k: v for k, v in (m.get("effects") or {}).items() if v}

def main(dump_path, out_dir):
    d = json.loads(Path(dump_path).read_text(encoding="utf-8"))
    recipes, machines, modules = d["recipes"], d["machines"], d["modules"]
    by_cat = defaultdict(list)
    for name, m in machines.items():
        for c in as_list(m.get("crafting_categories")):
            by_cat[c].append(name)

    def machine_needs_module(m):
        er = m.get("effect_receiver") or {}
        base = (er.get("base_effect") or {}).get("speed", 0) or 0
        slots = m.get("module_slots") or 0
        speed = m.get("crafting_speed") or 0
        return m.get("type") != "beacon" and slots > 0 and (base <= NEAR_ZERO_SPEED or speed < TINY_CRAFTING_SPEED)

    def eligible_modules(r, m):
        rc = as_list(r.get("allowed_module_categories"))
        mc = as_list(m.get("allowed_module_categories"))
        out = []
        for name, mod in modules.items():
            cat = mod.get("category")
            if rc and cat not in rc: continue
            if mc and cat not in mc: continue
            effs = module_effects(mod)
            # A module is insertable only if every non-zero effect is allowed by machine and recipe.
            if any(not allowed(m.get("allowed_effects"), e) or not allowed(r.get("allowed_effects"), e) for e in effs):
                continue
            out.append(name)
        return sorted(out)

    def recipe_cats(r):
        return as_list(r.get("categories")) or ([r["category"]] if r.get("category") else [])
    default_maxprod = Counter(r.get("maximum_productivity") for r in recipes.values()).most_common(1)[0][0]
    rows, flags_count, mod_counter = [], Counter(), Counter()
    effects_profile = Counter()
    for name, r in sorted(recipes.items()):
        if r.get("is_parameter"): continue
        flags = []
        cands = sorted({m for c in recipe_cats(r) for m in by_cat.get(c, []) if not machines[m].get("hidden")})
        ae = r.get("allowed_effects") or {}
        effects_profile["productivity=" + str(ae.get("productivity", True)) + ",quality=" + str(ae.get("quality", True))] += 1
        needs = [m for m in cands if machine_needs_module(machines[m])]
        if cands and len(needs) == len(cands): flags.append("module-required")
        elif needs: flags.append("module-required-in-some-machines")
        if as_list(r.get("allowed_module_categories")): flags.append("recipe-module-categories")
        if not ae.get("speed", True) or not ae.get("consumption", True) or not ae.get("pollution", True): flags.append("recipe-effect-restricted")
        if any(as_list(machines[m].get("allowed_module_categories")) and not VANILLA_MODULE_CATEGORIES <= set(as_list(machines[m].get("allowed_module_categories"))) for m in cands):
            flags.append("machine-module-categories")
        if r.get("maximum_productivity") != default_maxprod: flags.append("max-productivity")
        if r.get("on_crafted_event"): flags.append("script-on-crafted")
        if as_list(r.get("trash")): flags.append("spoil-trash")
        products = as_list(r.get("products")); ingredients = as_list(r.get("ingredients"))
        if any((p.get("ignored_by_productivity") or 0) > 0 for p in products): flags.append("productivity-excluded-output")
        def chance(p):  # Factorio 2.1: independent_probability plus shared_probability {min,max}; older dumps: probability
            sh = p.get("shared_probability") or {"min": 0, "max": 1}
            return min(p.get("independent_probability", p.get("probability", 1)), 1), (sh.get("min", 0), sh.get("max", 1))
        if any(chance(p)[0] < 1 for p in products): flags.append("probabilistic")
        if any(chance(p)[1] != (0, 1) for p in products): flags.append("shared-probability")
        if any("amount_min" in p for p in products): flags.append("ranged-amount")
        if any("temperature" in p for p in products) or any(k in i for i in ingredients for k in ("temperature", "minimum_temperature", "maximum_temperature")):
            flags.append("fluid-temperature")
        ing = {(i.get("type"), i.get("name")) for i in ingredients}
        if any((p.get("type"), p.get("name")) in ing for p in products): flags.append("catalyst-or-cycle")
        if not cands: flags.append("no-visible-machine")
        if not r.get("unlocked_by") and not r.get("enabled"): flags.append("script-or-hidden-unlock")
        if r.get("hidden"): flags.append("hidden")
        eligible = sorted({e for m in cands for e in eligible_modules(r, machines[m])})
        if "module-required" in flags and not eligible: flags.append("ERROR-required-but-no-eligible-module")
        if not flags: continue
        for f in flags: flags_count[f] += 1
        if "module-required" in flags or "module-required-in-some-machines" in flags:
            for e in eligible: mod_counter[e] += 1
        rows.append({"recipe": name, "category": ";".join(recipe_cats(r)), "flags": ";".join(flags),
                     "machines": ";".join(sorted(cands)), "module_required_machines": ";".join(sorted(needs)),
                     "recipe_module_categories": ";".join(as_list(r.get("allowed_module_categories"))),
                     "eligible_modules": ";".join(eligible), "unlocked_by": ";".join(as_list(r.get("unlocked_by")))})

    out = Path(out_dir); out.mkdir(parents=True, exist_ok=True)
    with (out / "census-recipes.csv").open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0].keys())); w.writeheader(); w.writerows(rows)
    machine_rows = {n: {"type": m["type"], "crafting_speed": m.get("crafting_speed"), "module_slots": m.get("module_slots"),
                        "base_effect": (m.get("effect_receiver") or {}).get("base_effect"),
                        "allowed_module_categories": as_list(m.get("allowed_module_categories")),
                        "needs_module": machine_needs_module(m)}
                    for n, m in machines.items() if machine_needs_module(m) or (as_list(m.get("allowed_module_categories")) and not VANILLA_MODULE_CATEGORIES <= set(as_list(m.get("allowed_module_categories"))))}
    summary = {"factorio": d.get("factorio"), "mods": d.get("mods"), "recipes_total": len(recipes),
               "recipes_flagged": len(rows), "default_maximum_productivity": default_maxprod,
               "recipe_effects_profile": dict(effects_profile), "flags": dict(flags_count.most_common()),
               "module_categories": dict(Counter(m.get("category") for m in modules.values()).most_common()),
               "modules_total": len(modules), "modules_most_needed": dict(mod_counter.most_common(25)),
               "special_machines": machine_rows, "remote_interfaces": sorted(d.get("remote_interfaces", {}))}
    (out / "census-summary.json").write_text(json.dumps(summary, indent=1, sort_keys=True), encoding="utf-8")
    print(json.dumps({k: summary[k] for k in ("recipes_total", "recipes_flagged", "flags", "default_maximum_productivity", "recipe_effects_profile", "modules_total")}, indent=1))
    print("special machines:", len(machine_rows), "needing module:", sum(1 for m in machine_rows.values() if m["needs_module"]))

if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
