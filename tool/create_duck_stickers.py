"""Build the five sticker Lotties from SP's licensed, rigged Walking Duck."""
import json
from math import cos, pi, sin
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / "assets/animations"
SOURCE = ROOT / "animals/walking-duck.json"
INK, CREAM = "23384B", "FFF7DA"


def prop(value):
    return {"a": 0, "k": value}


def color(hex_color):
    return [int(hex_color[i:i + 2], 16) / 255 for i in (0, 2, 4)] + [1]


def transform(x=0, y=0):
    return dict(p=prop([x, y]), a=prop([0, 0]), r=prop(0),
                s=prop([100, 100]), o=prop(100))


def group(name, shape, fill=None, outline=None, width=3):
    items = [shape]
    if outline:
        items.append(dict(ty="st", c=prop(color(outline)), o=prop(100),
                          w=prop(width), lc=2, lj=2))
    if fill:
        items.append(dict(ty="fl", c=prop(color(fill)), o=prop(100), r=1))
    items.append(dict(ty="tr", **transform()))
    return dict(ty="gr", nm=name, it=items)


def oval(name, x, y, w, h, fill, outline=None, width=3):
    return group(name, dict(ty="el", p=prop([x, y]), s=prop([w, h]), d=1),
                 fill, outline, width)


def path(name, vertices, fill=None, outline=None, width=3, closed=True,
         incoming=None, outgoing=None):
    zero = [[0, 0] for _ in vertices]
    geometry = dict(v=vertices, i=incoming or zero, o=outgoing or zero, c=closed)
    return group(name, dict(ty="sh", ks=prop(geometry)), fill, outline, width)


def heart(size, fill):
    return path("Heart", [(0, -.42*size), (size, -.53*size), (0, size),
                          (-size, -.53*size)], fill, "A63154", .12*size,
                incoming=[[-.25*size,-.43*size],[0,-.63*size],[.34*size,-.36*size],[0,.58*size]],
                outgoing=[[.25*size,-.43*size],[0,.58*size],[-.34*size,-.36*size],[0,-.63*size]])


def glint(size, fill):
    points = [(0,-size),(.23*size,-.25*size),(.78*size,0),(.23*size,.23*size),
              (0,size),(-.23*size,.23*size),(-.78*size,0),(-.23*size,-.25*size)]
    return path("Four-point glint", points, fill, "925C20", max(1.5,size*.09))


def animated(values):
    keys = [dict(t=t, s=v, e=values[i+1][1], i={"x":[.65],"y":[1]},
                 o={"x":[.35],"y":[0]}) for i,(t,v) in enumerate(values[:-1])]
    return {"a": 1, "k": [*keys, {"t":values[-1][0], "s":values[-1][1]}]}


def layer(index, name, shapes, x=0, y=0, parent=None):
    obj = dict(ind=index, nm=name, ty=4, sr=1, ks=transform(x,y), shapes=shapes,
               ip=0, op=3000, st=0, bm=0)
    if parent is not None:
        obj["parent"] = parent
    return obj


def build(style, title, tint, rim):
    doc = json.loads(SOURCE.read_text(encoding="utf-8"))
    doc.update(w=440, h=440, nm=title)
    duck = doc["layers"][0]
    duck["ks"]["p"]["k"] = [223, 210, 0]
    rig = doc["assets"][0]["layers"]
    eye = next(item for item in rig if item["nm"] == "eye Outlines")
    if style == "christmas":
        hat = [
            oval("Pom-pom", -9, 27, 20, 20, "FFF8E8", "553847", 2.8),
            path("Fold", [(7,19), (0,10), (-9,23), (-13,13), (1,-8), (19,-16)],
                 "A8233C", "553847", 2.4),
            path("Red felt", [(1,21), (5,-3), (18,-22), (32,-24), (41,-11), (55,20)],
                 "DF424D", "553847", 3, incoming=[[0,0],[-3,10],[-6,4],[-6,-3],[-2,-6],[0,0]],
                 outgoing=[[0,0],[3,-10],[5,-4],[5,3],[4,11],[0,0]]),
        ]
        hat.insert(0,path("Fur band", [(-1,15),(53,13),(58,18),(57,25),(1,29),(-4,25)],
                          "FFF5DE","553847",2.8))
        rig.insert(0, layer(21, "Santa cap attached to head", hat, 10, 1, 4))
    elif style == "hearts":
        mark = layer(21,"Heart eye", [heart(12,"F35F7B")], 20,18,2)
        eye["shapes"] = eye["shapes"][1:]
        rig.insert(0,mark)
    elif style == "angry":
        brow = path("Furrowed brow",[(-1,2),(11,0),(31,11),(30,17),(10,9),(-2,9)],
                    "29354C")
        rig.insert(0,layer(21,"Scowl follows eye",[brow],2,-1,2))
    elif style == "happy":
        eye["shapes"] = eye["shapes"][1:]
        smile = path("Laughing eyelid",[(5,21),(17,12),(30,20)],None,INK,5,False,
                     incoming=[[0,0],[-6,0],[-4,-7]],outgoing=[[3,-7],[6,0],[0,0]])
        rig.insert(0,layer(21,"Laughing eye and rosy cheek",
                           [smile,oval("Blush",4,34,16,8,"FB9283")],parent=2))
    elif style == "shiny":
        rig.insert(0,layer(21,"Starlight in eye",[glint(6,"FFF4B2")],23,16,2))

    if style == "christmas":
        accents = [(79,113,14),(349,147,18),(320,64,10)]
    elif style == "hearts":
        accents = [(88,126,26),(335,95,22),(355,204,15)]
    elif style == "angry":
        accents = [(336,102,23),(83,193,13)]
    elif style == "happy":
        accents = [(72,144,18),(350,118,19),(341,215,12)]
    else:
        accents = [(81,141,35),(341,98,32),(353,217,18),(114,304,13)]
    accents_layers = []
    for i,(x,y,size) in enumerate(accents):
        if style == "hearts":
            shapes = [heart(size, ["FD7890","FFADB7","EF5578"][i])]
        elif style == "angry":
            # Comic anger vein: four curved corners leave a cross-shaped gap.
            shapes = []
            for q in range(4):
                turn = q*pi/2
                coords = [(round((a*cos(turn)-b*sin(turn))*size,2),
                           round((a*sin(turn)+b*cos(turn))*size,2))
                          for a,b in [(-.95,-.16),(-.46,-.35),(-.24,-.94)]]
                shapes.append(path("Stress mark",coords,None,"B6403E",size*.24,False))
        elif style == "happy":
            shapes = []
            for q in range(3):
                a = (-.35 + q*.38) * pi + (pi if i == 0 else 0)
                shapes.append(path("Joy ray",[(size*.4*cos(a),size*.4*sin(a)),
                                               (size*cos(a),size*sin(a))],None,"B77512",4,False))
        elif style == "christmas":
            shapes = [path("Snow crystal",[(size*cos(a),size*sin(a)),(-size*cos(a),-size*sin(a))],
                           None,"36897F",3,False) for a in (0,pi/3,2*pi/3)]
        else:
            shapes = [glint(size, "FFDF68" if i%2==0 else "FFFADE")]
        accent = layer(30+i,"Floating "+style,shapes,x,y)
        low,high=(83,116) if i%2 else (112,79)
        accent["ks"]["s"] = animated([(100,[low,low,100]),(120,[high,high,100]),(140,[low,low,100])])
        accents_layers.append(accent)
    # Die-cut border and pastel paper stay legible on both game panels.
    border = []
    for radius, fill, line, width in [(196,tint,rim,4),(205,CREAM,INK,5)]:
        border.append(oval("Enamel rim",220,220,2*radius,2*radius,fill,line,width))
    doc["layers"] = [*accents_layers,duck,layer(40,"Sticker backing",border)]
    dest = ROOT / f"badges/duck-{style}.json"
    dest.write_text(json.dumps(doc,separators=(",",":")),encoding="utf-8")


if __name__ == "__main__":
    for variant in [
        ("christmas","Christmas Hat Duck","DCF0E5","4B897F"),
        ("hearts","Hearts Duck","FFE2EA","C96A86"),
        ("angry","Angry Duck","FFE0CA","B75E46"),
        ("happy","Happy Duck","FFF1BF","C49B43"),
        ("shiny","Shiny Duck","E7DEF9","9077B1"),
    ]:
        build(*variant)
