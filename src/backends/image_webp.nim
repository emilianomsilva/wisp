## WebP image decoder via the system libwebp (dynamic loading, no headers).
## Layer 3 (backends): imports std/[dynlib] ONLY. When libwebp is absent the
## decoder reports ok=false and callers keep their existing stb path.

import std/dynlib

type
  WebpGetInfoFn = nil proc (data: ptr uint8; size: csize_t; w, h: ptr cint): cint {.cdecl.}
  WebpDecodeRgbaFn = nil proc (data: ptr uint8; size: csize_t; w, h: ptr cint): ptr uint8 {.cdecl.}
  WebpFreeFn = nil proc (p: pointer) {.cdecl.}

  WebpApi = object
    handle: nil pointer
    getInfo: WebpGetInfoFn
    decodeRgba: WebpDecodeRgbaFn
    freePixels: WebpFreeFn

var gWebp: WebpApi = WebpApi(handle: nil, getInfo: nil, decodeRgba: nil, freePixels: nil)
var gWebpProbed = false

proc webpLibName(): string =
  when defined(windows): "webp.dll"
  elif defined(macosx): "libwebp.dylib"
  else: "libwebp.so.7"

proc webpApi(): nil ptr WebpApi =
  ## Lazily loads libwebp once; nil when unavailable (decoder degrades).
  {.cast(assumeSync).}:
    if not gWebpProbed:
      gWebpProbed = true
      let h = loadLib(webpLibName())
      if pointer(h) != nil:
        gWebp.handle = cast[pointer](h)
        gWebp.getInfo = cast[WebpGetInfoFn](h.symAddr(cstring("WebPGetInfo")))
        gWebp.decodeRgba = cast[WebpDecodeRgbaFn](h.symAddr(cstring("WebPDecodeRGBA")))
        gWebp.freePixels = cast[WebpFreeFn](h.symAddr(cstring("WebPFree")))
    if gWebp.decodeRgba == nil: return nil
    return addr gWebp

proc isWebpBytes*(data: string): bool =
  ## RIFF....WEBP container magic.
  data.len >= 12 and data[0 .. 3] == "RIFF" and data[8 .. 11] == "WEBP"

proc decodeWebpBytes*(data: string): tuple[ok: bool; width, height: int32; rgba: seq[uint8]] =
  ## Decodes a WebP payload to tightly packed RGBA8. ok=false when libwebp is
  ## missing or the payload is invalid, so callers can fall back cleanly.
  result = (ok: false, width: int32(0), height: int32(0), rgba: newSeq[uint8](0))
  let api = webpApi()
  if api == nil or data.len == 0: return
  var w: cint = 0
  var h: cint = 0
  var dataVar = data
  let ptrBuf = cast[ptr uint8](addr toOpenArray(dataVar, 0, dataVar.high)[0])
  if api.getInfo != nil and api.getInfo(ptrBuf, csize_t(data.len), addr w, addr h) == 0: return
  let pixels = api.decodeRgba(ptrBuf, csize_t(data.len), addr w, addr h)
  if pixels == nil or w <= 0 or h <= 0: return
  defer: api.freePixels(pixels)
  let total = int(w) * int(h) * 4
  result.width = int32(w)
  result.height = int32(h)
  result.rgba = newSeq[uint8](total)
  copyMem(addr result.rgba[0], pixels, total)
  result.ok = true
