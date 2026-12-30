## Minimal glTF 2.0 static mesh loader: first mesh/primitive, POSITION/
## NORMAL/TEXCOORD_0/indices, embedded base64 buffers and GLB containers.
## Layer 2 (core): imports contracts/* and pure std ONLY; zero OS/GPU/FFI.

import std/[assertions, base64, json, math, strutils]
import contracts/[geometry, scene_types]
import ./mesh3d_forms

type
  GltfDoc = object
    j: JsonNode
    buffers: seq[string]

proc jField(n: JsonNode; key: string): JsonNode {.raises.} =
  var t = parseJson("null")
  result = t.root
  if kind(n) != JObject: return
  for (k, v) in pairs(n):
    if k == key:
      result = v
      return

proc jHas(n: JsonNode; key: string): bool {.raises.} =
  kind(jField(n, key)) != JNull

proc jGet(n: JsonNode; idx: int): JsonNode {.raises.} =
  var t = parseJson("null")
  result = t.root
  if kind(n) != JArray: return
  var i = 0
  for el in items(n):
    if i == idx:
      result = el
      return
    inc i

proc jLen(n: JsonNode): int {.raises.} =
  result = 0
  if kind(n) != JArray and kind(n) != JObject: return
  for _ in items(n): inc result

proc jStr(n: JsonNode; def = ""): string {.raises.} =
  if kind(n) == JString: return getStr(n)
  def

proc jInt(n: JsonNode; def = 0): int {.raises.} =
  if kind(n) == JInt: return getInt(n)
  if kind(n) == JFloat: return int(getFloat(n))
  def

proc jFloat(n: JsonNode; def = 0.0): float {.raises.} =
  if kind(n) == JFloat: return getFloat(n)
  if kind(n) == JInt: return float(getInt(n))
  def

proc jFloat32(n: JsonNode; def = 0.0'f32): float32 {.raises.} =
  float32(jFloat(n, float(def)))

template gltfFail(msg: string) =
  raiseAssert("gltf: " & msg)

proc u16le(buf: string; off: int): uint16 {.inline.} =
  uint16(buf[off].uint8) or (uint16(buf[off + 1].uint8) shl 8)

proc u32le(buf: string; off: int): uint32 {.inline.} =
  uint32(buf[off].uint8) or (uint32(buf[off + 1].uint8) shl 8) or
    (uint32(buf[off + 2].uint8) shl 16) or (uint32(buf[off + 3].uint8) shl 24)

proc f32le(buf: string; off: int): float32 {.inline.} =
  let bits = u32le(buf, off)
  cast[float32](bits)

proc jsonAndBin(data: string): tuple[js: string, bin: string] {.raises.} =
  ## Splits a GLB container into its JSON chunk and optional BIN chunk.
  result = ("", "")
  var jsOut = ""
  var binOut = ""
  if data.len < 20 or data[0 .. 3] != "glTF":
    gltfFail("not a GLB container")
  var off = 12
  while off + 8 <= data.len:
    let chunkLen = int(u32le(data, off))
    let chunkType = u32le(data, off + 4)
    let start = off + 8
    if start + chunkLen > data.len:
      gltfFail("truncated GLB chunk")
    if chunkType == 0x4E4F534A'u32 and jsOut.len == 0: ## 'JSON'
      jsOut = data[start ..< start + chunkLen]
    elif chunkType == 0x004E4942'u32: ## 'BIN\0'
      binOut = data[start ..< start + chunkLen]
    off = start + chunkLen
  if jsOut.len == 0:
    gltfFail("GLB missing JSON chunk")
  result.js = jsOut
  result.bin = binOut

proc decodeDataUri(uri: string): string {.raises.} =
  ## Only embedded `data:...;base64,` buffers are supported (self-contained).
  result = ""
  let comma = uri.find(',')
  if not uri.startsWith("data:") or comma < 0 or "base64" notin uri[0 ..< comma]:
    gltfFail("unsupported buffer uri (only base64 data: URIs)")
  try:
    result = decode(uri[comma + 1 .. ^1])
  except ErrorCode:
    result = ""
    gltfFail("invalid base64 buffer")

proc componentSize(ct: int): int {.raises.} =
  result = 0
  case ct
  of 5120, 5121: 1
  of 5122, 5123: 2
  of 5125, 5126: 4
  else:
    gltfFail("unsupported componentType " & $ct)
    0

proc componentValue(buf: string; off, ct: int): float32 =
  case ct
  of 5126: f32le(buf, off)
  of 5125: float32(u32le(buf, off))
  of 5123: float32(u16le(buf, off))
  of 5122: float32(cast[int16](u16le(buf, off)))
  of 5121: float32(buf[off].uint8)
  of 5120: float32(cast[int8](buf[off].uint8))
  else: 0.0'f32

proc typeComps(t: string): int {.raises.} =
  result = 0
  case t
  of "SCALAR": 1
  of "VEC2": 2
  of "VEC3": 3
  of "VEC4": 4
  else:
    gltfFail("unsupported accessor type " & t)
    0

proc readAccessor(doc: GltfDoc; idx: int; vals: var seq[float32]; comps: var int) {.raises.} =
  ## Flattens one accessor to floats (honouring byteStride).
  let accessors = jField(doc.j, "accessors")
  if idx < 0 or idx >= jLen(accessors):
    gltfFail("accessor index out of range")
  let acc = jGet(accessors, idx)
  let ct = jInt(jField(acc, "componentType"))
  comps = typeComps(jStr(jField(acc, "type")))
  let count = jInt(jField(acc, "count"))
  if not jHas(acc, "bufferView"):
    vals.setLen(count * comps) ## sparse/zero accessor
    return
  let bv = jGet(jField(doc.j, "bufferViews"), jInt(jField(acc, "bufferView")))
  let bufIdx = jInt(jField(bv, "buffer"))
  if bufIdx < 0 or bufIdx >= doc.buffers.len:
    gltfFail("buffer index out of range")
  let buf = doc.buffers[bufIdx]
  let base = (if jHas(bv, "byteOffset"): jInt(jField(bv, "byteOffset")) else: 0) + (if jHas(acc, "byteOffset"): jInt(jField(acc, "byteOffset")) else: 0)
  let cs = componentSize(ct)
  let elemSize = comps * cs
  let stride = (if jHas(bv, "byteStride"): jInt(jField(bv, "byteStride")) else: 0)
  let effStride = if stride > 0: stride else: elemSize
  if count > 0 and base + (count - 1) * effStride + elemSize > buf.len:
    gltfFail("accessor exceeds buffer")
  vals.setLen(count * comps)
  for i in 0 ..< count:
    let off = base + i * effStride
    for c in 0 ..< comps:
      vals[i * comps + c] = componentValue(buf, off + c * cs, ct)

proc computeSmoothNormals(verts: var seq[Vertex3D]; indices: openArray[uint32]) =
  ## Area-weighted vertex normals for primitives without a NORMAL accessor.
  for v in verts.mitems:
    v.nx = 0.0'f32; v.ny = 0.0'f32; v.nz = 0.0'f32
  var i = 0
  while i + 2 < indices.len:
    let a = int(indices[i]); let b = int(indices[i + 1]); let c = int(indices[i + 2])
    i += 3
    if a >= verts.len or b >= verts.len or c >= verts.len: continue
    let e1x = verts[b].px - verts[a].px; let e1y = verts[b].py - verts[a].py; let e1z = verts[b].pz - verts[a].pz
    let e2x = verts[c].px - verts[a].px; let e2y = verts[c].py - verts[a].py; let e2z = verts[c].pz - verts[a].pz
    let nx = e1y * e2z - e1z * e2y
    let ny = e1z * e2x - e1x * e2z
    let nz = e1x * e2y - e1y * e2x
    for vi in [a, b, c]:
      verts[vi].nx += nx; verts[vi].ny += ny; verts[vi].nz += nz
  for v in verts.mitems:
    let l = sqrt(v.nx * v.nx + v.ny * v.ny + v.nz * v.nz)
    if l > 1.0e-8'f32:
      v.nx /= l; v.ny /= l; v.nz /= l

proc parseGltfDoc(data: string): GltfDoc {.raises.} =
  ## Parses a `.gltf` JSON document or `.glb` container and resolves buffers.
  if data.len == 0:
    gltfFail("empty glTF data")
  var js = data
  var binChunk = ""
  if data.len >= 4 and data[0 .. 3] == "glTF":
    let split = jsonAndBin(data)
    js = split.js
    binChunk = split.bin
  var docJ = parseJson(js)
  let root = docJ.root
  var buffers: seq[string] = @[]
  if jHas(root, "buffers"):
    for b in items(jField(root, "buffers")):
      if jHas(b, "uri"):
        buffers.add(decodeDataUri(jStr(jField(b, "uri"))))
      else:
        buffers.add(binChunk) ## GLB binary chunk
  GltfDoc(j: root, buffers: buffers)

proc primitiveMesh(doc: GltfDoc; prim: JsonNode): BuiltMeshData {.raises.} =
  ## Converts one triangle-list primitive into vertices + indices.
  if jInt(jField(prim, "mode"), 4) != 4:
    gltfFail("only triangle-list primitives are supported")
  let attrs = jField(prim, "attributes")
  if kind(attrs) == JNull or not jHas(attrs, "POSITION"):
    gltfFail("primitive has no POSITION attribute")
  var pos: seq[float32] = @[]
  var comps = 0
  readAccessor(doc, jInt(jField(attrs, "POSITION")), pos, comps)
  if comps != 3: gltfFail("POSITION must be VEC3")
  var nrm: seq[float32] = @[]
  if jHas(attrs, "NORMAL"):
    var nc = 0
    readAccessor(doc, jInt(jField(attrs, "NORMAL")), nrm, nc)
    if nc != 3: nrm = @[]
  var uv: seq[float32] = @[]
  if jHas(attrs, "TEXCOORD_0"):
    var uc = 0
    readAccessor(doc, jInt(jField(attrs, "TEXCOORD_0")), uv, uc)
    if uc != 2: uv = @[]
  var idxF: seq[float32] = @[]
  if jHas(prim, "indices"):
    var ic = 0
    readAccessor(doc, jInt(jField(prim, "indices")), idxF, ic)
  let vCount = pos.len div 3
  result = BuiltMeshData(verts: @[], indices: @[])
  for i in 0 ..< vCount:
    result.verts.add(Vertex3D(
      px: pos[i * 3], py: pos[i * 3 + 1], pz: pos[i * 3 + 2],
      nx: (if nrm.len == vCount * 3: nrm[i * 3] else: 0.0'f32),
      ny: (if nrm.len == vCount * 3: nrm[i * 3 + 1] else: 0.0'f32),
      nz: (if nrm.len == vCount * 3: nrm[i * 3 + 2] else: 0.0'f32),
      u: (if uv.len == vCount * 2: uv[i * 2] else: 0.0'f32),
      v: (if uv.len == vCount * 2: uv[i * 2 + 1] else: 0.0'f32)))
  if idxF.len > 0:
    for v in idxF:
      if v >= 0.0'f32 and v < float32(vCount): result.indices.add(uint32(v))
  else:
    for i in 0 ..< vCount: result.indices.add(uint32(i))
  if nrm.len != vCount * 3:
    computeSmoothNormals(result.verts, result.indices)

proc loadGltfMesh*(data: string): BuiltMeshData {.raises.} =
  ## Loads the first triangle-list primitive of the first mesh. Accepts a
  ## `.gltf` JSON document or a `.glb` container, with embedded buffers.
  let doc = parseGltfDoc(data)
  if not jHas(doc.j, "meshes") or jLen(jField(doc.j, "meshes")) == 0:
    gltfFail("no meshes in glTF")
  let meshes = jField(doc.j, "meshes")
  let mesh0 = jGet(meshes, 0)
  let prim0 = jGet(jField(mesh0, "primitives"), 0)
  primitiveMesh(doc, prim0)

type GltfXform = object
  px, py, pz, rx, ry, rz, sx, sy, sz: float32

type GltfEuler = object
  rx, ry, rz: float32

func quatToEuler(x, y, z, w: float32): GltfEuler =
  ## Quaternion -> roll/pitch/yaw matching mat4Trs (Rz * Ry * Rx).
  result = GltfEuler(rx: 0.0'f32, ry: 0.0'f32, rz: 0.0'f32)
  let sp = clamp(2.0'f32 * (w * y - z * x), -1.0'f32, 1.0'f32)
  result.ry = arcsin(sp)
  if abs(sp) >= 0.9999'f32:
    result.rx = 2.0'f32 * arctan2(x, w)
    result.rz = 0.0'f32
  else:
    result.rx = arctan2(2.0'f32 * (w * x + y * z), 1.0'f32 - 2.0'f32 * (x * x + y * y))
    result.rz = arctan2(2.0'f32 * (w * z + x * y), 1.0'f32 - 2.0'f32 * (y * y + z * z))

proc nodeXform(node: JsonNode): GltfXform {.raises.} =
  var r = GltfXform(sx: 1.0'f32, sy: 1.0'f32, sz: 1.0'f32)
  ## Decomposes a node's TRS (or 4x4 column-major matrix) into the engine's
  ## translation / Euler rotation / scale fields.
  if jHas(node, "matrix"):
    let m = jField(node, "matrix")
    if jLen(m) >= 16:
      r.px = jFloat32(jGet(m, 12)); r.py = jFloat32(jGet(m, 13)); r.pz = jFloat32(jGet(m, 14))
      let cx0 = jFloat(jGet(m, 0)); let cx1 = jFloat(jGet(m, 1)); let cx2 = jFloat(jGet(m, 2))
      let cy0 = jFloat(jGet(m, 4)); let cy1 = jFloat(jGet(m, 5)); let cy2 = jFloat(jGet(m, 6))
      let cz0 = jFloat(jGet(m, 8)); let cz1 = jFloat(jGet(m, 9)); let cz2 = jFloat(jGet(m, 10))
      r.sx = sqrt(float32(cx0 * cx0 + cx1 * cx1 + cx2 * cx2))
      r.sy = sqrt(float32(cy0 * cy0 + cy1 * cy1 + cy2 * cy2))
      r.sz = sqrt(float32(cz0 * cz0 + cz1 * cz1 + cz2 * cz2))
      let invX = if r.sx > 1.0e-8'f32: 1.0'f32 / r.sx else: 0.0'f32
      let invY = if r.sy > 1.0e-8'f32: 1.0'f32 / r.sy else: 0.0'f32
      let invZ = if r.sz > 1.0e-8'f32: 1.0'f32 / r.sz else: 0.0'f32
      let r00 = float32(cx0) * invX; let r10 = float32(cx1) * invX; let r20 = float32(cx2) * invX
      let r01 = float32(cy0) * invY; let r11 = float32(cy1) * invY; let r21 = float32(cy2) * invY
      let r02 = float32(cz0) * invZ; let r12 = float32(cz1) * invZ; let r22 = float32(cz2) * invZ
      let tr = r00 + r11 + r22
      var qx: float32 = 0.0'f32
      var qy: float32 = 0.0'f32
      var qz: float32 = 0.0'f32
      var qw: float32 = 1.0'f32
      if tr > 0.0'f32:
        let sv = sqrt(tr + 1.0'f32) * 2.0'f32
        qw = 0.25'f32 * sv; qx = (r21 - r12) / sv; qy = (r02 - r20) / sv; qz = (r10 - r01) / sv
      elif r00 > r11 and r00 > r22:
        let sv = sqrt(1.0'f32 + r00 - r11 - r22) * 2.0'f32
        qw = (r21 - r12) / sv; qx = 0.25'f32 * sv; qy = (r01 + r10) / sv; qz = (r02 + r20) / sv
      elif r11 > r22:
        let sv = sqrt(1.0'f32 + r11 - r00 - r22) * 2.0'f32
        qw = (r02 - r20) / sv; qx = (r01 + r10) / sv; qy = 0.25'f32 * sv; qz = (r12 + r21) / sv
      else:
        let sv = sqrt(1.0'f32 + r22 - r00 - r11) * 2.0'f32
        qw = (r10 - r01) / sv; qx = (r02 + r20) / sv; qy = (r12 + r21) / sv; qz = 0.25'f32 * sv
      let e = quatToEuler(qx, qy, qz, qw)
      r.rx = e.rx; r.ry = e.ry; r.rz = e.rz
  else:
    if jHas(node, "translation"):
      let t = jField(node, "translation")
      r.px = jFloat32(jGet(t, 0)); r.py = jFloat32(jGet(t, 1)); r.pz = jFloat32(jGet(t, 2))
    if jHas(node, "scale"):
      let sc = jField(node, "scale")
      r.sx = jFloat32(jGet(sc, 0)); r.sy = jFloat32(jGet(sc, 1)); r.sz = jFloat32(jGet(sc, 2))
    if jHas(node, "rotation"):
      let q = jField(node, "rotation")
      let e = quatToEuler(jFloat32(jGet(q, 0)), jFloat32(jGet(q, 1)), jFloat32(jGet(q, 2)), jFloat32(jGet(q, 3)))
      r.rx = e.rx; r.ry = e.ry; r.rz = e.rz
  return r

proc materialOf(root: JsonNode; prim: JsonNode): Material3D {.raises.} =
  result = Material3D(baseColor: Color(r: 200'u8, g: 205'u8, b: 214'u8, a: 255'u8),
                      diffuseStrength: 0.8'f32, ambientStrength: 0.25'f32,
                      specularStrength: 0.4'f32, shininess: 24.0'f32)
  if not jHas(prim, "material") or not jHas(root, "materials"): return
  let mi = jInt(jField(prim, "material"))
  let materials = jField(root, "materials")
  if mi < 0 or mi >= jLen(materials): return
  let mat = jGet(materials, mi)
  if jHas(mat, "pbrMetallicRoughness"):
    let pbr = jField(mat, "pbrMetallicRoughness")
    if jHas(pbr, "baseColorFactor"):
      let c = jField(pbr, "baseColorFactor")
      if jLen(c) >= 3:
        let rr = clamp(jFloat(jGet(c, 0)), 0.0, 1.0) * 255.0
        let gg = clamp(jFloat(jGet(c, 1)), 0.0, 1.0) * 255.0
        let bb = clamp(jFloat(jGet(c, 2)), 0.0, 1.0) * 255.0
        let aa = if jLen(c) >= 4: clamp(jFloat(jGet(c, 3)), 0.0, 1.0) * 255.0 else: 255.0
        result.baseColor = Color(r: uint8(rr), g: uint8(gg), b: uint8(bb), a: uint8(aa))
    if jHas(pbr, "metallicFactor"): result.metallic = clamp(jFloat32(jField(pbr, "metallicFactor")), 0.0'f32, 1.0'f32)
    if jHas(pbr, "roughnessFactor"): result.roughness = clamp(jFloat32(jField(pbr, "roughnessFactor")), 0.0'f32, 1.0'f32)

proc loadGltfScene*(data: string; idPrefix = "gltf"): seq[Mesh3DNode] {.raises.} =
  ## Flattens the default scene into Mesh3DNodes: every mesh primitive of every
  ## reachable node becomes one node carrying the node's TRS and material.
  let doc = parseGltfDoc(data)
  let root = doc.j
  var roots: seq[int] = @[]
  if jHas(root, "scenes") and jLen(jField(root, "scenes")) > 0:
    let scenes = jField(root, "scenes")
    let sceneIdx = clamp((if jHas(root, "scene"): jInt(jField(root, "scene")) else: 0), 0, jLen(scenes) - 1)
    let sc = jGet(scenes, sceneIdx)
    if jHas(sc, "nodes"):
      for n in items(jField(sc, "nodes")): roots.add(jInt(n))
  elif jHas(root, "nodes"):
    for i in 0 ..< jLen(jField(root, "nodes")): roots.add(i)
  var counter = 0
  var outNodes: seq[Mesh3DNode] = @[]
  var queue: seq[int] = roots
  var head = 0
  while head < queue.len:
    let nodeIdx = queue[head]
    inc head
    if nodeIdx < 0 or not jHas(root, "nodes") or nodeIdx >= jLen(jField(root, "nodes")): continue
    let node = jGet(jField(root, "nodes"), nodeIdx)
    let xf = nodeXform(node)
    if jHas(node, "mesh"):
      let mi = jInt(jField(node, "mesh"))
      let meshes = jField(root, "meshes")
      if mi >= 0 and mi < jLen(meshes):
        let mesh = jGet(meshes, mi)
        if jHas(mesh, "primitives"):
          for prim in items(jField(mesh, "primitives")):
            if jInt(jField(prim, "mode"), 4) != 4: continue
            let m = primitiveMesh(doc, prim)
            if m.verts.len == 0: continue
            outNodes.add(Mesh3DNode(id: idPrefix & $counter, visible: true,
              geometry: g3CustomMesh, customVerts: m.verts, customIndices: m.indices,
              px: xf.px, py: xf.py, pz: xf.pz, rx: xf.rx, ry: xf.ry, rz: xf.rz,
              sx: xf.sx, sy: xf.sy, sz: xf.sz, material: materialOf(root, prim)))
            inc counter
    if jHas(node, "children"):
      for c in items(jField(node, "children")): queue.add(jInt(c))
  result = outNodes
