"""List everything in this project that the dbt docs would show as "not currently documented".

Run after `dbt docs generate` (it reads target/manifest.json and target/catalog.json):
    python scripts/check_docs.py
Checks the project's own models, seeds, singular tests and macros, every column the database
actually has (from the catalog, so columns missing from the YAML count too), and macro arguments.
Exit code 1 if anything is missing.
"""
import json
import sys
from pathlib import Path

target = Path(__file__).resolve().parent.parent / "target"
manifest = json.loads((target / "manifest.json").read_text(encoding="utf-8"))
catalog = json.loads((target / "catalog.json").read_text(encoding="utf-8"))
project = manifest["metadata"]["project_name"]
missing = []

for uid, node in manifest["nodes"].items():
    if node.get("package_name") != project:
        continue
    kind = node["resource_type"]
    if kind == "test" and node.get("test_metadata"):  # generic tests (unique, not_null, ...) use the macro's text
        continue
    if not (node.get("description") or "").strip():
        missing.append(f"{kind:6} {node['name']}")
    if kind in ("model", "seed"):
        documented = {c.lower(): (v.get("description") or "").strip() for c, v in node["columns"].items()}
        real = catalog["nodes"].get(uid, {}).get("columns", {})
        for col in real:
            if not documented.get(col.lower()):
                missing.append(f"column {node['name']}.{col}")

for uid, macro in manifest["macros"].items():
    if macro.get("package_name") != project:
        continue
    if not (macro.get("description") or "").strip():
        missing.append(f"macro  {macro['name']}")
    for arg in macro.get("arguments", []):
        if not (arg.get("description") or "").strip():
            missing.append(f"arg    {macro['name']}({arg['name']})")

for line in missing:
    print(line)
print(f"{len(missing)} undocumented item(s)")
sys.exit(1 if missing else 0)
