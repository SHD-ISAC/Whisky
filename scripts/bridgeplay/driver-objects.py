"""Print only the Unix objects of Wine's generated winemac.so link rule."""
import pathlib
import re
import sys

rules = pathlib.Path(sys.argv[1]).read_text().replace("\\\n", " ").splitlines()
target = "dlls/winemac.drv/winemac.so:"
objects = []
for line in rules:
    if line.startswith(target):
        objects.extend(
            obj for obj in line[len(target):].split()
            if re.fullmatch(r"dlls/winemac\.drv/(?:[\w.-]+/)*[\w.-]+\.o", obj)
        )
objects = list(dict.fromkeys(objects))
if not all(any(obj.endswith("/" + name + ".o") for obj in objects)
           for name in ("macdrv_main", "cocoa_window", "whisky_bridgeplay_settings")):
    raise SystemExit("Incomplete object list for the Wine Mac graphics driver")
print(*objects, sep="\n")
