## Named-face glyph resolution and registration for the font engine.
## Layer 3 (backends): imports sibling font modules and std/* ONLY.

import std/[os, strutils, syncio]
import ./[font_cache_types, font_ft_hinter, font_stb_ffi, font_types]

proc faceHasGlyph*(eng: FontEngine; i: int32; cp: int32): bool =
  if cp <= 32'i32: return true
  if eng.namedFaces[int(i)].stbOk:
    result = stbttFindGlyphIndex(addr eng.namedFaces[int(i)].info, cint(cp)) != 0
  else:
    result = ftGlyphIndex(eng.ftHinter, eng.namedFaces[int(i)].ftIdx, cp) > 0'i32

func isScriptFallbackFamily*(family: string): bool =
  ## Families registered purely for script coverage (font_system ScriptFallbacks).
  family.contains("cjk") or family.contains("arabic") or family.contains("symbols") or
  family.contains("emoji") or family.contains("math") or family.contains("devanagari") or
    family.contains("hebrew") or family.contains("hangul") or family.contains("thai") or
    family.contains("naskh")

func matchesLazyFallbackGroup(group: LazyFontFallbackGroup; cp: int32): bool =
  case group
  of lffArabic:
    result = (cp >= 0x0600'i32 and cp <= 0x08FF'i32) or
      (cp >= 0xFB50'i32 and cp <= 0xFDFF'i32) or
      (cp >= 0xFE70'i32 and cp <= 0xFEFF'i32) or
      (cp >= 0x1EE00'i32 and cp <= 0x1EEFF'i32)
  of lffCjk:
    result = (cp >= 0x2E80'i32 and cp <= 0x9FFF'i32) or
      (cp >= 0xF900'i32 and cp <= 0xFAFF'i32) or
      (cp >= 0x20000'i32 and cp <= 0x3134F'i32)
  of lffEmoji:
    result = cp >= 0x1F000'i32 and cp <= 0x1FAFF'i32
  of lffSymbols:
    result = (cp >= 0x2000'i32 and cp <= 0x2BFF'i32) or
      (cp >= 0x1D000'i32 and cp <= 0x1D2FF'i32) or
      (cp >= 0x2600'i32 and cp <= 0x27BF'i32)

proc addLazyFallbackFace*(eng: FontEngine; family, path: string; weight: int32;
                          group: LazyFontFallbackGroup) =
  if eng == nil: return
  for i in 0 ..< eng.lazyFallbacks.len:
    let fallback = eng.lazyFallbacks[i]
    if fallback.family == toLowerAscii(family) and fallback.path == path and
       fallback.weight == weightBucket(weight):
      return
  eng.lazyFallbacks.add(LazyFontFallback(
    family: toLowerAscii(family), path: path, weight: weightBucket(weight),
    group: group, loaded: false))

proc loadLazyFallbackFaces*(eng: FontEngine; cp, weight: int32): bool =
  result = false
  if eng == nil: return false
  let bucket = weightBucket(weight)
  for i in 0 ..< eng.lazyFallbacks.len:
    if eng.lazyFallbacks[i].loaded or
       (eng.lazyFallbacks[i].weight >= 600'i32 and bucket < 600'i32) or
       not matchesLazyFallbackGroup(eng.lazyFallbacks[i].group, cp):
      continue
    eng.lazyFallbacks[i].loaded = true
    let path = eng.lazyFallbacks[i].path
    if not fileExists(path): continue
    var holder: ref string
    new(holder)
    try:
      holder[] = readFile(path)
    except ErrorCode:
      continue
    let family = eng.lazyFallbacks[i].family
    let faceWeight = eng.lazyFallbacks[i].weight
    if eng.registerNamedFace(family, faceWeight, holder, false, false):
      result = true

proc namedFaceRequest*(eng: FontEngine; namedIdx: int32): FaceReq =
  let face = eng.namedFaces[int(namedIdx)]
  result = (cast[nil ptr StbttFontInfo](addr eng.namedFaces[int(namedIdx)].info),
            face.ftIdx, 100'i32 + namedIdx, face.weight >= 600'i32,
            face.isItalic, face.stbOk, namedIdx)

proc findNamedFace*(eng: FontEngine; cp: int32; bucket: int32; mono: bool;
                   mode: int32; italic = false): int32 =
  ## mode 0: primary exact bucket; 1: primary nearest weight; 2: script
  ## fallback families (any weight, nearest); 3: any family exact bucket.
  ## AUDIT bug #9: tiers 1-2 stop bold/semi-bold CJK/Arabic tofu and stop
  ## weight-500/600 silently switching family mid-screen to embedded Inter.
  result = -1'i32
  var bestDist = 1_000_000'i32
  for pass in 0 .. (if italic: 1 else: 0):
    let wantItal = italic and pass == 0
    for i in 0 .. eng.namedFaces.high:
      let face = eng.namedFaces[i]
      if face.isMono != mono or face.isItalic != wantItal: continue
      case mode
      of 0'i32:
        if face.family != eng.primaryFamily or face.weight != bucket: continue
      of 1'i32:
        if face.family != eng.primaryFamily: continue
      of 2'i32:
        if face.family == eng.primaryFamily or not isScriptFallbackFamily(face.family): continue
      else:
        if face.weight != bucket: continue
      if not faceHasGlyph(eng, int32(i), cp): continue
      if mode <= 1'i32 or mode == 2'i32:
        let dist = abs(int(face.weight) - int(bucket))
        if dist < int(bestDist):
          bestDist = int32(dist); result = int32(i)
          if dist == 0: break
      else:
        return int32(i)
    if result >= 0'i32: break

proc facePtr*(eng: FontEngine; fontWeight: int32; mono = false): tuple[info: ptr StbttFontInfo, isBold: bool] {.inline.} =
  if mono and eng.hasMono:
    result = (addr eng.monoInfo, false)
  elif fontWeight >= 600'i32 and eng.hasBold:
    result = (addr eng.boldInfo, true)
  else:
    result = (addr eng.regInfo, false)
proc registerNamedFace*(eng: FontEngine; family: string; weight: int32;
                       holder: ref string; isMono, isItalic: bool): bool =
  if eng == nil or holder == nil or holder[].len == 0: return false
  var face = NamedFace(family: toLowerAscii(family), weight: weightBucket(weight),
                       isMono: isMono, isItalic: isItalic, holder: holder, ftIdx: -1'i32,
                       hbFaceIdx: -1'i32, stbOk: false)
  var holderBytes = face.holder[]
  let facePtr = cast[ptr uint8](addr toOpenArray(holderBytes, 0, holderBytes.high)[0])
  face.stbOk = stbttInitFont(addr face.info, facePtr, stbttFirstFontOffset(facePtr)) != 0
  face.ftIdx = int32(addMemoryFace(eng.ftHinter, holderBytes))
  face.holder[] = holderBytes
  if not face.stbOk and face.ftIdx < 0'i32: return false
  eng.namedFaces.add(face)
  invalidateFaceCaches(eng)
  result = true
