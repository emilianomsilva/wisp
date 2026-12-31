## Correctness guard for software raster fast paths (interior fill, borders,
## aligned fills and shadow early-outs).
import std/[assertions, os, syncio]
import contracts/[draw_cmd, geometry, style]
import backends/render_software

proc main() {.raises.} =
  let w = 80'i32; let h = 64'i32
  let red = Color(r: 220'u8, g: 30'u8, b: 30'u8, a: 255'u8)
  let blue = Color(r: 20'u8, g: 60'u8, b: 230'u8, a: 255'u8)
  let bg = Color(r: 10'u8, g: 12'u8, b: 18'u8, a: 255'u8)
  # Square bordered rect: interior stays fill, border ring stays border.
  let cmds = @[
    DrawCmd(kind: cmdRect, rect: Rect(x: 8.0'f32, y: 8.0'f32, w: 48.0'f32, h: 32.0'f32),
            fillColor: red, borderColor: blue, borderWidth: 4.0'f32, radius: 0.0'f32),
    # Rounded bordered card.
    DrawCmd(kind: cmdRect, rect: Rect(x: 8.0'f32, y: 8.0'f32, w: 48.0'f32, h: 32.0'f32),
            fillColor: red, borderColor: blue, borderWidth: 2.0'f32, radius: 8.0'f32)
  ]
  proc isRed(c: Color): bool =
    int(c.r) > 150 and int(c.g) < 90 and int(c.b) < 90

  proc isBlue(c: Color): bool =
    int(c.b) > 150 and int(c.r) < 90
  # Square rect alone first: center red, border edge blue.
  let sq = renderToRgba(w, h, bg, @[cmds[0]], nil)
  let cCenter = (int(32) * int(w) + int(32)) * 4
  doAssert isRed(Color(r: sq.rgba[cCenter], g: sq.rgba[cCenter + 1],
                       b: sq.rgba[cCenter + 2], a: sq.rgba[cCenter + 3]))
  let cEdge = (int(10) * int(w) + int(10)) * 4
  doAssert isBlue(Color(r: sq.rgba[cEdge], g: sq.rgba[cEdge + 1],
                        b: sq.rgba[cEdge + 2], a: sq.rgba[cEdge + 3]))
  # Rounded card alone: center red, rounded corner outside is background.
  let surf2 = renderToRgba(w, h, bg, @[cmds[1]], nil)
  let pc = (int(24) * int(w) + int(32)) * 4
  doAssert isRed(Color(r: surf2.rgba[pc], g: surf2.rgba[pc + 1],
                       b: surf2.rgba[pc + 2], a: surf2.rgba[pc + 3]))
  let corner = (int(9) * int(w) + int(9)) * 4
  doAssert Color(r: surf2.rgba[corner], g: surf2.rgba[corner + 1],
                 b: surf2.rgba[corner + 2], a: surf2.rgba[corner + 3]) == bg
  # Shadow early-out: interior of an outset shadow must not darken the surface.
  let shCmds = @[
    DrawCmd(kind: cmdRect, rect: Rect(x: 12.0'f32, y: 12.0'f32, w: 40.0'f32, h: 24.0'f32),
            fillColor: red, borderColor: Color(), borderWidth: 0.0'f32, radius: 0.0'f32),
    DrawCmd(kind: cmdShadow,
            shadowRect: Rect(x: 12.0'f32, y: 12.0'f32, w: 40.0'f32, h: 24.0'f32),
            shadowRadii: CornerRadii(), shadowColor: Color(r: 0'u8, g: 0'u8, b: 0'u8, a: 200'u8),
            blurRadius: 8.0'f32, spreadRadius: 0.0'f32, offsetX: 0.0'f32, offsetY: 0.0'f32,
            inset: false)
  ]
  let sh = renderToRgba(w, h, bg, shCmds, nil)
  let shCenter = (int(24) * int(w) + int(32)) * 4
  doAssert isRed(Color(r: sh.rgba[shCenter], g: sh.rgba[shCenter + 1],
                       b: sh.rgba[shCenter + 2], a: sh.rgba[shCenter + 3]))
  # Full opaque aligned rect fill fast path.
  let fillCmds = @[
    DrawCmd(kind: cmdRect, rect: Rect(x: 16.0'f32, y: 16.0'f32, w: 32.0'f32, h: 16.0'f32),
            fillColor: red, borderColor: Color(), borderWidth: 0.0'f32, radius: 0.0'f32)
  ]
  let fl = renderToRgba(w, h, bg, fillCmds, nil)
  let flCorner = (int(16) * int(w) + int(16)) * 4
  doAssert isRed(Color(r: fl.rgba[flCorner], g: fl.rgba[flCorner + 1],
                       b: fl.rgba[flCorner + 2], a: fl.rgba[flCorner + 3]))
  let flOut = (int(15) * int(w) + int(15)) * 4
  doAssert Color(r: fl.rgba[flOut], g: fl.rgba[flOut + 1], b: fl.rgba[flOut + 2],
                 a: fl.rgba[flOut + 3]) == bg
  echo "test_software_raster_fastpath passed."

when isMainModule:
  try: main()
  except ErrorCode: quit(1)
