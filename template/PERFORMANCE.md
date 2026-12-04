# Performance notes (phone web builds)

Lessons from making `games/submarine` run smoothly on a phone. Its seabed
went from ~20 fps to smooth by cutting draw calls from ~850 to ~100 per
frame. Working example: `games/submarine/seabed.gd`.

## What's expensive

- **Draw calls are the main cost** on a phone browser (WebGL). Game logic
  in GDScript is usually cheap: the submarine's AI, sensors and torpedoes
  took under 1 ms per frame.
- Every `draw_*` call in `_draw()` can become its own draw call. Godot
  only batches neighbouring commands of the same kind, so mixing shapes
  (polygon, line, circle, polygon, ...) breaks the batch each time.
- `draw_colored_polygon` triangulates the polygon on the CPU on every call.
- `queue_redraw()` every frame on a node that draws a lot of scenery means
  rebuilding all of it, every frame.
- Aim for roughly **under 150 draw calls** per frame.

## What helps

1. **Static scenery: bake it once into meshes.** Turn rocks, decoration
   and so on into triangles with vertex colours in an `ArrayMesh`, shown
   by a `MeshInstance2D` (one draw call each). Use
   `Geometry2D.triangulate_polygon` for polygons, two triangles per line
   segment, and a triangle fan per circle. See `Mesher` in
   `games/submarine/seabed.gd`.
2. **Split big worlds into chunks** (e.g. 1200 px squares, one mesh per
   chunk and layer). Godot skips meshes that are off-screen.
3. **Layers by `z_index`:** give the baked meshes a negative `z_index` so
   they draw below the parent's own `_draw()` (bullets, effects) and below
   child nodes (players). Shadows go in a lower layer than the things that
   cast them.
4. **Animate baked meshes with a vertex shader** instead of redrawing them.
   Pass per-vertex data in UV (the submarine's seaweed uses UV.x = distance
   from the root, UV.y = phase) and move `VERTEX` with `sin(TIME ...)`.
5. **Keep `_draw()` for things that really change every frame** (moving
   bullets, particles, the player), and keep that list short.
6. **Many obstacles: use a grid.** Bucket obstacles into cells
   (e.g. 400 px). For a ray or point query, check only the cells it
   touches, then use the built-in `Geometry2D` functions
   (`segment_intersects_segment`, `is_point_in_polygon`). In the submarine
   game, 200 rays over ~230 rock polygons took under 1 ms.

## Measuring

- Keep a small fps label on screen while developing
  (`Engine.get_frames_per_second()`), and ask the player what it shows.
- Draw calls: `Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)`,
  averaged over a couple of seconds of play. Compare before and after.
- Script cost: run the game with `--headless` and read
  `Performance.TIME_PROCESS` (rendering is skipped there).
- In a cloud session, frame times under xvfb (software OpenGL) are mostly
  noise from the software renderer. Compare draw calls, not milliseconds.
