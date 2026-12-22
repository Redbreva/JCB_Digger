# Matching-scale sprite sheet: sizes and positions

For Hires_Sprites_Sheet_Matched.png (2400 x 900, 8 x 3 cells of 300 x 300, background #00FF00).

All measurements are in pixels. X runs right, Y runs down, and 0,0 is the top left.

**Scale:** every image uses 6.35 px per BBC scanline. One MODE 2 pixel is therefore 12.7 px wide and 6.35 px high. To draw the art in a game that shows one BBC scanline as N px, scale every image by N / 6.35.

## Image sizes

*Crop X/Y* is where the image starts on the sheet. *W x H* is the actual image size without the green border, including the soft edge.

| Sprite | Image | Direction | Cell X, Y | Crop X, Y | W x H |
|---|---|---|---|---|---|
| 0 | Digger body | Down | 0, 0 | 63, 10 | 174 x 280 |
| 1 | Digger body | Left | 300, 0 | 309, 57 | 282 x 186 |
| 2 | Digger body | Up | 600, 0 | 663, 10 | 174 x 280 |
| 3 | Digger body | Right | 900, 0 | 909, 58 | 282 x 184 |
| 4 | Backhoe raised | Down | 1200, 0 | 1324, 108 | 52 x 84 |
| 5 | Backhoe raised | Left | 1500, 0 | 1610, 77 | 81 x 145 |
| 6 | Backhoe raised | Up | 1800, 0 | 1924, 104 | 52 x 93 |
| 7 | Backhoe raised | Right | 2100, 0 | 2209, 77 | 81 x 145 |
| 8 | Backhoe lowered | Down | 0, 300 | 124, 376 | 52 x 149 |
| 9 | Backhoe lowered | Left | 300, 300 | 373, 405 | 154 x 91 |
| 10 | Backhoe lowered | Up | 600, 300 | 724, 373 | 52 x 154 |
| 11 | Backhoe lowered | Right | 900, 300 | 973, 404 | 154 x 91 |
| 12 | Shovel lowered | Down | 1200, 300 | 1263, 389 | 174 x 123 |
| 13 | Shovel lowered | Left | 1500, 300 | 1595, 408 | 111 x 84 |
| 14 | Shovel lowered | Up | 1800, 300 | 1863, 400 | 174 x 99 |
| 15 | Shovel lowered | Right | 2100, 300 | 2194, 408 | 111 x 84 |
| 16 | Shovel raised | Down | 0, 600 | 63, 693 | 174 x 114 |
| 17 | Shovel raised | Left | 300, 600 | 347, 717 | 206 x 66 |
| 18 | Shovel raised | Up | 600, 600 | 663, 686 | 174 x 128 |
| 19 | Shovel raised | Right | 900, 600 | 947, 717 | 206 x 66 |
| 20 | Meanie | Down | 1200, 600 | 1293, 698 | 114 x 104 |
| 21 | Meanie | Left | 1500, 600 | 1593, 698 | 114 x 104 |
| 22 | Meanie | Up | 1800, 600 | 1893, 698 | 114 x 104 |
| 23 | Meanie | Right | 2100, 600 | 2193, 698 | 114 x 104 |

## Putting the digger together

Draw in this order: backhoe, body, shovel. Use the body, backhoe and shovel for the same direction.

- **Whole cells:** draw the body's 300 x 300 cell at X, Y, then draw the part's 300 x 300 cell at X, Y plus the *cell offset*.
- **Cropped images:** draw the cropped body at X, Y, then draw the cropped part at X, Y plus the *crop offset*.

| Sprite | Image | Direction | Goes with body | Cell offset X, Y | Crop offset X, Y |
|---|---|---|---|---|---|
| 4 | Backhoe raised | Down | 0 | +0, -164 | +61, -66 |
| 5 | Backhoe raised | Left | 1 | +176, -17 | +277, +3 |
| 6 | Backhoe raised | Up | 2 | +0, +163 | +61, +257 |
| 7 | Backhoe raised | Right | 3 | -176, -17 | -76, +2 |
| 8 | Backhoe lowered | Down | 0 | +0, -199 | +61, -133 |
| 9 | Backhoe lowered | Left | 1 | +216, +29 | +280, +77 |
| 10 | Backhoe lowered | Up | 2 | +0, +211 | +61, +274 |
| 11 | Backhoe lowered | Right | 3 | -216, +30 | -152, +76 |
| 12 | Shovel lowered | Down | 0 | +0, +194 | +0, +273 |
| 13 | Shovel lowered | Left | 1 | -196, +44 | -110, +95 |
| 14 | Shovel lowered | Up | 2 | +0, -181 | +0, -91 |
| 15 | Shovel lowered | Right | 3 | +196, +44 | +281, +94 |
| 16 | Shovel raised | Down | 0 | +0, +199 | +0, +282 |
| 17 | Shovel raised | Left | 1 | -116, -30 | -78, +30 |
| 18 | Shovel raised | Up | 2 | +0, -190 | +0, -114 |
| 19 | Shovel raised | Right | 3 | +116, -30 | +154, +29 |

These offsets are for this artwork only. They replace the original BBC offsets, because the 3D views are slightly tilted.
