## System-font discovery + registration for named faces (Wave T typography).
## Layer 3 (backends): imports sibling font_stb and std/[os, strutils] only.
## First registration wins for the primary family (caller order = priority):
## registerSystemFonts sets the primary family only when none is set yet.

import std/[os, strutils, syncio]
import ./[font_faces, font_stb]

const
  EmbedExtraFonts = not defined(wispTiny) and not defined(wispMinimalFonts)
when EmbedExtraFonts:
  const
    EmbeddedInterMedium = ""
    EmbeddedInterSemiBold = ""
    EmbeddedInterBold = ""

proc systemFontPaths*(family: string; weight: int32; mono = false): seq[string] =
  ## Candidate font file paths for a family/weight bucket on this OS.
  ## Absent files are harmless: callers probe with fileExists before use.
  let bucket = weightBucket(weight)
  let fam = toLowerAscii(family)
  if mono or fam == "mono" or fam == "monospace":
    when defined(windows):
      result = @["C:/Windows/Fonts/consola.ttf", "C:/Windows/Fonts/cour.ttf"]
    elif defined(macosx):
      result = @["/System/Library/Fonts/Supplemental/Courier New.ttf",
                 "/System/Library/Fonts/Menlo.ttc"]
    else:
      if bucket >= 600'i32:
        result = @["/usr/share/fonts/truetype/noto/NotoSansMono-Bold.ttf",
                   "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf"]
      else:
        result = @["/usr/share/fonts/truetype/noto/NotoSansMono-Regular.ttf",
                   "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf"]
    return result
  when defined(windows):
    case fam
    of "segoe ui":
      case bucket
      of 700'i32: result = @["C:/Windows/Fonts/segoeuib.ttf"]
      of 600'i32: result = @["C:/Windows/Fonts/seguisb.ttf"]
      else: result = @["C:/Windows/Fonts/segoeui.ttf"]
    of "noto sans":
      if bucket >= 700'i32:
        result = @["C:/Windows/Fonts/NotoSans-Bold.ttf", "C:/Windows/Fonts/NotoSans-Regular.ttf"]
      else:
        result = @["C:/Windows/Fonts/NotoSans-Regular.ttf"]
    of "inter":
      if bucket >= 700'i32:
        result = @["C:/Windows/Fonts/Inter-Bold.ttf", "C:/Windows/Fonts/Inter-Regular.ttf"]
      elif bucket >= 600'i32:
        result = @["C:/Windows/Fonts/Inter-SemiBold.ttf", "C:/Windows/Fonts/Inter-Regular.ttf"]
      elif bucket >= 500'i32:
        result = @["C:/Windows/Fonts/Inter-Medium.ttf", "C:/Windows/Fonts/Inter-Regular.ttf"]
      else:
        result = @["C:/Windows/Fonts/Inter-Regular.ttf"]
    of "roboto":
      if bucket >= 700'i32:
        result = @["C:/Windows/Fonts/Roboto-Bold.ttf", "C:/Windows/Fonts/Roboto-Regular.ttf"]
      else:
        result = @["C:/Windows/Fonts/Roboto-Regular.ttf"]
    else:
      result = @[]
  elif defined(macosx):
    case fam
    of "noto sans", "sf pro", "sfns", "helvetica neue", "helveticaneue":
      result = @["/System/Library/Fonts/SFNS.ttf",
                 "/System/Library/Fonts/HelveticaNeue.ttc"]
    else:
      result = @[]
  else:
    case fam
    of "noto sans":
      case bucket
      of 500'i32: result = @["/usr/share/fonts/truetype/noto/NotoSans-Medium.ttf"]
      of 600'i32: result = @["/usr/share/fonts/truetype/noto/NotoSans-SemiBold.ttf"]
      of 700'i32: result = @["/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf"]
      else: result = @["/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf"]
    of "inter":
      case bucket
      of 500'i32: result = @["/usr/share/fonts/opentype/inter/Inter-Medium.otf"]
      of 600'i32: result = @["/usr/share/fonts/opentype/inter/Inter-SemiBold.otf"]
      of 700'i32: result = @["/usr/share/fonts/opentype/inter/Inter-Bold.otf"]
      else: result = @["/usr/share/fonts/opentype/inter/Inter-Regular.otf"]
    of "dejavu sans":
      if bucket >= 700'i32:
        result = @["/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"]
      else:
        result = @["/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"]
    of "liberation sans":
      if bucket >= 700'i32:
        result = @["/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"]
      else:
        result = @["/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf"]
    of "roboto":
      case bucket
      of 500'i32:
        result = @["/usr/share/fonts/truetype/roboto/unhinted/RobotoTTF-Medium.ttf",
                   "/usr/share/fonts/truetype/roboto/Roboto-Medium.ttf"]
      of 600'i32:
        result = @["/usr/share/fonts/truetype/roboto/unhinted/RobotoTTF-Medium.ttf",
                   "/usr/share/fonts/truetype/roboto/unhinted/RobotoTTF-Bold.ttf",
                   "/usr/share/fonts/truetype/roboto/Roboto-Bold.ttf"]
      of 700'i32:
        result = @["/usr/share/fonts/truetype/roboto/unhinted/RobotoTTF-Bold.ttf",
                   "/usr/share/fonts/truetype/roboto/Roboto-Bold.ttf"]
      else:
        result = @["/usr/share/fonts/truetype/roboto/unhinted/RobotoTTF-Regular.ttf",
                   "/usr/share/fonts/truetype/roboto/Roboto-Regular.ttf"]
    else:
      result = @[]

proc addLazyFallbacks(eng: FontEngine) =
  ## Defer large script faces until a glyph in their Unicode block is requested.
  eng.addLazyFallbackFace("noto sans cjk", "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc", 400'i32, lffCjk)
  eng.addLazyFallbackFace("noto sans cjk", "/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc", 700'i32, lffCjk)
  eng.addLazyFallbackFace("noto sans arabic", "/usr/share/fonts/truetype/noto/NotoSansArabic-Regular.ttf", 400'i32, lffArabic)
  eng.addLazyFallbackFace("noto sans arabic", "/usr/share/fonts/truetype/noto/NotoSansArabic-Bold.ttf", 700'i32, lffArabic)
  eng.addLazyFallbackFace("noto sans symbols", "/usr/share/fonts/truetype/noto/NotoSansSymbols-Regular.ttf", 400'i32, lffSymbols)
  eng.addLazyFallbackFace("noto sans symbols", "/usr/share/fonts/truetype/noto/NotoSansSymbols2-Regular.ttf", 400'i32, lffSymbols)
  eng.addLazyFallbackFace("noto color emoji", "/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf", 400'i32, lffEmoji)

proc registerSystemFonts*(eng: FontEngine; families: seq[string]): int =
  ## Registers the first existing file per family/weight bucket (400/500/600/700)
  ## plus a mono face. WISP_FONT env override is honored first: a readable
  ## file there becomes families[0]'s 400 face and the primary family, and this
  ## returns immediately. Otherwise the primary family is set (lowercased) to the
  ## first family with >=1 registered face ONLY if no primary family is set yet
  ## (first registration wins; caller order = priority). Returns total count.
  if eng == nil: return 0
  let envPath = getEnv("WISP_FONT")
  if envPath.len > 0:
    let envFamily = if families.len > 0: families[0] else: "system"
    if registerNamedFontFile(eng, envFamily, 400'i32, envPath):
      setPrimaryFamily(eng, envFamily)
      return 1
  when defined(wispMinimalFonts):
    result = 0
    if families.len > 0:
      for path in systemFontPaths(families[0], 400'i32):
        if fileExists(path) and registerNamedFontFile(eng, families[0], 400'i32, path):
          setPrimaryFamily(eng, families[0])
          inc result
          break
      for path in systemFontPaths(families[0], 400'i32, mono = true):
        if fileExists(path) and registerNamedFontFile(eng, families[0], 400'i32, path,
                                                       isMono = true):
          inc result
          break
    return
  var total = 0
  var firstRegistered = ""
  for fam in families:
    var famCount = 0
    for bucket in [400'i32, 500'i32, 600'i32, 700'i32]:
      for path in systemFontPaths(fam, bucket):
        if fileExists(path) and registerNamedFontFile(eng, fam, bucket, path):
          inc total; inc famCount; break
      if bucket in [400'i32, 700'i32]:
        for path in systemFontPaths(fam, bucket):
          let itPath = path.replace("-Regular.", "-Italic.").replace("-Bold.", "-BoldItalic.").replace(".ttf", "-Oblique.ttf")
          if itPath != path and fileExists(itPath) and registerNamedFontFile(eng, fam, bucket, itPath, isItalic = true):
            inc total; break
    if famCount > 0 and firstRegistered.len == 0:
      firstRegistered = fam
  if families.len > 0:
    var mono400Path = ""
    for bucket in [400'i32, 700'i32]:
      for path in systemFontPaths(families[0], bucket, mono = true):
        if bucket == 700'i32 and path == mono400Path: continue
        if fileExists(path) and registerNamedFontFile(eng, families[0], bucket, path,
                                                      isMono = true):
          inc total
          if bucket == 400'i32: mono400Path = path
          break
  addLazyFallbacks(eng)
  if total > 0 and firstRegistered.len > 0 and primaryFamilyName(eng).len == 0:
    setPrimaryFamily(eng, firstRegistered)
  result = total

proc registerSystemFontsMinimal*(eng: FontEngine): int =
  ## Memory-lean bootstrap default: no bulk sans families (embedded Inter covers
  ## UI text); only mono faces + lazy script/emoji fallbacks are registered.
  if eng == nil: return 0
  let envPath = getEnv("WISP_FONT")
  if envPath.len > 0:
    if registerNamedFontFile(eng, "Inter", 400'i32, envPath):
      setPrimaryFamily(eng, "Inter")
      addLazyFallbacks(eng)
      return 1
  result = 0
  var mono400Path = ""
  for bucket in [400'i32, 700'i32]:
    for path in systemFontPaths("Noto Sans", bucket, mono = true):
      if bucket == 700'i32 and path == mono400Path: continue
      if fileExists(path) and registerNamedFontFile(eng, "Noto Sans", bucket, path, isMono = true):
        inc result
        if bucket == 400'i32: mono400Path = path
        break
  addLazyFallbacks(eng)

proc registerEmbeddedInterWeights*(eng: FontEngine): int =
  ## Registers the bundled Inter Medium/SemiBold/Bold OTF weights (Plan A:
  ## FreeType rasterizes the CFF outlines; stb supplies cmap/hmtx advances).
  ## Does NOT set the primary family; the caller decides priority.
  result = 0
  if eng == nil: return 0
  when EmbedExtraFonts:
    # Nimony: staticRead unavailable; load vendored OTFs at runtime.
    let fontCandidates = ["src/vendor/fonts", "../vendor/fonts", "vendor/fonts"]
    for base in fontCandidates:
      let med = base & "/Inter-Medium.otf"
      let semi = base & "/Inter-SemiBold.otf"
      let bold = base & "/Inter-Bold.otf"
      if fileExists(med) and fileExists(semi) and fileExists(bold):
        try:
          if registerNamedFont(eng, "inter", 500'i32, readFile(med)): inc result
          if registerNamedFont(eng, "inter", 600'i32, readFile(semi)): inc result
          if registerNamedFont(eng, "inter", 700'i32, readFile(bold)): inc result
        except ErrorCode:
          discard
        break

proc preferredUiFamilies*(): seq[string] =
  when defined(windows):
    result = @["Segoe UI", "Inter", "Noto Sans"]
  elif defined(macosx):
    result = @["SF Pro", "Helvetica Neue", "Inter", "Noto Sans"]
  else:
    result = @["Noto Sans", "Inter", "DejaVu Sans", "Liberation Sans", "Roboto"]
