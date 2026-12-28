"""Turns the icons named in scripts/stacks/icons/choices.json into outlines.

swap_icons.py puts the app's chosen icons into its icon fonts at build time. A
font holds filled shapes, while most of the chosen icons are drawn as lines, so
each drawing is converted here once, ahead of time: every line becomes the
outline of that line, and the whole icon becomes one filled shape. The result
is scripts/stacks/icons/outlines.json, which is committed, so a build needs no
drawing tools and downloads no icons.

Lines heavier than 1.5 (on a 24 box) are thinned to 1.5, the weight of the
families most of the icons come from. A choice ending in "|solid" keeps only
the outer edge of the drawing, for the filled star, heart, bookmark and dot.

Drawings made only of lines are merged with shapely, because skia's union now
and then drops or fills a part of one (a clock hand, a globe's edge). Icons
that already have an outline keep it; delete a line from outlines.json to have
it drawn again.

Run after changing choices.json, from the repo root:
  pip install fonttools picosvg skia-pathops shapely svgelements
  npm pack @iconify/json   (then unpack it)
  (the athenaeum: icons are the website's client/fork-icons/drawn.json, saved there as athenaeum.json)
  python3 scripts/stacks/make_icon_outlines.py <unpacked folder>/json
"""

import io
import json
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

import pathops
import svgelements
from fontTools.pens.basePen import BasePen
from fontTools.pens.transformPen import TransformPen
from picosvg.svg_pathops import skia_path
from picosvg.svg_types import SVGCircle, SVGEllipse, SVGLine, SVGPath, SVGPolygon, SVGPolyline, SVGRect
from shapely.geometry import LineString
from shapely.ops import unary_union

HERE = Path(__file__).parent / "icons"
WEIGHT = 1.5
INHERITED = (
    "fill",
    "stroke",
    "stroke-width",
    "stroke-linecap",
    "stroke-linejoin",
    "stroke-miterlimit",
    "fill-rule",
    "stroke-dasharray",
    "stroke-dashoffset",
)
GEOMETRY = ("d", "points", "cx", "cy", "r", "rx", "ry", "x", "y", "width", "height", "x1", "y1", "x2", "y2")
CAP = {"butt": pathops.LineCap.BUTT_CAP, "round": pathops.LineCap.ROUND_CAP, "square": pathops.LineCap.SQUARE_CAP}
JOIN = {"miter": pathops.LineJoin.MITER_JOIN, "round": pathops.LineJoin.ROUND_JOIN, "bevel": pathops.LineJoin.BEVEL_JOIN}
SHAPES = {
    "path": SVGPath,
    "circle": SVGCircle,
    "rect": SVGRect,
    "ellipse": SVGEllipse,
    "line": SVGLine,
    "polyline": SVGPolyline,
    "polygon": SVGPolygon,
}
_sets = {}


def drawing(json_dir, icon_id):
    family, name = icon_id.split(":")
    if family not in _sets:
        _sets[family] = json.loads((Path(json_dir) / f"{family}.json").read_text())
    data = _sets[family]
    for _ in range(5):
        if name in data["icons"]:
            break
        alias = data["aliases"][name]
        if set(alias) - {"parent"}:
            raise ValueError(f"{icon_id} is a flipped or rotated copy")
        name = alias["parent"]
    icon = data["icons"][name]
    width = icon.get("width", data.get("width", 16))
    height = icon.get("height", data.get("height", 16))
    return icon["body"], icon.get("left", 0), icon.get("top", 0), width, height


def simplified(path):
    keep = pathops.Path(path)
    try:
        path.simplify(fix_winding=True)
        return path
    except pathops.PathOpsError:
        return keep


def add_shapes(element, style, total, heaviest):
    tag = element.tag.split("}")[-1]
    style = {**style, **{k: element.attrib[k] for k in INHERITED if k in element.attrib}}
    if element.attrib.get("opacity") == "0":
        return total
    if tag in ("g", "svg"):
        for child in element:
            total = add_shapes(child, style, total, heaviest)
        return total
    if tag not in SHAPES or "transform" in element.attrib:
        raise ValueError(f"cannot convert <{tag}>")
    geometry = {
        k.replace("-", "_"): (v if k in ("d", "points") else float(v)) for k, v in element.attrib.items() if k in GEOMETRY
    }
    commands = SHAPES[tag](**geometry).as_path().as_cmd_seq()
    if style.get("fill", "#000") != "none":
        filled = simplified(skia_path(commands, style.get("fill-rule", "nonzero")))
        total = pathops.op(total, filled, pathops.PathOp.UNION, fix_winding=True)
    if style.get("stroke", "none") != "none":
        width = min(float(style.get("stroke-width", 1)), heaviest)
        if width > 0:
            line = skia_path(commands, "nonzero")
            dashes = style.get("stroke-dasharray", "none")
            line.stroke(
                width,
                CAP[style.get("stroke-linecap", "butt")],
                JOIN[style.get("stroke-linejoin", "miter")],
                float(style.get("stroke-miterlimit", 4)),
                [float(x) for x in re.split(r"[ ,]+", dashes.strip())] if dashes != "none" else [],
                float(style.get("stroke-dashoffset", 0)),
            )
            line.convertConicsToQuads(0.01)
            total = pathops.op(total, simplified(line), pathops.PathOp.UNION, fix_winding=True)
    return total


class ContourPen(BasePen):
    """Collects a drawing as contours of plain steps: [letter, points]."""

    def __init__(self):
        super().__init__(None)
        self.contours = []

    def _moveTo(self, point):
        self.contours.append([("M", [point])])

    def _lineTo(self, point):
        self.contours[-1].append(("L", [point]))

    def _qCurveToOne(self, control, point):
        self.contours[-1].append(("Q", [control, point]))

    def _curveToOne(self, control1, control2, point):
        self.contours[-1].append(("C", [control1, control2, point]))

    def _closePath(self):
        self.contours[-1].append(("Z", []))

    def _endPath(self):
        self.contours[-1].append(("Z", []))


def outer_edge(contours):
    """Keeps only the outer contours, so an outline star becomes a solid star."""

    def area(contour):
        points = [p for _, args in contour for p in args]
        return sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(points, points[1:] + points[:1])) / 2

    outward = area(max(contours, key=lambda c: abs(area(c)))) > 0
    return [contour for contour in contours if (area(contour) > 0) == outward]


def is_plain_lines(body, left, top, width, height):
    """True for a 24 box drawing of round lines only: no fills, dashes, fading or moves."""
    tags = re.findall(r"<(?:path|circle|rect|ellipse|line|polyline|polygon)[^>]*>", body)
    return (
        (left, top, width, height) == (0, 0, 24, 24)
        and not re.search(r'fill="currentColor"|opacity|transform|dasharray|stroke="none"', body)
        and (re.match(r'\s*<g[^>]*fill="none"', body) or all('fill="none"' in tag for tag in tags))
        and len(set(re.findall(r'stroke-width="([\d.]+)"', body))) <= 1
    )


def line_outline(body):
    width = min(float((re.search(r'stroke-width="([\d.]+)"', body) or [0, 1])[1]), WEIGHT)
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">{body}</svg>'
    lines = []
    for shape in svgelements.SVG.parse(io.StringIO(svg), ppi=96).elements():
        if not isinstance(shape, svgelements.Shape):
            continue
        for part in svgelements.Path(shape).as_subpaths():
            points = []
            for segment in part:
                if isinstance(segment, svgelements.Move):
                    points.append((segment.end.x, segment.end.y))
                elif segment.start is not None and segment.end is not None:
                    steps = 1 if isinstance(segment, (svgelements.Line, svgelements.Close)) else 24
                    for step in range(1, steps + 1):
                        point = segment.point(step / steps)
                        points.append((point.x, point.y))
            if len(points) == 1:
                points.append((points[0][0] + 0.001, points[0][1]))
            if points:
                lines.append(LineString(points).buffer(width / 2, quad_segs=8))
    merged = unary_union(lines).simplify(0.008)
    text = ""
    for area in getattr(merged, "geoms", [merged]):
        for index, ring in enumerate([area.exterior, *area.interiors]):
            corners = list(ring.coords)[:-1]
            if ring.is_ccw != (index == 0):
                corners.reverse()
            text += "".join(f"{'L' if n else 'M'}{x:.3f} {y:.3f}" for n, (x, y) in enumerate(corners)) + "Z"
    return text


def outline(json_dir, choice):
    """One choice as a filled outline on a 24 box (y down), written like an SVG path."""
    icon_id, _, variant = choice.partition("|")
    body, left, top, width, height = drawing(json_dir, icon_id)
    if not variant and is_plain_lines(body, left, top, width, height):
        return line_outline(body)
    root = ET.fromstring(f'<svg xmlns="http://www.w3.org/2000/svg">{body}</svg>')
    total = add_shapes(root, {}, pathops.Path(), WEIGHT * height / 24)
    total.convertConicsToQuads(0.01)
    scale = 24 / max(width, height)
    pen = ContourPen()
    total.draw(TransformPen(pen, (scale, 0, 0, scale, (24 - width * scale) / 2 - left * scale, (24 - height * scale) / 2 - top * scale)))
    contours = [contour for contour in pen.contours if len(contour) > 2]
    if not contours:
        raise ValueError(f"{choice} is an empty drawing")
    if variant == "solid":
        contours = outer_edge(contours)
    return "".join(
        letter + " ".join(f"{round(x, 3):g} {round(y, 3):g}" for x, y in points) for contour in contours for letter, points in contour
    )


def main(json_dir):
    choices = json.loads((HERE / "choices.json").read_text())
    wanted = sorted({choice for font in choices.values() for choice in font.values()})
    drawn = json.loads((HERE / "outlines.json").read_text())
    outlines = {choice: drawn.get(choice) or outline(json_dir, choice) for choice in wanted}
    lines = ",\n".join(f"{json.dumps(k)}: {json.dumps(v)}" for k, v in outlines.items())
    (HERE / "outlines.json").write_text("{\n" + lines + "\n}\n")
    print(f"wrote {len(outlines)} outlines")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
