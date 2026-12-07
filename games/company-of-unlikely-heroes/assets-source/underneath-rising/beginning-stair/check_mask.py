"""Test exterior flood and diagonal stone-component preservation."""
import numpy as np

from cutout import connected_runs, dilate

mask = np.ones((8, 9), bool)
mask[2:7, 2:7] = False
mask[3:6, 3:6] = True  # an enclosed near-white highlight
outer = connected_runs(mask)
assert outer.sum() == 8*9-25
assert not outer[4, 4]

stone = np.zeros((6, 6), bool)
stone[1, 1] = stone[2, 2] = True
stone[4, 4] = True  # detached fleck
assert connected_runs(stone, ((1, 1),)).sum() == 1
assert connected_runs(stone, ((1, 1),), corner=True).sum() == 2
assert not connected_runs(stone, ((1, 1),), corner=True)[4, 4]
grown = dilate(stone)
assert not grown[0, 3] and grown[3, 3]

print("Interior highlight, diagonal edge and detached fleck fixture checks passed.")
