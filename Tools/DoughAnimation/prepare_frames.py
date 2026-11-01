"""Resample the supplied SVG outlines into matching, closed morph contours.
Run from the repository root. No third-party dependencies required.
"""
import json
import math
from pathlib import Path
import re
import xml.etree.ElementTree as ET

ROOT = Path('BookPizza/Sources/Features/Room/Resources/DoughAnimation')
COUNT = 160


def contours(data):
    tokens = re.findall(r'[MCLHVZ]|[-+]?(?:\d*\.\d+|\d+\.?\d*)(?:[eE][-+]?\d+)?', data)
    paths, points = [], []
    i, command, current = 0, None, (0., 0.)
    while i < len(tokens):
        if tokens[i].isalpha():
            command = tokens[i]
            i += 1
        if command == 'Z':
            if points:
                paths.append(points)
                current = points[0]
                points = []
            command = None
            continue
        counts = {'M': 2, 'L': 2, 'C': 6, 'H': 1, 'V': 1}
        assert command in counts, command
        n = counts[command]
        values = list(map(float, tokens[i:i+n]))
        i += n
        if command == 'C':
            start = current
            a, b, end = values[:2], values[2:4], values[4:]
            for step in range(1, 13):
                t = step / 12
                points.append(tuple((1-t)**3*start[k] + 3*(1-t)**2*t*a[k]
                                    + 3*(1-t)*t*t*b[k] + t**3*end[k] for k in range(2)))
            current = tuple(end)
        else:
            current = ((values[0], current[1]) if command == 'H' else
                       (current[0], values[0]) if command == 'V' else tuple(values))
            if command == 'M' and points:
                paths.append(points)
                points = []
            points.append(current)
            if command == 'M':
                command = 'L'
    if points:
        paths.append(points)
    return paths


def area(points):
    return sum(a[0]*b[1]-b[0]*a[1] for a, b in zip(points, points[1:]+points[:1])) / 2


def sample(points):
    # Ignore export specks; preserve the main silhouette of each color layer.
    if area(points) < 0:
        points = list(reversed(points))
    closed = points + points[:1]
    distances = [0.]
    for a, b in zip(closed, closed[1:]):
        distances.append(distances[-1] + math.dist(a, b))
    output, edge = [], 0
    for j in range(COUNT):
        target = distances[-1] * j / COUNT
        while edge + 1 < len(distances)-1 and distances[edge+1] < target:
            edge += 1
        length = distances[edge+1] - distances[edge]
        t = (target-distances[edge])/length if length else 0
        output.append([closed[edge][k]*(1-t)+closed[edge+1][k]*t for k in range(2)])
    return output


def align(reference, points):
    shift = min(range(COUNT), key=lambda s: sum(
        (a[0]-points[(j+s)%COUNT][0])**2 + (a[1]-points[(j+s)%COUNT][1])**2
        for j, a in enumerate(reference)))
    return points[shift:] + points[:shift]


frames = []
for number in range(1, 9):
    root = ET.parse(ROOT / 'SourceFrames' / f'Frame {number}.svg').getroot()
    layers = []
    for path in root.findall('{http://www.w3.org/2000/svg}path'):
        paths = contours(path.attrib['d'])
        layers.append(sample(max(paths, key=lambda p: abs(area(p)))))
    assert len(layers) == 2
    if frames:
        layers = [align(frames[-1][k], layer) for k, layer in enumerate(layers)]
    frames.append(layers)

# The duplicate closing pose is not stored: animation wraps directly from 8 to 1.
result = {'canvasSize': 250, 'colors': ['#C49D83', '#F7E8D0'],
          'frames': [[[ [round(x, 4), round(y, 4)] for x, y in layer]
                      for layer in frame] for frame in frames]}
assert len(frames) == 8 and all(len(layer) == COUNT for f in frames for layer in f)
(ROOT / 'dough-morph-frames.json').write_text(json.dumps(result, separators=(',', ':'))+'\n')
print(f'Prepared {len(frames)} frames × 2 layers × {COUNT} points')
# Align all four neighboring contours to each segment's start to keep the seam
# and frame 8 → frame 1 from twisting due to different SVG start points.
segments = []
for i in range(8):
    segment = []
    for layer in range(2):
        first = frames[i][layer]
        following = align(first, frames[(i+1)%8][layer])
        previous = align(first, frames[(i-1)%8][layer])
        after = align(following, frames[(i+2)%8][layer])
        segment.append([previous, first, following, after])
    segments.append(segment)
result['segments'] = [[[[[round(x,4), round(y,4)] for x,y in contour]
                        for contour in layer] for layer in segment] for segment in segments]
(ROOT / 'dough-morph-frames.json').write_text(json.dumps(result,separators=(',', ':'))+'\n')
