## Minimal OpenGL 3.3 Core dynamic symbol loader and GLSL 330 shader sources.
## Layer 3 (backends): zero imports of src/core/ or OS dev headers required.

import std/[assertions, strutils]

type
  GlEnum* = uint32
  GlInt* = int32
  GlSizei* = int32
  GlUint* = uint32
  GlFloat* = float32
  GlBool* = uint8
  GlBitfield* = uint32
  GlSizeiPtr* = int
  GlGetProc* = proc (name: cstring): pointer {.cdecl.}

const
  GlColorBufferBit* = 0x00004000'u32
  GlDepthBufferBit* = 0x00000100'u32
  GlTriangles* = 0x0004'u32
  GlBlend* = 0x0BE2'u32
  GlDepthTest* = 0x0B71'u32
  GlScissorTest* = 0x0C11'u32
  GlFrontAndBack* = 0x0408'u32
  GlLineMode* = 0x1B01'u32
  GlFillMode* = 0x1B02'u32
  GlSrcAlpha* = 0x0302'u32
  GlOneMinusSrcAlpha* = 0x0303'u32
  GlSrc1ColorExt* = 0x88F9'u32 ## GL_EXT_blend_func_extended dual-source factors
  GlOneMinusSrc1ColorExt* = 0x88FA'u32
  GlExtensions* = 0x1F03'u32
  GlOne* = 0x0001'u32
  GlNone* = 0x0000'u32
  GlDstColor* = 0x0306'u32
  GlZero* = 0x0000'u32
  GlTexture2D* = 0x0DE1'u32
  GlTexture0* = 0x84C0'u32
  GlTextureMagFilter* = 0x2800'u32
  GlTextureMinFilter* = 0x2801'u32
  GlTextureWrapS* = 0x2802'u32
  GlTextureWrapT* = 0x2803'u32
  GlNearest* = 0x2600'i32
  GlLinear* = 0x2601'i32
  GlLinearMipmapLinear* = 0x2703'i32
  GlFramebuffer* = 0x8D40'u32
  GlReadFramebuffer* = 0x8CA8'u32
  GlDrawFramebuffer* = 0x8CA9'u32
  GlRenderbuffer* = 0x8D41'u32
  GlColorAttachment0* = 0x8CE0'u32
  GlDepthAttachment* = 0x8D00'u32
  GlFramebufferComplete* = 0x8CD5'u32
  GlDepthComponent* = 0x1902'u32
  GlDepthComponent24* = 0x81A6'i32
  GlTexture1* = 0x84C1'u32
  GlClampToEdge* = 0x812F'i32
  GlUnpackAlignment* = 0x0CF5'u32
  GlRed* = 0x1903'u32
  GlRgba* = 0x1908'u32
  GlR8* = 0x8229'i32
  GlRgba8* = 0x8058'i32
  GlSrgb8Alpha8* = 0x8C43'i32 ## GL_SRGB8_ALPHA8 (Phase 3 linear-light)
  GlFramebufferSrgb* = 0x8DB9'u32 ## GL_FRAMEBUFFER_SRGB enable cap
  GlNumExtensions* = 0x821D'u32 ## GL_NUM_EXTENSIONS (glGetStringi path)
  GlUnsignedByte* = 0x1401'u32
  GlUnsignedInt* = 0x1405'u32
  GlFloatType* = 0x1406'u32
  GlArrayBuffer* = 0x8892'u32
  GlElementArrayBuffer* = 0x8893'u32
  GlDynamicDraw* = 0x88E8'u32
  GlFragmentShader* = 0x8B30'u32
  GlVertexShader* = 0x8B31'u32
  GlCompileStatus* = 0x8B81'u32
  GlLinkStatus* = 0x8B82'u32
  GlFalse* = 0'u8

type
  GlProcs* = object
    viewport*: nil proc (x, y: GlInt; w, h: GlSizei) {.cdecl, gcsafe, raises: [].}
    scissor*: nil proc (x, y: GlInt; w, h: GlSizei) {.cdecl, gcsafe, raises: [].}
    enable*: nil proc (cap: GlEnum) {.cdecl, gcsafe, raises: [].}
    disable*: nil proc (cap: GlEnum) {.cdecl, gcsafe, raises: [].}
    blendFunc*: nil proc (sfactor, dfactor: GlEnum) {.cdecl, gcsafe, raises: [].}
    getString*: nil proc (name: GlEnum): cstring {.cdecl, gcsafe, raises: [].}
    getStringi*: nil proc (name: GlEnum; index: GlUint): cstring {.cdecl, gcsafe, raises: [].}
    getIntegerv*: nil proc (pname: GlEnum; params: ptr GlInt) {.cdecl, gcsafe, raises: [].}
    readPixels*: nil proc (x, y: GlInt; w, h: GlSizei; format, kind: GlEnum;
                       pixels: pointer) {.cdecl, gcsafe, raises: [].}
    clearColor*: nil proc (r, g, b, a: GlFloat) {.cdecl, gcsafe, raises: [].}
    clear*: nil proc (mask: GlBitfield) {.cdecl, gcsafe, raises: [].}
    pixelStorei*: nil proc (pname: GlEnum; param: GlInt) {.cdecl, gcsafe, raises: [].}
    genTextures*: nil proc (n: GlSizei; textures: ptr GlUint) {.cdecl, gcsafe, raises: [].}
    deleteTextures*: nil proc (n: GlSizei; textures: ptr GlUint) {.cdecl, gcsafe, raises: [].}
    activeTexture*: nil proc (texture: GlEnum) {.cdecl, gcsafe, raises: [].}
    bindTexture*: nil proc (target: GlEnum; texture: GlUint) {.cdecl, gcsafe, raises: [].}
    texImage2D*: nil proc (target: GlEnum; level, internalFormat: GlInt;
                       w, h: GlSizei; border: GlInt; format, kind: GlEnum;
                       pixels: pointer) {.cdecl, gcsafe, raises: [].}
    texSubImage2D*: nil proc (target: GlEnum; level, xoff, yoff: GlInt;
                          w, h: GlSizei; format, kind: GlEnum;
                          pixels: pointer) {.cdecl, gcsafe, raises: [].}
    texParameteri*: nil proc (target, pname: GlEnum; param: GlInt) {.cdecl, gcsafe, raises: [].}
    generateMipmap*: nil proc (target: GlEnum) {.cdecl, gcsafe, raises: [].}
    createShader*: nil proc (kind: GlEnum): GlUint {.cdecl, gcsafe, raises: [].}
    deleteShader*: nil proc (shader: GlUint) {.cdecl, gcsafe, raises: [].}
    shaderSource*: nil proc (shader: GlUint; count: GlSizei;
                         strings: ptr cstring; lengths: ptr GlInt) {.cdecl, gcsafe, raises: [].}
    compileShader*: nil proc (shader: GlUint) {.cdecl, gcsafe, raises: [].}
    getShaderiv*: nil proc (shader: GlUint; pname: GlEnum; params: ptr GlInt) {.cdecl, gcsafe, raises: [].}
    getShaderInfoLog*: nil proc (shader: GlUint; maxLen: GlSizei;
                             length: ptr GlSizei; log: cstring) {.cdecl, gcsafe, raises: [].}
    createProgram*: nil proc (): GlUint {.cdecl, gcsafe, raises: [].}
    deleteProgram*: nil proc (prog: GlUint) {.cdecl, gcsafe, raises: [].}
    attachShader*: nil proc (prog, shader: GlUint) {.cdecl, gcsafe, raises: [].}
    linkProgram*: nil proc (prog: GlUint) {.cdecl, gcsafe, raises: [].}
    getProgramiv*: nil proc (prog: GlUint; pname: GlEnum; params: ptr GlInt) {.cdecl, gcsafe, raises: [].}
    getProgramInfoLog*: nil proc (prog: GlUint; maxLen: GlSizei;
                              length: ptr GlSizei; log: cstring) {.cdecl, gcsafe, raises: [].}
    useProgram*: nil proc (prog: GlUint) {.cdecl, gcsafe, raises: [].}
    getUniformLocation*: nil proc (prog: GlUint; name: cstring): GlInt {.cdecl, gcsafe, raises: [].}
    uniform1f*: nil proc (loc: GlInt; v0: GlFloat) {.cdecl, gcsafe, raises: [].}
    uniform2f*: nil proc (loc: GlInt; v0, v1: GlFloat) {.cdecl, gcsafe, raises: [].}
    uniform3f*: nil proc (loc: GlInt; v0, v1, v2: GlFloat) {.cdecl, gcsafe, raises: [].}
    uniform4f*: nil proc (loc: GlInt; v0, v1, v2, v3: GlFloat) {.cdecl, gcsafe, raises: [].}
    uniform1i*: nil proc (loc: GlInt; v0: GlInt) {.cdecl, gcsafe, raises: [].}
    uniform1fv*: nil proc (loc: GlInt; count: GlSizei; value: ptr GlFloat) {.cdecl, gcsafe, raises: [].}
    uniform4fv*: nil proc (loc: GlInt; count: GlSizei; value: ptr GlFloat) {.cdecl, gcsafe, raises: [].}
    uniformMatrix4fv*: nil proc (loc: GlInt; count: GlSizei; transpose: GlBool; value: ptr GlFloat) {.cdecl, gcsafe, raises: [].}
    polygonMode*: nil proc (face, mode: GlEnum) {.cdecl, gcsafe, raises: [].}
    genVertexArrays*: nil proc (n: GlSizei; arrays: ptr GlUint) {.cdecl, gcsafe, raises: [].}
    deleteVertexArrays*: nil proc (n: GlSizei; arrays: ptr GlUint) {.cdecl, gcsafe, raises: [].}
    bindVertexArray*: nil proc (arr: GlUint) {.cdecl, gcsafe, raises: [].}
    genBuffers*: nil proc (n: GlSizei; buffers: ptr GlUint) {.cdecl, gcsafe, raises: [].}
    deleteBuffers*: nil proc (n: GlSizei; buffers: ptr GlUint) {.cdecl, gcsafe, raises: [].}
    bindBuffer*: nil proc (target: GlEnum; buffer: GlUint) {.cdecl, gcsafe, raises: [].}
    bufferData*: nil proc (target: GlEnum; size: GlSizeiPtr;
                       data: pointer; usage: GlEnum) {.cdecl, gcsafe, raises: [].}
    bufferSubData*: nil proc (target: GlEnum; offset: GlSizeiPtr;
                          size: GlSizeiPtr; data: pointer) {.cdecl, gcsafe, raises: [].}
    enableVertexAttribArray*: nil proc (index: GlUint) {.cdecl, gcsafe, raises: [].}
    vertexAttribPointer*: nil proc (index: GlUint; size: GlInt; kind: GlEnum;
                                normalized: GlBool; stride: GlSizei;
                                offset: pointer) {.cdecl, gcsafe, raises: [].}
    drawArrays*: nil proc (mode: GlEnum; first: GlInt; count: GlSizei) {.cdecl, gcsafe, raises: [].}
    drawElements*: nil proc (mode: GlEnum; count: GlSizei; kind: GlEnum; indices: pointer) {.cdecl, gcsafe, raises: [].}
    genFramebuffers*: nil proc (n: GlSizei; framebuffers: ptr GlUint) {.cdecl, gcsafe, raises: [].}
    deleteFramebuffers*: nil proc (n: GlSizei; framebuffers: ptr GlUint) {.cdecl, gcsafe, raises: [].}
    bindFramebuffer*: nil proc (target: GlEnum; framebuffer: GlUint) {.cdecl, gcsafe, raises: [].}
    framebufferTexture2D*: nil proc (target, attachment: GlEnum; textarget: GlEnum; texture: GlUint; level: GlInt) {.cdecl, gcsafe, raises: [].}
    genRenderbuffers*: nil proc (n: GlSizei; renderbuffers: ptr GlUint) {.cdecl, gcsafe, raises: [].}
    deleteRenderbuffers*: nil proc (n: GlSizei; renderbuffers: ptr GlUint) {.cdecl, gcsafe, raises: [].}
    bindRenderbuffer*: nil proc (target: GlEnum; renderbuffer: GlUint) {.cdecl, gcsafe, raises: [].}
    renderbufferStorageMultisample*: nil proc (target: GlEnum; samples: GlSizei; internalformat: GlInt; w, h: GlSizei) {.cdecl, gcsafe, raises: [].}
    framebufferRenderbuffer*: nil proc (target, attachment, rbtarget: GlEnum; renderbuffer: GlUint) {.cdecl, gcsafe, raises: [].}
    checkFramebufferStatus*: nil proc (target: GlEnum): GlEnum {.cdecl, gcsafe, raises: [].}
    blitFramebuffer*: nil proc (srcX0, srcY0, srcX1, srcY1, dstX0, dstY0, dstX1, dstY1: GlInt; mask: GlBitfield; filter: GlEnum) {.cdecl, gcsafe, raises: [].}
    drawBuffer*: nil proc (buf: GlEnum) {.cdecl, gcsafe, raises: [].}
    readBuffer*: nil proc (buf: GlEnum) {.cdecl, gcsafe, raises: [].}
    getError*: nil proc (): GlEnum {.cdecl, gcsafe, raises: [].}

proc loadSym[T](getProc: GlGetProc; symName: cstring; dst: var T) =
  let raw = getProc(symName)
  if raw == nil:
    raiseAssert("Missing OpenGL 3.3 Core symbol")
  # C GetProcAddress returns void* by ABI contract; cast converts to exact cdecl signature.
  dst = cast[T](raw)

proc loadGlProcs*(getProc: GlGetProc): GlProcs =
  ## Loads every OpenGL 3.3 Core symbol needed by render_gl.nim.
  if getProc == nil:
    raiseAssert("GlGetProc loader callback must not be nil.")
  result = default(GlProcs)
  loadSym(getProc, "glViewport", result.viewport)
  loadSym(getProc, "glScissor", result.scissor)
  loadSym(getProc, "glEnable", result.enable)
  loadSym(getProc, "glDisable", result.disable)
  loadSym(getProc, "glBlendFunc", result.blendFunc)
  loadSym(getProc, "glGetString", result.getString)
  loadSym(getProc, "glGetStringi", result.getStringi)
  loadSym(getProc, "glGetIntegerv", result.getIntegerv)
  loadSym(getProc, "glReadPixels", result.readPixels)
  loadSym(getProc, "glClearColor", result.clearColor)
  loadSym(getProc, "glClear", result.clear)
  loadSym(getProc, "glPixelStorei", result.pixelStorei)
  loadSym(getProc, "glGenTextures", result.genTextures)
  loadSym(getProc, "glDeleteTextures", result.deleteTextures)
  loadSym(getProc, "glActiveTexture", result.activeTexture)
  loadSym(getProc, "glBindTexture", result.bindTexture)
  loadSym(getProc, "glTexImage2D", result.texImage2D)
  loadSym(getProc, "glTexSubImage2D", result.texSubImage2D)
  loadSym(getProc, "glTexParameteri", result.texParameteri)
  loadSym(getProc, "glGenerateMipmap", result.generateMipmap)
  loadSym(getProc, "glCreateShader", result.createShader)
  loadSym(getProc, "glDeleteShader", result.deleteShader)
  loadSym(getProc, "glShaderSource", result.shaderSource)
  loadSym(getProc, "glCompileShader", result.compileShader)
  loadSym(getProc, "glGetShaderiv", result.getShaderiv)
  loadSym(getProc, "glGetShaderInfoLog", result.getShaderInfoLog)
  loadSym(getProc, "glCreateProgram", result.createProgram)
  loadSym(getProc, "glDeleteProgram", result.deleteProgram)
  loadSym(getProc, "glAttachShader", result.attachShader)
  loadSym(getProc, "glLinkProgram", result.linkProgram)
  loadSym(getProc, "glGetProgramiv", result.getProgramiv)
  loadSym(getProc, "glGetProgramInfoLog", result.getProgramInfoLog)
  loadSym(getProc, "glUseProgram", result.useProgram)
  loadSym(getProc, "glGetUniformLocation", result.getUniformLocation)
  loadSym(getProc, "glUniform1f", result.uniform1f)
  loadSym(getProc, "glUniform2f", result.uniform2f)
  loadSym(getProc, "glUniform3f", result.uniform3f)
  loadSym(getProc, "glUniform4f", result.uniform4f)
  loadSym(getProc, "glUniform1i", result.uniform1i)
  loadSym(getProc, "glUniform1fv", result.uniform1fv)
  loadSym(getProc, "glUniform4fv", result.uniform4fv)
  loadSym(getProc, "glUniformMatrix4fv", result.uniformMatrix4fv)
  loadSym(getProc, "glPolygonMode", result.polygonMode)
  loadSym(getProc, "glGenVertexArrays", result.genVertexArrays)
  loadSym(getProc, "glDeleteVertexArrays", result.deleteVertexArrays)
  loadSym(getProc, "glBindVertexArray", result.bindVertexArray)
  loadSym(getProc, "glGenBuffers", result.genBuffers)
  loadSym(getProc, "glDeleteBuffers", result.deleteBuffers)
  loadSym(getProc, "glBindBuffer", result.bindBuffer)
  loadSym(getProc, "glBufferData", result.bufferData)
  loadSym(getProc, "glBufferSubData", result.bufferSubData)
  loadSym(getProc, "glEnableVertexAttribArray", result.enableVertexAttribArray)
  loadSym(getProc, "glVertexAttribPointer", result.vertexAttribPointer)
  loadSym(getProc, "glDrawArrays", result.drawArrays)
  loadSym(getProc, "glDrawElements", result.drawElements)
  loadSym(getProc, "glGenFramebuffers", result.genFramebuffers)
  loadSym(getProc, "glDeleteFramebuffers", result.deleteFramebuffers)
  loadSym(getProc, "glBindFramebuffer", result.bindFramebuffer)
  loadSym(getProc, "glFramebufferTexture2D", result.framebufferTexture2D)
  loadSym(getProc, "glGenRenderbuffers", result.genRenderbuffers)
  loadSym(getProc, "glDeleteRenderbuffers", result.deleteRenderbuffers)
  loadSym(getProc, "glBindRenderbuffer", result.bindRenderbuffer)
  loadSym(getProc, "glRenderbufferStorageMultisample", result.renderbufferStorageMultisample)
  loadSym(getProc, "glFramebufferRenderbuffer", result.framebufferRenderbuffer)
  loadSym(getProc, "glCheckFramebufferStatus", result.checkFramebufferStatus)
  loadSym(getProc, "glBlitFramebuffer", result.blitFramebuffer)
  loadSym(getProc, "glDrawBuffer", result.drawBuffer)
  loadSym(getProc, "glReadBuffer", result.readBuffer)
  loadSym(getProc, "glGetError", result.getError)

proc compileGlShader*(gl: GlProcs; kind: GlEnum; src: string): GlUint =
  let s = gl.createShader(kind)
  var srcCopy = src
  var cSrc = srcCopy.toCString
  var lenVal = GlInt(src.len)
  gl.shaderSource(s, 1, addr cSrc, addr lenVal)
  gl.compileShader(s)
  var status: GlInt = 0
  gl.getShaderiv(s, GlCompileStatus, addr status)
  if status == 0:
    var buf = newString(1024); var logLen: GlSizei = 0
    var bufC = buf.toCString
    gl.getShaderInfoLog(s, 1024, addr logLen, bufC)
    gl.deleteShader(s)
    raiseAssert("GLSL compile error")
  s

proc deletePrograms*(gl: GlProcs; progs: openArray[GlUint]) {.sideEffect.} =
  ## Cleanup helper for partially-linked renderer constructors (audit fix).
  for progId in progs:
    if progId != 0'u32: gl.deleteProgram(progId)

proc linkGlProgram*(gl: GlProcs; vsSrc, fsSrc: string): GlUint =
  let vs = compileGlShader(gl, GlVertexShader, vsSrc)
  let fs = compileGlShader(gl, GlFragmentShader, fsSrc)
  let prog = gl.createProgram()
  gl.attachShader(prog, vs); gl.attachShader(prog, fs); gl.linkProgram(prog)
  gl.deleteShader(vs); gl.deleteShader(fs)
  var status: GlInt = 0
  gl.getProgramiv(prog, GlLinkStatus, addr status)
  if status == 0:
    var buf = newString(1024); var logLen: GlSizei = 0
    var bufC = buf.toCString
    gl.getProgramInfoLog(prog, 1024, addr logLen, bufC)
    gl.deleteProgram(prog)
    raiseAssert("GLSL link error")
  prog

proc linkPrograms*(gl: GlProcs; specs: openArray[tuple[vs, fs: string]]): seq[GlUint] {.sideEffect.} =
  ## Links a batch of shader programs.
  result = @[]
  for spec in specs:
    result.add(linkGlProgram(gl, spec.vs, spec.fs))

var defaultFramebufferSrgbCapable* = false
## Phase 3: set by platform backends (Wayland EGL / X11 GLX / SDL) when the
## chosen default-framebuffer config is sRGB-capable. The GL renderer reads
## it once at init to enable linear-light blending + GL_FRAMEBUFFER_SRGB.
## Platforms that cannot request an sRGB default FB (Win32/Cocoa today)
## leave it false and keep the legacy encoded-space pipeline.

proc hasGlExtension*(gl: GlProcs; name: string): bool {.gcsafe, raises: [].} =
  ## Extension query that works in GL 3.3 Core contexts, where the legacy
  ## glGetString(GL_EXTENSIONS) returns NULL (Phase 1 LCD used it and would
  ## have wrongly disabled dual-source blending on core profiles).
  if gl.getStringi != nil and gl.getIntegerv != nil:
    var count: GlInt = 0
    gl.getIntegerv(GlNumExtensions, addr count)
    for i in 0 ..< int(count):
      let ext = gl.getStringi(GlExtensions, GlUint(i))
      if ext != nil and $ext == name:
        return true
    return false
  if gl.getString != nil:
    let all = gl.getString(GlExtensions)
    if all == nil: return false
    for tok in ($all).splitWhitespace():
      if tok == name: return true
  result = false

