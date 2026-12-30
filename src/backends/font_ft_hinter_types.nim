## FreeType hinter callback/ref types and face pixel-size cache.
## Layer 3 (backends): imports std/dynlib, ./font_ft_types.

import std/dynlib
import ./font_ft_types

type
  FtInitProc* = proc (alibrary: ptr pointer): cint {.cdecl.}
  FtDoneProc* = proc (library: pointer): cint {.cdecl, raises: [].}
  FtNewMemFaceProc* = proc (library: pointer; fileBase: ptr uint8; fileSize, faceIdx: clong; aface: ptr pointer): cint {.cdecl.}
  FtDoneFaceProc* = proc (face: pointer): cint {.cdecl, raises: [].}
  FtSetPixelSizesProc* = proc (face: pointer; w, h: uint32): cint {.cdecl, gcsafe, raises: [].}
  FtSelectSizeProc* = proc (face: pointer; strikeIndex: cint): cint {.cdecl, gcsafe, raises: [].}
  FtGetCharIdxProc* = proc (face: pointer; charCode: culong): cuint {.cdecl, gcsafe, raises: [].}
  FtLoadGlyphProc* = proc (face: pointer; glyphIdx: cuint; flags: int32): cint {.cdecl, gcsafe, raises: [].}
  FtEmboldenProc* = proc (slot: pointer) {.cdecl.}
  FtRenderGlyphProc* = proc (slot: pointer; renderMode: cint): cint {.cdecl.}
  FtPropertySetProc* = proc (library: pointer; moduleName, propertyName: cstring;
                            value: pointer): cint {.cdecl.}
  FtSetTransformProc* = proc (face: pointer; matrix: ptr FtMatrixObj; delta: ptr FtVectorObj) {.cdecl.}
  FtLcdFilterProc* = proc (library: pointer; filter: cint): cint {.cdecl.}
  FtVarAxisObj* {.bycopy.} = object
    name*: cstring
    minimum*, def*, maximum*: clong
    tag*: culong
    strid*: cuint
  FtMMVarObj* {.bycopy.} = object
    numAxis*, numDesigns*, numNamedstyles*: cuint
    axis*: ptr FtVarAxisObj
    namedstyle*: pointer
  FtGetMMVarProc* = proc (face: pointer; amaster: ptr ptr FtMMVarObj): cint {.cdecl.}
  FtDoneMMVarProc* = proc (library: pointer; master: ptr FtMMVarObj): cint {.cdecl.}
  FtSetVarDesignProc* = proc (face: pointer; numCoords: cuint; coords: ptr clong): cint {.cdecl.}

  FtHinterObj = object
    libHandle*: nil pointer
    ftLib*: nil pointer
    faces*: seq[nil pointer]
    facePx*: seq[int32]  ## last FT_Set_Pixel_Sizes height per face (-1 = dirty)
    vf*: seq[FtVfState]  ## cached variable-font axes + last applied coordinates per face
    coordsScratch*: seq[clong]
    doneFace*: nil FtDoneFaceProc
    doneLib*: nil FtDoneProc
    setPixelSizes*: nil FtSetPixelSizesProc
    selectSize*: nil FtSelectSizeProc
    getCharIdx*: nil FtGetCharIdxProc
    loadGlyph*: nil FtLoadGlyphProc
    newMemFace*: nil FtNewMemFaceProc
    emboldenSlot*: nil FtEmboldenProc
    renderGlyph*: nil FtRenderGlyphProc
    propertySet*: nil FtPropertySetProc
    setTransform*: nil FtSetTransformProc
    lcdFilterSet*: nil FtLcdFilterProc
    getMMVar*: nil FtGetMMVarProc
    doneMMVar*: nil FtDoneMMVarProc
    setVarDesign*: nil FtSetVarDesignProc
    hintLoad*: int32  ## Phase 4: FT_LOAD_* target from font-render settings
    stemDarkening*: bool  ## Phase 4/5: requested stem-darkening state
    stemPropErrors*: int32  ## Phase 5: summed FT_Property_Set errors (0 = accepted)
    lastWasColor*, wantShear*, lastDidShear*: bool

  FtHinter* = ref FtHinterObj

proc `=wasMoved`(h: var FtHinterObj) =
  h.libHandle = cast[pointer](nil)
  h.ftLib = cast[pointer](nil)
  h.faces = @[]
  h.facePx = @[]
  h.vf = @[]
  h.coordsScratch = @[]

proc `=destroy`(h: var FtHinterObj) =
  if h.ftLib != nil:
    let ftLib = cast[pointer](h.ftLib)
    let doneFace = h.doneFace
    if doneFace != nil:
      for i in 0 ..< h.faces.len:
        let f = h.faces[i]
        if f != nil: discard doneFace(f)
    h.faces.setLen(0)
    h.facePx.setLen(0)
    h.vf.setLen(0)
    let doneLib = h.doneLib
    if doneLib != nil: discard doneLib(ftLib)
    h.ftLib = cast[pointer](nil)
  if h.libHandle != nil:
    let lib = cast[LibHandle](h.libHandle)
    unloadLib(lib)
    h.libHandle = cast[pointer](nil)

proc ensureFacePx*(h: FtHinter; faceIdx: int; pxHeight: int32) =
  ## Avoids a redundant FT_Set_Pixel_Sizes call when the face is already at px.
  if h == nil: return
  if faceIdx < 0 or faceIdx > h.faces.high: return
  if h.facePx.len < h.faces.len: h.facePx.setLen(h.faces.len)
  if h.facePx[faceIdx] == pxHeight: return
  let face = h.faces[faceIdx]
  if face == nil: return
  let setPx = h.setPixelSizes
  if setPx == nil: return
  if setPx(face, 0'u32, uint32(pxHeight)) != 0 and h.selectSize != nil:
    let sel = h.selectSize
    if sel != nil: discard sel(face, 0.cint)
  h.facePx[faceIdx] = pxHeight

