## Text measurement and shaped-glyph rasterization exports for the font engine.
## Layer 3 (backends): imports contracts/*, sibling font modules and std/* ONLY.

import std/[math, os, strutils, tables, unicode, syncio]
import contracts/i18n_types
import ./[font_cache_types, font_faces, font_ft_hinter, font_glyph_pack, font_shape_cache,
          font_stb_ffi, font_types]

proc beginSwAtlas*(eng: FontEngine): SwAtlasSnapshot =
  ## IMP-22: O(1) swap into the persistent CPU atlas without clearing the GL atlas.
  result = (onUp: eng.onUpload, onClr: eng.onClear)
  let bpp = if eng.lcdMode: 4'i32 else: 1'i32
  let wantLen = int(AtlasSize * AtlasSize * bpp)
  if eng.swAtlas.len != wantLen or eng.swAtlasBpp != bpp:
    eng.swAtlas.setLen(wantLen)
    zeroMem(addr eng.swAtlas[0], wantLen)
    eng.swGlyphs.clear()
    eng.swCursorX = 1'i32; eng.swCursorY = 1'i32
    eng.swRowHeight = 0'i32; eng.swBandIdx = 0'i32
    eng.swAtlasBpp = bpp
  swap(eng.glyphs, eng.swGlyphs)
  swap(eng.cursorX, eng.swCursorX); swap(eng.cursorY, eng.swCursorY)
  swap(eng.rowHeight, eng.swRowHeight); swap(eng.bandIdx, eng.swBandIdx)
  eng.onUpload = proc (x, y, w, h: int32; pixels: openArray[uint8]) {.closure, gcsafe, raises: [].} =
    let rowBytes = if h > 0'i32: pixels.len div int(h) else: 0
    if rowBytes <= 0: return
    let stride = int(AtlasSize) * int(bpp)
    for row in 0 ..< int(h):
      let dst = (int(y) + row) * stride + int(x) * int(bpp)
      if dst >= 0 and dst + rowBytes <= eng.swAtlas.len:
        copyMem(addr eng.swAtlas[dst], unsafeAddr pixels[row * rowBytes], rowBytes)
  eng.onClear = proc (y, h: int32) {.closure, gcsafe, raises: [].} =
    let stride = int(AtlasSize) * int(bpp)
    let r0 = max(0, int(y)); let r1 = min(int(AtlasSize), int(y + h))
    if r1 > r0:
      zeroMem(addr eng.swAtlas[r0 * stride], (r1 - r0) * stride)

proc endSwAtlas*(eng: FontEngine; saved: SwAtlasSnapshot) =
  swap(eng.glyphs, eng.swGlyphs)
  swap(eng.cursorX, eng.swCursorX); swap(eng.cursorY, eng.swCursorY)
  swap(eng.rowHeight, eng.swRowHeight); swap(eng.bandIdx, eng.swBandIdx)
  eng.onUpload = saved.onUp; eng.onClear = saved.onClr

proc registerFallbackFontBytes*(eng: FontEngine; fontBytes: string) =
  ## Registers an optional fallback TTF (Arabic, CJK, symbols) searched when base face misses a glyph.
  if eng == nil or fontBytes.len == 0: return
  let idx = eng.fallbackBytes.len
  var holder: ref string
  new(holder)
  holder[] = fontBytes
  eng.fallbackBytes.add(cast[ref string](holder))
  var infoTmp = default(StbttFontInfo)
  eng.fallbackInfos.add(infoTmp)
  let fbPtr = cast[ptr uint8](addr toOpenArray(eng.fallbackBytes[idx][], 0, eng.fallbackBytes[idx][].high)[0])
  if stbttInitFont(addr eng.fallbackInfos[idx], fbPtr, stbttFirstFontOffset(fbPtr)) == 0:
    if eng.fallbackBytes.len > idx: discard eng.fallbackBytes.pop()
    if eng.fallbackInfos.len > idx: discard eng.fallbackInfos.pop()
    return
  eng.fallbackFtIdx.add(addMemoryFace(eng.ftHinter, eng.fallbackBytes[idx][]))
  eng.fallbackHbIdx.add(-1'i32)
  eng.invalidateFaceCaches()

proc registerNamedFontFile*(eng: FontEngine; family: string; weight: int32;
                            path: string; isMono = false; isItalic = false): bool =
  if eng == nil or not fileExists(path): return false
  var holder: ref string
  new(holder)
  try:
    holder[] = readFile(path)
  except ErrorCode:
    return false
  result = registerNamedFace(eng, family, weight, cast[ref string](holder), isMono, isItalic)

proc setPrimaryFamily*(eng: FontEngine; family: string) =
  if eng == nil: return
  eng.primaryFamily = toLowerAscii(family)
  eng.invalidateFaceCaches()

proc registeredFaceCount*(eng: FontEngine): int {.inline.} =
  if eng == nil: 0 else: eng.namedFaces.len

proc primaryFamilyName*(eng: FontEngine): string {.inline.} =
  if eng == nil: "" else: eng.primaryFamily

proc ftIdxForFaceIdx(eng: FontEngine; faceIdx: int32): int =
  if faceIdx == 1'i32: return eng.boldFtIdx
  if faceIdx == 2'i32: return eng.monoFtIdx
  if faceIdx >= 100'i32 and faceIdx < 200'i32:
    let ni = int(faceIdx - 100'i32)
    if ni >= 0 and ni <= eng.namedFaces.high:
      return int(eng.namedFaces[ni].ftIdx)
  if faceIdx >= 200'i32:
    let fi = int(faceIdx - 200'i32)
    if fi >= 0 and fi < eng.fallbackFtIdx.len:
      return eng.fallbackFtIdx[fi]
  result = eng.regFtIdx

proc ensureShapedGlyph*(eng: FontEngine; glyphId: uint32; fontSize: float32;
                        fontWeight: int32; dpiScale: float32;
                        italic = false; monospace = false; phase = 0'i32;
                        faceIdx = 0'i32): GlyphEntry =
  ## Looks up or lazily rasterizes a HarfBuzz-shaped glyph ID into the atlas.
  let safeDpi = max(0.5'f32, dpiScale)
  let pxHeight = max(1'i32, int32(round(fontSize * safeDpi)))
  let useLcd = eng.lcdMode and safeDpi < 1.5'f32
  let effPhase = if eng.ftHinter == nil: 0'i32 else: clamp(phase, 0'i32, 3'i32)
  let wantBold = fontWeight >= 600'i32
  let realBold =
    if faceIdx >= 100'i32 and faceIdx < 200'i32 and int(faceIdx - 100'i32) <= eng.namedFaces.high:
      eng.namedFaces[int(faceIdx - 100'i32)].weight >= 600'i32
    else:
      faceIdx == 1'i32
  let realItalic =
    if faceIdx >= 100'i32 and faceIdx < 200'i32 and int(faceIdx - 100'i32) <= eng.namedFaces.high:
      eng.namedFaces[int(faceIdx - 100'i32)].isItalic
    else: false
  let synthBold = wantBold and not realBold and not monospace
  let key = GlyphKey(codepoint: -int32(glyphId) - 1'i32, pixelHeight: pxHeight,
                     isBold: wantBold, isItalic: italic, isMono: monospace,
                     faceIdx: faceIdx, phase: effPhase)
  if key in eng.glyphs:
    try:
      return eng.glyphs[key]
    except ErrorCode:
      discard
  if pxHeight > 1024'i32:
    return GlyphEntry()

  let ftIdx = eng.ftIdxForFaceIdx(faceIdx)
  discard ftSetVarDesign(eng.ftHinter, ftIdx, fontWeight, italic)
  if eng.ftHinter != nil: eng.ftHinter.wantShear = italic and not realItalic
  defer:
    if eng.ftHinter != nil: eng.ftHinter.wantShear = false
  var ix0: int32 = 0
  var iy0: int32 = 0
  var rawW: int32 = 0
  var bh: int32 = 0
  var srcBmp: seq[uint8] = @[]
  var ftDidBold = false
  var wasLcd = false
  var gotFt = rasterizeHintedGlyphId(eng.ftHinter, ftIdx, glyphId, pxHeight, synthBold,
                                     ix0, iy0, rawW, bh, srcBmp, ftDidBold, wasLcd,
                                     effPhase, useLcd, eng.lcdBgr)
  if useLcd and not wasLcd and (eng.ftHinter == nil or not eng.ftHinter.lastWasColor):
    gotFt = rasterizeHintedGlyphId(eng.ftHinter, ftIdx, glyphId, pxHeight, synthBold,
                                   ix0, iy0, rawW, bh, srcBmp, ftDidBold, wasLcd,
                                   effPhase, false, false)
  if gotFt and eng.ftHinter != nil and eng.ftHinter.lastWasColor:
    result = GlyphEntry(offX: ix0, offY: iy0, bmpW: rawW, bmpH: bh,
                        isColor: true, colorPixels: srcBmp)
    eng.glyphs[key] = result
    return result
  let pads = glyphPadding(eng, synthBold, ftDidBold, italic, realItalic, gotFt, rawW, bh, safeDpi)
  let boldPad = pads.boldPad
  let shearPad = pads.shearPad
  let bw = rawW + boldPad + shearPad
  if not gotFt or rawW <= 0'i32 or bh <= 0'i32 or bw >= AtlasSize - 2'i32 or bh >= AtlasBandHeight - 2'i32:
    let emptyEntry = GlyphEntry(offX: ix0, offY: iy0)
    eng.glyphs[key] = emptyEntry
    return emptyEntry
  result = packGlyphBitmap(eng, key, ix0, iy0, rawW, bh, boldPad, shearPad, srcBmp,
                           gotFt, ftDidBold, wasLcd, synthBold, italic, realItalic,
                           0.0'f32, safeDpi)

proc getVerticalMetrics*(eng: FontEngine; fontSize: float32;
                         fontWeight: int32; mono = false): tuple[ascent, descent: float32] =
  let key = VMetricsKey(fontSizeBits: cast[uint32](fontSize), weight: fontWeight, mono: mono)
  if key in eng.vmetricsCache:
    try:
      return eng.vmetricsCache[key]
    except ErrorCode:
      discard
  let req0 = faceForRequest(eng, 0'i32, fontWeight, mono)
  if not req0.stbValid and req0.ftIdx >= 0'i32:
    ## FT-only face (.ttc/CFF): metrics come from FreeType directly (ADR-016).
    let ftm = ftFaceMetrics(eng.ftHinter, req0.ftIdx, max(1'i32, int32(round(fontSize))))
    result = (ascent: ftm.ascent, descent: ftm.descent)
  else:
    let info = if req0.stbValid: req0.info else: facePtr(eng, fontWeight, mono).info
    let info0 = cast[ptr StbttFontInfo](info)
    if info0 == nil:
      result = (ascent: fontSize * 0.8'f32, descent: fontSize * -0.2'f32)
      if eng.vmetricsCache.len >= 1024: eng.vmetricsCache.clear()
      eng.vmetricsCache[key] = result
      return result
    let scale = float32(stbttScaleForPixelHeight(info0, cfloat(fontSize)))
    var asc: cint = 0
    var desc: cint = 0
    var gap: cint = 0
    stbttGetFontVMetrics(info0, addr asc, addr desc, addr gap)
    result = (ascent: float32(asc) * scale, descent: float32(desc) * scale)
  if eng.vmetricsCache.len >= 1024: eng.vmetricsCache.clear()
  eng.vmetricsCache[key] = result

proc getKernLogical*(eng: FontEngine; prevCp, cp: int32;
                     fontSize: float32; fontWeight: int32; mono = false): float32 =
  let reqK = faceForRequest(eng, cp, fontWeight, mono)
  if not reqK.stbValid: return 0.0'f32
  let info = cast[ptr StbttFontInfo](reqK.info)
  if info == nil: return 0.0'f32
  let scale = float32(stbttScaleForPixelHeight(info, cfloat(fontSize)))
  result = float32(stbttGetCodepointKernAdvance(info, cint(prevCp), cint(cp))) * scale


proc stemDarkeningReport*(eng: FontEngine):
    tuple[verified: bool; delta: int32; propErrors: int32; hintLoad: int32] =
  ## Phase 5 diagnostics: empirical probe result on the regular face plus the
  ## summed FT_Property_Set errors and the resolved hint load flags.
  ## Note: FreeType stem darkening exists only for CFF/autofit/type1 drivers;
  ## TrueType native hinting (embedded Inter TTF) legitimately reports
  ## delta=0 — identical to Cairo/GTK on the same build.
  if eng == nil or eng.ftHinter == nil:
    return (verified: false, delta: 0'i32, propErrors: -1'i32, hintLoad: 0'i32)
  result = (verified: eng.stemDarkeningVerified, delta: eng.stemDarkeningDelta,
            propErrors: eng.ftHinter.stemPropErrors, hintLoad: eng.ftHinter.hintLoad)

proc makeTextMeasurer*(eng: FontEngine): TextMeasurer =
  ## Exports a UTF-8 rune-safe TextMeasurer matching src/contracts/i18n_types.nim.
  result = proc (text: string; fontSize: float32; fontWeight: int32; mono: bool): float32 {.closure.} =
    if text.len == 0:
      return 0.0'f32
    ## Phase 2: HarfBuzz advances (GPOS kerning) when shaping is enabled —
    ## layout and renderers share the same shaped advances (Pango parity).
    if eng.hbOn:
      let shaped = eng.shapeRunCached(text, fontSize, fontWeight, mono)
      if shaped != nil and shaped[].len > 0:
        var shapedTotal = 0.0'f32
        for i in 0 ..< shaped[].len:
          shapedTotal += shaped[][i].xAdvance
        return shapedTotal
    var total = 0.0'f32
    var prevCp = 0'i32
    var hasPrev = false
    for r in runes(text):
      let cp = int32(r)
      let req = faceForRequest(eng, cp, fontWeight, mono)
      let info = cast[ptr StbttFontInfo](req.info)
      ## Mirror ensureGlyph: synthetic bold is suppressed for monospace runs.
      let boldExtra = if fontWeight >= 600'i32 and not req.realBold and not mono:
                        max(0.5'f32, fontSize * 0.04'f32) else: 0.0'f32
      if req.stbValid and info != nil:
        let scale = float32(stbttScaleForPixelHeight(info, cfloat(fontSize)))
        if hasPrev:
          total += float32(stbttGetCodepointKernAdvance(info, cint(prevCp), cint(cp))) * scale
        var adv: cint = 0
        var lsb: cint = 0
        stbttGetCodepointHMetrics(info, cint(cp), addr adv, addr lsb)
        total += float32(adv) * scale + boldExtra
      else:
        total += ftAdvanceLogical(eng.ftHinter, req.ftIdx, cp,
                                  max(1'i32, int32(round(fontSize)))) + boldExtra
      prevCp = cp
      hasPrev = true
    result = total

proc makeTextMetricsMeasurer*(eng: FontEngine): TextMetricsMeasurer =
  ## ADR-016 vertical metrics for baseline alignment / cap-height centering.
  ## stb faces: hhea ascent/descent/lineGap + 'H'/'x' bitmap-box heights;
  ## FT-only faces: FreeType face metrics (cap/x heights estimated).
  let measureW = makeTextMeasurer(eng)
  result = proc (text: string; fontSize: float32; fontWeight: int32; mono: bool): TextMetrics {.closure.} =
    result = TextMetrics()
    result.width = measureW(text, fontSize, fontWeight, mono)
    let px = max(1'i32, int32(round(fontSize)))
    let reqH = faceForRequest(eng, 72'i32, fontWeight, mono) ## 'H'
    if reqH.stbValid:
      let info = cast[ptr StbttFontInfo](reqH.info)
      if info != nil:
        let scale = float32(stbttScaleForPixelHeight(info, cfloat(fontSize)))
        var asc: cint = 0
        var desc: cint = 0
        var gap: cint = 0
        stbttGetFontVMetrics(info, addr asc, addr desc, addr gap)
        result.ascent = float32(asc) * scale
        result.descent = float32(desc) * scale
        result.lineGap = float32(gap) * scale
        var ix0: cint = 0
        var iy0: cint = 0
        var ix1: cint = 0
        var iy1: cint = 0
        stbttGetCodepointBitmapBox(info, 72, cfloat(scale), cfloat(scale),
                                   addr ix0, addr iy0, addr ix1, addr iy1)
        result.capHeight = float32(iy1 - iy0)
        stbttGetCodepointBitmapBox(info, 120, cfloat(scale), cfloat(scale),
                                   addr ix0, addr iy0, addr ix1, addr iy1)
        result.xHeight = float32(iy1 - iy0)
        if reqH.ftIdx >= 0'i32:
          let ftm = ftFaceMetrics(eng.ftHinter, reqH.ftIdx, px)
          result.underlinePosition = ftm.underlinePos
          result.underlineThickness = ftm.underlineThickness
        else:
          result.underlinePosition = result.descent * 0.85'f32
          result.underlineThickness = max(1.0'f32, fontSize * 0.07'f32)
    elif reqH.ftIdx >= 0'i32:
      let ftm = ftFaceMetrics(eng.ftHinter, reqH.ftIdx, px)
      result.ascent = ftm.ascent
      result.descent = ftm.descent
      result.capHeight = ftm.ascent * 0.72'f32
      result.xHeight = ftm.ascent * 0.52'f32
      result.underlinePosition = ftm.underlinePos
      result.underlineThickness = ftm.underlineThickness

