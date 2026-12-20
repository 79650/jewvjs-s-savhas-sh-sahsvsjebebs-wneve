"""Assembles dist/worker.js from src/worker.js and the panel, lock and 404 pages."""
import json
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "src")


def read(name):
    with open(os.path.join(SRC, name), encoding="utf-8") as f:
        return f.read()


lock_template = read("lock.html")
shared_css = read("shared.css")
panel_html = (
    '<!DOCTYPE html><html lang="en"><head><meta charset="utf-8">'
    '<meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex">'
    "<title>Qustah · Stats</title><style>%s</style></head><body>%s<script>%s</script></body></html>"
)
feats_path = os.path.join(SRC, "feature_names.json")
feats = json.load(open(feats_path, encoding="utf-8")) if os.path.exists(feats_path) else {}
js = read("panel.js").replace("@@FEATS@@", json.dumps(feats, indent=4))
panel = panel_html % (read("panel.css"), read("panel_body.html"), js)
lock = lock_template.replace("/*CSS*/", shared_css)
not_found = read("notfound.html").replace("/*CSS*/", shared_css)
pages = "const PAGE_LOCK = %s;\nconst PAGE_404 = %s;\nconst PAGE_PANEL = %s;\n" % (
    json.dumps(lock),
    json.dumps(not_found),
    json.dumps(panel),
)
os.makedirs(os.path.join(HERE, "dist"), exist_ok=True)
with open(os.path.join(HERE, "dist", "worker.js"), "w", encoding="utf-8") as f:
    f.write(read("worker.js").replace("// @@PAGES@@", pages))
print("dist/worker.js built")
