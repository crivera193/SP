"""Build duck-style collectible frames around the original map Lotties."""
import json
from pathlib import Path

from create_duck_stickers import animated, layer, prop, transform

ROOT = Path(__file__).resolve().parents[1] / "assets/animations"
BADGES = ROOT / "badges"
SOURCES = {
    "horse": ("Stallion", "animals/stallion.json"),
    "plant": ("Monstera", "plants/Monstera_leaf.json"),
    "butterfly": ("Floral Butterfly", "plants/floral-butterfly.json"),
    "cats": ("Kitty Island Cats", "kitty-island/cat-dark.json"),
    "dragon": ("Shattered Dragon", Path(__file__).resolve().parent / "badge_art/full-dragon.json"),
}
# The source canvases have different built-in margins. Sizes and cap anchors
# are measured in the 440-pixel sticker frame.
LAYOUT = {
    "horse": (420, 153, 130),
    "plant": (300, 190, 80),
    "butterfly": (300, 207, 85),
    "cats": (260, 192, 169),
    "dragon": (330, 188, 82),
}
STYLES = ("christmas", "hearts", "angry", "happy", "shiny")


def build(key, title, source, style):
    doc = json.loads((ROOT / source).read_bytes())
    duck = json.loads((BADGES / f"duck-{style}.json").read_bytes())
    accents = [item for item in duck["layers"] if item["nm"] == f"Floating {style}"]
    backing = next(item for item in duck["layers"] if item["nm"] == "Sticker backing")
    start, end = doc["ip"], doc["op"]
    for accent in accents:
        first, second = [v["s"] for v in accent["ks"]["s"]["k"][:2]]
        accent["ks"]["s"] = animated([
            (start, first), ((start + end) / 2, second), (end, first)
        ])
    art_size, hat_x, hat_y = LAYOUT[key]
    if style == "christmas":
        hat = next(item for item in duck["assets"][0]["layers"]
                   if item["nm"] == "Santa cap attached to head")
        accents.append(layer(39, "Santa cap", hat["shapes"], hat_x, hat_y))

    width, height = doc["w"], doc["h"]
    scale = 100 * art_size / max(width, height)
    placement = transform(220, 220)
    placement.update(a=prop([width / 2, height / 2]), s=prop([scale, scale]))
    artwork = dict(ind=1, ty=0, nm=title, refId="landmark-art", ks=placement,
                   ip=start, op=end, st=0, sr=1, w=width, h=height)
    if key == "cats":
        artwork_layers = []
        for i, (coat, x, y) in enumerate([
            ("dark", 111, 194), ("gray", 324, 194), ("orange", 214, 250)
        ]):
            cat = json.loads((ROOT / f"kitty-island/cat-{coat}.json").read_bytes())
            ref = f"cat-{coat}"
            doc["assets"].append(dict(id=ref, layers=cat["layers"]))
            position = {**placement, "p": prop([x, y])}
            artwork_layers.insert(0, dict(artwork, ind=i+1, refId=ref, ks=position, nm=coat))
    else:
        doc["assets"].append(dict(id="landmark-art", layers=doc["layers"]))
        artwork_layers = [artwork]
    doc.update(nm=duck["nm"].replace("Duck", title), w=440, h=440,
               layers=[*accents, *artwork_layers, backing])
    (BADGES / f"{key}-{style}.json").write_text(
        json.dumps(doc, separators=(",", ":")), encoding="utf-8")
    if key in ("cats", "dragon") and style == "shiny":
        base = {**doc, "nm": title, "layers": [*artwork_layers, backing]}
        filename = "cats" if key == "cats" else "stained-glass"
        (BADGES / f"{filename}.json").write_text(
            json.dumps(base, separators=(",", ":")), encoding="utf-8")



if __name__ == "__main__":
    for key, (title, source) in SOURCES.items():
        for style in STYLES:
            build(key, title, source, style)
