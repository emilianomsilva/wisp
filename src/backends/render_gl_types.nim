## Shared OpenGL 3.3 renderer types and batch-flush helpers (split from
## render_gl.nim so render_gl_layer.nim is a standalone imported module).
## Layer 3 (backends): imports contracts/* and sibling backend modules ONLY.

import std/[hashes, math, tables]
import contracts/geometry
import ./[font_stb, gl_loader, render_gl_images, visual_math]
export visual_math.srgbToLinear, visual_math.linearColorF4, visual_math.srgbByteToLinear, visual_math.colorToLinearF4

const
  RectFloats* = 34
  ShadowFloats* = 18 ## pos2 local2 half2 radii4 params4(blur,inset,offX,offY) color4
  GradFloats* = 4
  ImageFloats* = 16
  TextFloats* = 8
  PathFloats* = 6

type
  GlClip* = object
    rect*: Rect
    radii*: CornerRadii
    hasRadii*: bool

  GlClipUniforms* = object
    rectLoc*, radiiLoc*, onLoc*, scaleLoc*, vpLoc*, linearLoc*: GlInt

  EmojiTexKey* = object
    faceIdx*: int32 ## face index for shaped glyphs, -1 for codepoint fallback
    glyphId*: uint32
    w*, h*: int32

  GlFbo* = object
    fbo*, tex*: GlUint
    w*, h*: int32

  GlLayerState* = object
    layer*: GlFbo
    prevFbo*: GlUint
    rect*: Rect
    radii*: CornerRadii
    hasRadii*: bool
    opacity*: float32
    fallback*: bool ## true when no FBO could be created (children drew direct)

  GlRenderer* = ref object
    gl*: GlProcs
    font*: FontEngine
    rectProg*, shadowProg*, gradProg*, imageProg*, textProg*, pathProg*, blurProg*: GlUint
    textLcdProg*: GlUint
    copyProg*: GlUint ## Phase 3 final encode blit (surface FBO -> default FB)
    lcdDual*: bool ## true when LCD dual-source text blending is active
    encodeFinal*: bool ## Phase 3: render into sRGB surface FBO + encode blit
    surfaceFbo*: GlFbo ## persistent Phase-3 surface target (never pooled away)
    surfaceMsaaFbo*: GlUint ## 4x MSAA renderbuffer FBO resolving into surfaceFbo.tex
    surfaceMsaaRbo*: GlUint ## multisampled color renderbuffer for surfaceMsaaFbo
    surfaceMsaaW*, surfaceMsaaH*: int32 ## pixel size the MSAA FBO was created for
    surfaceMsaaSamples*: int32 ## sample count (0 = MSAA unavailable)
    uCopyVp*, uCopyTex*, uCopyEncode*: GlInt
    dumpFrameCount*: int ## env-gated framebuffer PPM dump counter (diagnostics)
    srgbProbed*: bool ## Phase 3: default-framebuffer sRGB probe done
    rectVao*, rectVbo*, shadowVao*, shadowVbo*, gradVao*, gradVbo*: GlUint
    imageVao*, imageVbo*, textVao*, textVbo*, pathVao*, pathVbo*: GlUint
    atlasTex*: GlUint
    images*: Table[string, GlImageTex]
    imageOrder*: seq[string]
    emojiTex*: Table[EmojiTexKey, GlImageTex]
    emojiOrder*: seq[EmojiTexKey]
    dumpFrameEnv*, srgbProbeEnv*: bool ## cached per-renderer env flags
    uRectVp*, uShadowVp*, uTextVp*, uTextAtlas*, uImageVp*, uImageTex*, uPathVp*: GlInt
    uTextGamma*, uTextLcdGamma*: GlInt
    linearOn*: bool ## Phase 3: linear-light blending + sRGB tools active
    uGradVp*, uGradHalf*, uGradRadii*, uGradKind*, uGradAngle*, uGradCenter*: GlInt
    uGradCount*, uGradOffsets*, uGradColors*: GlInt
    uBlurVp*, uBlurTex*, uBlurDir*, uBlurRadius*: GlInt
    rectVerts*, shadowVerts*, textVerts*, pathVerts*: seq[float32]
    clipStack*: seq[GlClip]
    clipUniforms*: seq[tuple[prog: GlUint, u: GlClipUniforms]]
    clipUniformIdx*: Table[GlUint, int]
    bandClearBuf*: seq[uint8] ## reused atlas band-clear upload buffer
    vboCaps*: Table[GlUint, int] ## grow-only VBO capacities
    fboPool*: seq[GlFbo]
    layerStack*: seq[GlLayerState]
    boundFbo*: GlUint
    drawableW*, drawableH*: int32
    logicalW*, logicalH*, dpiScale*, dpiScaleY*: float32

func intersectRect*(a, b: Rect): Rect =
  let x0 = max(a.x, b.x); let y0 = max(a.y, b.y)
  let x1 = min(a.x + a.w, b.x + b.w); let y1 = min(a.y + a.h, b.y + b.h)
  result = Rect(x: x0, y: y0, w: max(0.0'f32, x1 - x0), h: max(0.0'f32, y1 - y0))

proc setClipUniforms*(r: GlRenderer; prog: GlUint) =
  ## ADR-015 rounded clip: screen-space SDF mask uniforms (GLSL clipMaskFn).
  var idx = r.clipUniformIdx.getOrDefault(prog, -1)
  if idx < 0:
    for i in 0 ..< r.clipUniforms.len:
      if r.clipUniforms[i].prog == prog:
        idx = i
        r.clipUniformIdx[prog] = i
        break
  if idx < 0 or idx >= r.clipUniforms.len: return
  let u = r.clipUniforms[idx].u
  if r.clipStack.len == 0 or not r.clipStack[^1].hasRadii:
    if r.clipStack.len == 0:
      r.gl.uniform1f(u.onLoc, 0.0'f32); return
    let c = r.clipStack[^1]
    r.gl.uniform4f(u.rectLoc, c.rect.x, c.rect.y, c.rect.w, c.rect.h)
    r.gl.uniform4f(u.radiiLoc, 0.0'f32, 0.0'f32, 0.0'f32, 0.0'f32)
    r.gl.uniform1f(u.onLoc, 1.0'f32)
  else:
    let c = r.clipStack[^1]
    r.gl.uniform4f(u.rectLoc, c.rect.x, c.rect.y, c.rect.w, c.rect.h)
    r.gl.uniform4f(u.radiiLoc, c.radii.topLeft, c.radii.topRight, c.radii.bottomRight, c.radii.bottomLeft)
    r.gl.uniform1f(u.onLoc, 1.0'f32)
  r.gl.uniform2f(u.scaleLoc, r.dpiScale, r.dpiScaleY)
  r.gl.uniform2f(u.vpLoc, r.logicalW, r.logicalH)

func nextVboCapacity*(currentBytes, neededBytes: int): int {.inline.} =
  ## Grow-only VBO capacity policy: double high-water mark, min 256 bytes.
  max(neededBytes, max(256, currentBytes * 2))

proc trimImageOrder*(order: var seq[string]; keepId: string; cap: int): seq[string] =
  ## Pure bounded-cache eviction policy; returns evicted ids (oldest first).
  result = @[]
  while order.len > cap:
    var idx = 0
    if order[0] == keepId and order.len > 1: idx = 1
    let oldId = order[idx]
    order.delete(idx)
    if oldId != keepId: result.add(oldId)

proc estimatedVramBytes*(r: GlRenderer): int64 =
  ## Estimated GPU memory owned by this renderer: glyph atlas, VBO high-water
  ## capacities, FBO/MSAA targets, image/emoji textures and active layers.
  if r == nil: return 0
  result = int64(AtlasSize) * int64(AtlasSize) * 4'i64
  for _, cap in uncheckedBorrow(r.vboCaps):
    result += int64(cap)
  for _, img in uncheckedBorrow(r.images):
    result += int64(img.w) * int64(img.h) * 4'i64 * 4'i64 div 3'i64
  for _, img in uncheckedBorrow(r.emojiTex):
    result += int64(img.w) * int64(img.h) * 4'i64
  if r.surfaceFbo.fbo != 0'u32:
    result += int64(r.surfaceFbo.w) * int64(r.surfaceFbo.h) * 4'i64
  if r.surfaceMsaaFbo != 0'u32 and r.surfaceMsaaW > 0:
    result += int64(r.surfaceMsaaW) * int64(r.surfaceMsaaH) * 4'i64 *
              int64(max(1'i32, r.surfaceMsaaSamples))
  for i in 0 ..< r.fboPool.len:
    let f = r.fboPool[i]
    result += int64(f.w) * int64(f.h) * 4'i64 * 2'i64
  for i in 0 ..< r.layerStack.len:
    let st = r.layerStack[i]
    result += int64(st.layer.w) * int64(st.layer.h) * 4'i64 * 2'i64

proc uploadVerts*(r: GlRenderer; target: GlEnum; vbo: GlUint;
                  data: pointer; byteCount: int) =
  ## Grow-only GPU buffer reuse: keeps a high-water capacity per VBO and only
  ## reallocates when a batch exceeds it (no per-frame storage churn).
  if byteCount <= 0: return
  let cap = r.vboCaps.getOrDefault(vbo, 0)
  if byteCount <= cap and r.gl.bufferSubData != nil:
    r.gl.bufferSubData(target, 0, byteCount, data)
  else:
    let newCap = nextVboCapacity(cap, byteCount)
    r.gl.bufferData(target, newCap, cast[pointer](0), GlDynamicDraw)
    r.vboCaps[vbo] = newCap
    if r.gl.bufferSubData != nil:
      r.gl.bufferSubData(target, 0, byteCount, data)
    else:
      r.gl.bufferData(target, byteCount, data, GlDynamicDraw)

proc uploadVerts*(r: GlRenderer; target: GlEnum; data: pointer; byteCount: int) {.inline.} =
  ## Legacy 4-arg overload for probe/layer callers with a bound VBO.
  r.uploadVerts(target, 0'u32, data, byteCount)

proc flushVerts*(r: GlRenderer; prog, vao, vbo: GlUint; uVp: GlInt;
                 data: pointer; floatCount, floatsPerVert: int) =
  if floatCount <= 0 or floatsPerVert <= 0: return
  r.gl.useProgram(prog)
  r.gl.uniform2f(uVp, r.logicalW, r.logicalH)
  r.setClipUniforms(prog)
  r.gl.bindVertexArray(vao); r.gl.bindBuffer(GlArrayBuffer, vbo)
  r.uploadVerts(GlArrayBuffer, vbo, data, floatCount * sizeof(float32))
  r.gl.drawArrays(GlTriangles, 0, GlSizei(floatCount div floatsPerVert))

proc flushBuf*(r: GlRenderer; prog, vao, vbo: GlUint; uVp: GlInt;
               verts: var seq[float32]; floatsPerVert: int) =
  if verts.len == 0: return
  r.flushVerts(prog, vao, vbo, uVp, addr verts[0], verts.len, floatsPerVert)
  verts.setLen(0)

func hash(k: EmojiTexKey): Hash =
  var h: Hash = 0
  h = h !& hash(k.faceIdx)
  h = h !& hash(k.glyphId)
  h = h !& hash(k.w)
  h = h !& hash(k.h)
  result = !$h

proc emojiTextureFor*(r: GlRenderer; key: EmojiTexKey; g: GlyphEntry): GlImageTex =
  ## Creates or returns a cached color-glyph texture with bounded eviction.
  if key in r.emojiTex: return r.emojiTex.getOrDefault(key)
  if g.colorPixels.len < int(g.bmpW * g.bmpH * 4) or g.bmpW <= 0'i32 or g.bmpH <= 0'i32:
    return GlImageTex()
  if r.emojiOrder.len >= 256:
    let oldKey = r.emojiOrder[0]
    r.emojiOrder.delete(0)
    if oldKey in r.emojiTex:
      var tid = r.emojiTex.getOrDefault(oldKey).texId
      r.gl.deleteTextures(1, addr tid)
      r.emojiTex.del(oldKey)
  var tid: GlUint = 0'u32
  if r.gl.genTextures == nil or r.gl.bindTexture == nil or r.gl.texImage2D == nil:
    return GlImageTex()
  r.gl.genTextures(1, addr tid)
  r.gl.bindTexture(GlTexture2D, tid)
  if r.gl.pixelStorei != nil: r.gl.pixelStorei(GlUnpackAlignment, 1)
  if r.gl.texParameteri != nil:
    for (param, value) in [(GlTextureMinFilter, GlLinearMipmapLinear), (GlTextureMagFilter, GlLinear),
                           (GlTextureWrapS, GlClampToEdge), (GlTextureWrapT, GlClampToEdge)]:
      r.gl.texParameteri(GlTexture2D, param, value)
  let internalFmt: GlInt = if r.linearOn: GlSrgb8Alpha8 else: GlRgba8
  r.gl.texImage2D(GlTexture2D, 0, internalFmt, GlInt(g.bmpW), GlInt(g.bmpH), 0, GlRgba,
                  GlUnsignedByte, unsafeAddr g.colorPixels[0])
  if r.gl.generateMipmap != nil: r.gl.generateMipmap(GlTexture2D)
  let tex = GlImageTex(texId: tid, w: g.bmpW, h: g.bmpH, srgb: r.linearOn)
  r.emojiTex[key] = tex
  r.emojiOrder.add(key)
  result = tex

proc flushText*(r: GlRenderer) =
  if r.textVerts.len == 0: return
  r.gl.useProgram(r.textProg); r.gl.uniform1i(r.uTextAtlas, 0)
  ## Phase 4: fontconfig/env display gamma scales the coverage exponent.
  let gammaLoc = if r.lcdDual: r.uTextLcdGamma else: r.uTextGamma
  let gammaVal = if r.font != nil: r.font.textGamma else: 1.0'f32
  if gammaLoc >= 0'i32 and r.gl.uniform1f != nil:
    r.gl.uniform1f(gammaLoc, gammaVal)
  r.gl.activeTexture(GlTexture0); r.gl.bindTexture(GlTexture2D, r.atlasTex)
  if r.lcdDual:
    ## Dual-source LCD blending for this draw only (restored right after).
    r.gl.blendFunc(GlSrc1ColorExt, GlOneMinusSrc1ColorExt)
    r.flushVerts(r.textProg, r.textVao, r.textVbo, r.uTextVp, addr r.textVerts[0], r.textVerts.len, TextFloats)
    r.textVerts.setLen(0)
    r.gl.blendFunc(GlSrcAlpha, GlOneMinusSrcAlpha)
  else:
    r.flushVerts(r.textProg, r.textVao, r.textVbo, r.uTextVp, addr r.textVerts[0], r.textVerts.len, TextFloats)
    r.textVerts.setLen(0)

proc flushShadow*(r: GlRenderer) =
  if r.shadowVerts.len > 0:
    r.flushVerts(r.shadowProg, r.shadowVao, r.shadowVbo, r.uShadowVp, addr r.shadowVerts[0], r.shadowVerts.len, ShadowFloats)
    r.shadowVerts.setLen(0)

proc flushRect*(r: GlRenderer) =
  if r.rectVerts.len > 0:
    r.flushVerts(r.rectProg, r.rectVao, r.rectVbo, r.uRectVp, addr r.rectVerts[0], r.rectVerts.len, RectFloats)
    r.rectVerts.setLen(0)

proc flushPath*(r: GlRenderer) =
  if r.pathVerts.len > 0:
    r.flushVerts(r.pathProg, r.pathVao, r.pathVbo, r.uPathVp, addr r.pathVerts[0], r.pathVerts.len, PathFloats)
    r.pathVerts.setLen(0)

proc flushAll*(r: GlRenderer) =
  r.flushShadow()
  r.flushRect()
  r.flushPath()
  r.flushText()

proc applyScissor*(r: GlRenderer; rect: Rect) =
  r.gl.enable(GlScissorTest)
  r.gl.scissor(GlInt(floor(rect.x * r.dpiScale)),
               GlInt(floor((r.logicalH - (rect.y + rect.h)) * r.dpiScaleY)),
               GlSizei(max(0.0'f32, ceil(rect.w * r.dpiScale))),
               GlSizei(max(0.0'f32, ceil(rect.h * r.dpiScaleY))))

proc snappedEdges*(r: GlRenderer; rect: Rect): tuple[sx, sy, sw, sh: float32] =
  ## AUDIT §7: edge-based snapping (x0=round(x), x1=round(x+w)): no 1px seams.
  let x0 = round(rect.x * r.dpiScale); let x1 = max(x0 + 1.0'f32, round((rect.x + rect.w) * r.dpiScale))
  let y0 = round(rect.y * r.dpiScaleY); let y1 = max(y0 + 1.0'f32, round((rect.y + rect.h) * r.dpiScaleY))
  result = (x0 / r.dpiScale, y0 / r.dpiScaleY, (x1 - x0) / r.dpiScale, (y1 - y0) / r.dpiScaleY)
