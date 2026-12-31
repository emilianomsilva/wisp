## CPU software text rasterization (split from render_software).
## Layer 3 (backends): imports contracts/*, sibling backend modules and std/*.

import std/[math, unicode]
import contracts/geometry
import ./[font_stb, render_software_layer, visual_math]

var gTextCovLut {.threadvar.}: seq[float32]
var gTextCovExpo {.threadvar.}: float32

proc rasterText*(surf: var SoftwareSurface; clip: SoftClip; font: FontEngine;
                tx, ty, lineHeight: float32; text: string; fontSize: float32; fontWeight: int32;
                color: Color; italic = false; monospace = false; letterSpacing = 0.0'f32) =
  if text.len == 0 or font == nil: return
  let (asc, desc) = font.getVerticalMetrics(fontSize, fontWeight, monospace)
  let baselineY = round(ty + (lineHeight - (asc - desc)) * 0.5'f32 + asc)
  let cb = clipBounds(clip, surf.width, surf.height)
  let fa = float32(color.a) / 255.0'f32
  let lum = (0.2126'f32 * float32(color.r) + 0.7152'f32 * float32(color.g) +
             0.0722'f32 * float32(color.b)) / 255.0'f32
  ## Phase 4: fontconfig/env display gamma scales the coverage exponent.
  let expo = (0.82'f32 + (1.08'f32 - 0.82'f32) * clamp(lum, 0.0'f32, 1.0'f32)) *
             clamp(font.textGamma, 0.1'f32, 10.0'f32)
  let atlasBpp = if font.lcdMode: 4 else: 1
  ## Per-gamma-coefficient LUT: replaces one pow() per glyph pixel with a
  ## table lookup (coverage is an 8-bit atlas value, so 256 entries are exact).
  ## Thread-local cache is reused across text commands with the same gamma.
  if gTextCovLut.len != 256 or gTextCovExpo != expo:
    if gTextCovLut.len != 256: gTextCovLut.setLen(256)
    for i in 0 .. 255:
      gTextCovLut[i] = pow(float32(i) / 255.0'f32, expo)
    gTextCovExpo = expo
  let covLut = addr gTextCovLut
  let hasClipShape = clip.hasRadii or clip.rounded.len > 0
  var penX = tx
  template blitGlyph(g: GlyphEntry; glyphPenX, yOff: float32) =
    if g.bmpW > 0'i32 and g.bmpH > 0'i32:
      let ax0 = int(round(g.u0 * float32(AtlasSize)))
      let ay0 = int(round(g.v0 * float32(AtlasSize)))
      let gx = int32(floor(glyphPenX)) + g.offX
      let gy = int32(round(baselineY - yOff)) + g.offY
      for row in 0'i32 ..< g.bmpH:
        let py = gy + row
        if py < cb.y0 or py >= cb.y1: continue
        for colIdx in 0'i32 ..< g.bmpW:
          let px = gx + colIdx
          if px < cb.x0 or px >= cb.x1: continue
          let cmBase = if hasClipShape:
            clipMaskAt(clip, float32(px) + 0.5'f32, float32(py) + 0.5'f32) else: 1.0'f32
          if g.isColor and g.colorPixels.len >= int(g.bmpW * g.bmpH * 4):
            let cBase = (int(row) * int(g.bmpW) + int(colIdx)) * 4
            let ca = (float32(g.colorPixels[cBase + 3]) / 255.0'f32) * fa * cmBase
            if ca > 0.002'f32:
              surf.rgba.blendPx(surf.width, px, py,
                                float32(g.colorPixels[cBase + 0]),
                                float32(g.colorPixels[cBase + 1]),
                                float32(g.colorPixels[cBase + 2]), ca)
          elif atlasBpp == 4:
            ## LCD subpixel blend: independent coverage per channel.
            let aBase = ((ay0 + int(row)) * int(AtlasSize) + (ax0 + int(colIdx))) * 4
            let rawR = int(font.swAtlas[aBase + 0])
            let rawG = int(font.swAtlas[aBase + 1])
            let rawB = int(font.swAtlas[aBase + 2])
            if max(rawR, max(rawG, rawB)) > 0:
              let dOff = (int(py) * int(surf.width) + int(px)) * 4
              let fgC = [float32(color.r), float32(color.g), float32(color.b)]
              let covs = [covLut[][rawR], covLut[][rawG], covLut[][rawB]]
              for ch in 0 .. 2:
                let cov = covs[ch] * fa * cmBase
                if cov > 0.001'f32:
                  ## Phase 3: per-channel LCD blend in linear light.
                  let dOffC = dOff + ch
                  let outLin = srgbToLinear01(fgC[ch]) * cov +
                    srgbToLinear01(float32(surf.rgba[dOffC])) * (1.0'f32 - cov)
                  surf.rgba[dOffC] = uint8(clamp(int(round(linearToSrgb255(outLin))), 0, 255))
          else:
            let rawIdx = int(font.swAtlas[(ay0 + int(row)) * int(AtlasSize) + (ax0 + int(colIdx))])
            if covLut[][rawIdx] > 0.002'f32:
              ## AUDIT §1.3: luminance-aware gamma (mirrors TextFragGraySrc).
              let cov = covLut[][rawIdx] * cmBase
              surf.rgba.blendPx(surf.width, px, py, float32(color.r),
                                float32(color.g), float32(color.b), fa * cov)
  let shaped = font.shapeRunCached(text, fontSize, fontWeight, monospace, italic)
  if shaped != nil and shaped[].len > 0:
    let shapedLen = shaped[].len
    for si in 0 ..< shapedLen:
      let sg = shaped[][si]
      let glyphPenX = penX + sg.xOffset
      let fractPart = glyphPenX - floor(glyphPenX)
      let phase = clamp(int32(floor(fractPart * 4.0'f32)), 0'i32, 3'i32)
      let g = font.ensureShapedGlyph(sg.glyphId, fontSize, fontWeight, 1.0'f32,
                                     italic, monospace, phase, int32(sg.faceIdx))
      blitGlyph(g, glyphPenX, sg.yOffset)
      penX += sg.xAdvance + letterSpacing
    return
  var prevCp = 0'i32; var hasPrev = false
  for r in runes(text):
    let cp = int32(r)
    if hasPrev:
      penX += font.getKernLogical(prevCp, cp, fontSize, fontWeight, monospace)
    let glyphPenX = penX
    let fractPart = glyphPenX - floor(glyphPenX)
    let phase = clamp(int32(floor(fractPart * 4.0'f32)), 0'i32, 3'i32)
    let g = font.ensureGlyph(cp, fontSize, fontWeight, 1.0'f32, italic, monospace, phase)
    blitGlyph(g, glyphPenX, 0.0'f32)
    penX += g.advanceLogical + letterSpacing
    prevCp = cp; hasPrev = true

