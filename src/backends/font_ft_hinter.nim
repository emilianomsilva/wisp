## Optional runtime FreeType light-hinted glyph rasterizer (dynlib, zero -dev headers).
## Layer 3 (backends): imports sibling backend modules and std/* ONLY.

import std/dynlib
import ./[font_config, font_ft_hinter_types, font_ft_raster, font_ft_types]
export font_ft_types, font_ft_hinter_types, font_ft_raster

proc initFtHinter*(): nil FtHinter =
  const LibName =
    when defined(windows): "freetype.dll"
    elif defined(macosx): "libfreetype.6.dylib"
    else: "libfreetype.so.6"
  let lib = loadLib(LibName)
  if lib == nil: return nil
  let initFn = cast[FtInitProc](lib.symAddr("FT_Init_FreeType"))
  let doneFn = cast[FtDoneProc](lib.symAddr("FT_Done_FreeType"))
  let newFace = cast[FtNewMemFaceProc](lib.symAddr("FT_New_Memory_Face"))
  let doneFace = cast[FtDoneFaceProc](lib.symAddr("FT_Done_Face"))
  let setPx = cast[FtSetPixelSizesProc](lib.symAddr("FT_Set_Pixel_Sizes"))
  let selSz = cast[FtSelectSizeProc](lib.symAddr("FT_Select_Size"))
  let getIdx = cast[FtGetCharIdxProc](lib.symAddr("FT_Get_Char_Index"))
  let loadG = cast[FtLoadGlyphProc](lib.symAddr("FT_Load_Glyph"))
  let emb = cast[FtEmboldenProc](lib.symAddr("FT_GlyphSlot_Embolden"))
  let renG = cast[FtRenderGlyphProc](lib.symAddr("FT_Render_Glyph"))
  let propSet = cast[FtPropertySetProc](lib.symAddr("FT_Property_Set"))
  let setTr = cast[FtSetTransformProc](lib.symAddr("FT_Set_Transform"))
  let lcdFilt = cast[FtLcdFilterProc](lib.symAddr("FT_Library_SetLcdFilter"))
  let getMM = cast[FtGetMMVarProc](lib.symAddr("FT_Get_MM_Var"))
  let doneMM = cast[FtDoneMMVarProc](lib.symAddr("FT_Done_MM_Var"))
  let setVar = cast[FtSetVarDesignProc](lib.symAddr("FT_Set_Var_Design_Coordinates"))
  if initFn == nil or doneFn == nil or newFace == nil or doneFace == nil or
     setPx == nil or getIdx == nil or loadG == nil:
    unloadLib(lib); return nil
  var ftL: nil pointer = cast[pointer](nil)
  if initFn(addr ftL) != 0 or ftL == nil:
    unloadLib(lib); return nil
  ## Phase 4: system font-render settings drive hint target, LCD filter and
  ## stem darkening (fontconfig/env; defaults preserve the AUDIT behavior).
  let settings = queryFontRenderSettings()
  let hintLoad: int32 =
    case settings.hinting
    of "full": FtLoadTargetNormal
    of "none": FtLoadNoHinting
    else: FtLoadTargetLight ## "slight"/"medium" both map to FT light hinting
  ## LCD filter from settings (default 5-tap) so subpixel fringes stay balanced.
  if lcdFilt != nil:
    let filtCode: cint =
      case settings.lcdFilter
      of "none": 0.cint
      of "light": 2.cint
      of "legacy1": 3.cint
      of "legacy": 16.cint
      else: 1.cint ## FT_LCD_FILTER_DEFAULT
    discard lcdFilt(ftL, filtCode)
  ## AUDIT §1.3: enable stem darkening (no-stem-darkening = 0) so light-on-dark
  ## text keeps stroke weight. Per FreeType docs the property lives on the
  ## 'cff', 'autofit', 'type1' and 't1cid' modules (NOT 'truetype', which was
  ## set here before Phase 5 and silently did nothing for TTF fonts).
  ## Phase 5: capture FT_Property_Set errors instead of discarding them.
  var h = FtHinter(
    libHandle: cast[pointer](lib), ftLib: ftL, faces: @[], facePx: @[], doneFace: doneFace, doneLib: doneFn,
    setPixelSizes: setPx, selectSize: selSz, getCharIdx: getIdx, loadGlyph: loadG, newMemFace: newFace,
    emboldenSlot: emb, renderGlyph: renG, propertySet: propSet, setTransform: setTr,
    lcdFilterSet: lcdFilt, getMMVar: getMM, doneMMVar: doneMM, setVarDesign: setVar,
    hintLoad: hintLoad,
    stemDarkening: settings.stemDarkening, stemPropErrors: 0'i32
  )
  if propSet != nil:
    var noStemDarkening: uint8 = if settings.stemDarkening: 0'u8 else: 1'u8
    for moduleName in ["cff", "autofit", "type1", "t1cid"]:
      var modVar = moduleName
      var propVar = "no-stem-darkening"
      h.stemPropErrors += int32(propSet(ftL, toCString(modVar),
        toCString(propVar), addr noStemDarkening))
  result = h

proc addMemoryFace*(h: FtHinter; bytes: var string): int =
  ## Caller MUST guarantee `bytes` remains alive and un-reallocated while FtHinter lives.
  result = -1
  if h == nil or h.ftLib == nil or bytes.len == 0: return -1
  let ftLib = cast[pointer](h.ftLib)
  let newMemFace = h.newMemFace
  if newMemFace == nil: return -1
  var f: nil pointer = cast[pointer](nil)
  if newMemFace(ftLib, cast[ptr uint8](addr toOpenArray(bytes, 0, bytes.high)[0]), clong(bytes.len), 0, addr f) != 0 or f == nil:
    return -1
  h.faces.add(f)
  h.facePx.add(-1'i32)
  h.vf.add(FtVfState())
  result = h.faces.high


proc ftSetVarDesign*(h: FtHinter; faceIdx: int; weight: int32; italic = false): bool =
  ## Applies FreeType variable-font axes (wght, ital, slnt) when the face is a VF.
  ## Axes are queried once per face and coordinates are re-applied only on change.
  result = false
  if h == nil or h.getMMVar == nil or h.doneMMVar == nil or h.setVarDesign == nil:
    return false
  if faceIdx < 0 or faceIdx > h.faces.high or h.faces[faceIdx] == nil:
    return false
  let face = h.faces[faceIdx]
  if face == nil: return false
  if h.vf.len < h.faces.len: h.vf.setLen(h.faces.len)
  if not h.vf[faceIdx].checked:
    h.vf[faceIdx].checked = true
    var mm: pointer = cast[pointer](nil)
    let getMMVarFn = h.getMMVar
    if getMMVarFn == nil: return false
    let getMM = cast[proc (face: pointer; amaster: ptr pointer): cint {.cdecl.}](getMMVarFn)
    if getMM(cast[pointer](face), addr mm) != 0 or mm == nil:
      return false
    let mmP = cast[ptr FtMMVarObj](mm)
    if mmP.numAxis == 0'u32 or mmP.axis == nil:
      return false
    let ftLib = cast[pointer](h.ftLib)
    let doneMMVarFn = h.doneMMVar
    let n = int(mmP.numAxis)
    let axes = cast[ptr UncheckedArray[FtVarAxisObj]](mmP.axis)
    h.vf[faceIdx].axes.setLen(n)
    for i in 0 ..< n:
      let a = axes[i]
      h.vf[faceIdx].axes[i] = FtAxisRec(tag: uint32(a.tag), minimum: a.minimum,
                                        def: a.def, maximum: a.maximum)
      let tag = a.tag
      if tag == 0x77676874'u32 or tag == 0x6974616C'u32 or tag == 0x736C6E74'u32:
        h.vf[faceIdx].isVf = true
    if doneMMVarFn != nil and ftLib != nil:
      discard doneMMVarFn(ftLib, mmP)
  if not h.vf[faceIdx].isVf: return false
  if h.vf[faceIdx].hasApplied and h.vf[faceIdx].lastWeight == weight and
     h.vf[faceIdx].lastItalic == italic:
    return true
  let n = h.vf[faceIdx].axes.len
  h.coordsScratch.setLen(n)
  var changed = false
  for i in 0 ..< n:
    let ax = h.vf[faceIdx].axes[i]
    h.coordsScratch[i] = ax.def
    if ax.tag == 0x77676874'u32: # 'wght'
      h.coordsScratch[i] = clamp(clong(weight) shl 16, ax.minimum, ax.maximum)
      changed = true
    elif ax.tag == 0x6974616C'u32: # 'ital'
      h.coordsScratch[i] = clamp(clong(if italic: 1 shl 16 else: 0), ax.minimum, ax.maximum)
      changed = true
    elif ax.tag == 0x736C6E74'u32: # 'slnt'
      h.coordsScratch[i] = clamp(clong(if italic: -(12 shl 16) else: 0), ax.minimum, ax.maximum)
      changed = true
  if changed:
    let setVarDesign = h.setVarDesign
    if setVarDesign == nil: return false
    result = setVarDesign(face, cuint(n), addr h.coordsScratch[0]) == 0
    if result:
      h.vf[faceIdx].hasApplied = true
      h.vf[faceIdx].lastWeight = weight
      h.vf[faceIdx].lastItalic = italic
      if faceIdx < h.facePx.len: h.facePx[faceIdx] = -1'i32


proc coverageSum(h: FtHinter; faceIdx: int; codepoint, pxHeight: int32): int =
  ## Total grayscale coverage of one glyph (stem-darkening probe metric).
  result = 0
  var ox: int32 = 0
  var oy: int32 = 0
  var bw: int32 = 0
  var bh: int32 = 0
  var px: seq[uint8] = @[]
  var didBold = false
  var wasLcd = false
  if rasterizeHintedGlyph(h, faceIdx, codepoint, pxHeight, false, ox, oy, bw, bh,
                          px, didBold, wasLcd, 0'i32, false):
    for v in px: result += int(v)

proc probeStemDarkening*(h: FtHinter; faceIdx: int):
    tuple[delta: int; propErrors: int32] =
  ## Phase 5: empirically verify stem darkening actually takes effect.
  ## Rasterizes 'H' at small text sizes (where darkening matters) with the
  ## `no-stem-darkening` property off/on, and reports the coverage delta
  ## (darkening can only add ink) plus summed FT_Property_Set errors.
  ## The requested state (settings) is restored before returning.
  result = (delta: 0, propErrors: -1'i32)
  if h == nil or h.propertySet == nil or faceIdx < 0 or faceIdx > h.faces.high:
    return result
  var errs = 0'i32
  var disableSD: uint8 = 1'u8 ## no-stem-darkening = 1 disables darkening
  var enableSD: uint8 = 0'u8
  let ftLib = cast[pointer](h.ftLib)
  let propSet = h.propertySet
  if propSet == nil or ftLib == nil: return (delta: 0, propErrors: -1'i32)
  for moduleName in ["cff", "autofit", "type1", "t1cid"]:
    var modVar = moduleName
    var propVar = "no-stem-darkening"
    errs += int32(propSet(ftLib, toCString(modVar), toCString(propVar), addr disableSD))
  let sumOff = coverageSum(h, faceIdx, int32(ord('H')), 12'i32) +
    coverageSum(h, faceIdx, int32(ord('i')), 12'i32)
  for moduleName in ["cff", "autofit", "type1", "t1cid"]:
    var modVar = moduleName
    var propVar = "no-stem-darkening"
    errs += int32(propSet(ftLib, toCString(modVar), toCString(propVar), addr enableSD))
  let sumOn = coverageSum(h, faceIdx, int32(ord('H')), 12'i32) +
    coverageSum(h, faceIdx, int32(ord('i')), 12'i32)
  let restore = if h.stemDarkening: enableSD else: disableSD
  for moduleName in ["cff", "autofit", "type1", "t1cid"]:
    var modVar = moduleName
    var propVar = "no-stem-darkening"
    errs += int32(propSet(ftLib, toCString(modVar), toCString(propVar), addr restore))
  h.stemPropErrors = errs
  result = (delta: sumOn - sumOff, propErrors: errs)
