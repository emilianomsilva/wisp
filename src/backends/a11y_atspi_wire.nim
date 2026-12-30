## AT-SPI2 D-Bus wire argument builders and object-event helpers.
## Layer 3 (backends): imports sibling backends ONLY.

import ./a11y_atspi_dbus

proc appendString*(e: AtspiExporter; msg: pointer; s: string): bool =
  let append = cast[DbusAppendArgsFn](symPtr(e, cstring("dbus_message_append_args")))
  if append == nil: return false
  var t = s
  var v = cast[cstring](t.toCString)
  append(msg, DbusTypeString, addr v, DbusTypeInvalid) != 0

proc appendInt32*(e: AtspiExporter; msg: pointer; v: int32): bool =
  let append = cast[DbusAppendArgsFn](symPtr(e, cstring("dbus_message_append_args")))
  if append == nil: return false
  var x = v
  append(msg, DbusTypeInt32, addr x, DbusTypeInvalid) != 0

proc appendRef*(e: AtspiExporter; msg: pointer; busName, path: string): bool =
  ## Appends one (so) struct via the opaque iterator API.
  let iterAppend = cast[proc (msg, it: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_init_append")))
  let iterOpen = cast[proc (it: pointer; typ: cint; contained: cstring; sub: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_open_container")))
  let iterBasic = cast[proc (it: pointer; typ: cint; value: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_append_basic")))
  let iterClose = cast[proc (it: pointer; sub: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_close_container")))
  if iterAppend == nil or iterOpen == nil or iterBasic == nil or iterClose == nil: return false
  var top = DbusIter(alignPtr: cast[pointer](nil), pad: default(array[63, byte]))
  var sub = DbusIter(alignPtr: cast[pointer](nil), pad: default(array[63, byte]))
  var bnTmp = busName
  var bn = cast[cstring](bnTmp.toCString)
  var opTmp = path
  var op = cast[cstring](opTmp.toCString)
  if iterAppend(msg, addr top) == 0'u32: return false
  if iterOpen(addr top, DbusTypeStruct, cast[cstring](cast[pointer](nil)), addr sub) == 0'u32: return false
  discard iterBasic(addr sub, DbusTypeString, addr bn)
  discard iterBasic(addr sub, DbusTypeObjectPath, addr op)
  discard iterClose(addr top, addr sub)
  true

proc appendChildren*(e: AtspiExporter; msg: pointer; childPaths: seq[string]): bool =
  ## Appends an a(so) array of child accessible references.
  let iterAppend = cast[proc (msg, it: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_init_append")))
  let iterOpen = cast[proc (it: pointer; typ: cint; contained: cstring; sub: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_open_container")))
  let iterBasic = cast[proc (it: pointer; typ: cint; value: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_append_basic")))
  let iterClose = cast[proc (it: pointer; sub: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_close_container")))
  if iterAppend == nil or iterOpen == nil or iterBasic == nil or iterClose == nil: return false
  var top = DbusIter(alignPtr: cast[pointer](nil), pad: default(array[63, byte]))
  var arr = DbusIter(alignPtr: cast[pointer](nil), pad: default(array[63, byte]))
  if iterAppend(msg, addr top) == 0'u32: return false
  if iterOpen(addr top, DbusTypeArray, cstring("(so)"), addr arr) == 0'u32: return false
  var bnTmp = e.uniqueName
  var bn = cast[cstring](bnTmp.toCString)
  for p in childPaths:
    var st = DbusIter(alignPtr: cast[pointer](nil), pad: default(array[63, byte]))
    var opTmp = p
    var op = cast[cstring](opTmp.toCString)
    if iterOpen(addr arr, DbusTypeStruct, cast[cstring](cast[pointer](nil)), addr st) == 0'u32: continue
    discard iterBasic(addr st, DbusTypeString, addr bn)
    discard iterBasic(addr st, DbusTypeObjectPath, addr op)
    discard iterClose(addr arr, addr st)
  discard iterClose(addr top, addr arr)
  true

proc appendStringArray*(e: AtspiExporter; msg: pointer; values: seq[string]): bool =
  ## Appends an `as` array of strings.
  let iterAppend = cast[proc (msg, it: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_init_append")))
  let iterOpen = cast[proc (it: pointer; typ: cint; contained: cstring; sub: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_open_container")))
  let iterBasic = cast[proc (it: pointer; typ: cint; value: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_append_basic")))
  let iterClose = cast[proc (it: pointer; sub: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_close_container")))
  if iterAppend == nil or iterOpen == nil or iterBasic == nil or iterClose == nil: return false
  var top = DbusIter(alignPtr: cast[pointer](nil), pad: default(array[63, byte]))
  var arr = DbusIter(alignPtr: cast[pointer](nil), pad: default(array[63, byte]))
  if iterAppend(msg, addr top) == 0'u32: return false
  if iterOpen(addr top, DbusTypeArray, cstring("s"), addr arr) == 0'u32: return false
  for v in values:
    var svTmp = v
    var sv = cast[cstring](svTmp.toCString)
    discard iterBasic(addr arr, DbusTypeString, addr sv)
  discard iterClose(addr top, addr arr)
  true

proc appendInts4*(e: AtspiExporter; msg: pointer; a, b, c, d: int32): bool =
  ## Appends one (iiii) struct (Component.GetExtents).
  let iterAppend = cast[proc (msg, it: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_init_append")))
  let iterOpen = cast[proc (it: pointer; typ: cint; contained: cstring; sub: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_open_container")))
  let iterBasic = cast[proc (it: pointer; typ: cint; value: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_append_basic")))
  let iterClose = cast[proc (it: pointer; sub: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_close_container")))
  if iterAppend == nil or iterOpen == nil or iterBasic == nil or iterClose == nil: return false
  var top = DbusIter(alignPtr: cast[pointer](nil), pad: default(array[63, byte]))
  var st = DbusIter(alignPtr: cast[pointer](nil), pad: default(array[63, byte]))
  var vals = [a, b, c, d]
  if iterAppend(msg, addr top) == 0'u32 or iterOpen(addr top, DbusTypeStruct, cast[cstring](cast[pointer](nil)), addr st) == 0'u32: return false
  for i in 0 .. 3: discard iterBasic(addr st, DbusTypeInt32, addr vals[i])
  iterClose(addr top, addr st) != 0'u32

proc appendInts2*(e: AtspiExporter; msg: pointer; a, b: int32): bool =
  ## Appends one (ii) struct (Component.GetPosition/GetSize).
  let iterAppend = cast[proc (msg, it: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_init_append")))
  let iterOpen = cast[proc (it: pointer; typ: cint; contained: cstring; sub: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_open_container")))
  let iterBasic = cast[proc (it: pointer; typ: cint; value: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_append_basic")))
  let iterClose = cast[proc (it: pointer; sub: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_close_container")))
  if iterAppend == nil or iterOpen == nil or iterBasic == nil or iterClose == nil: return false
  var top = DbusIter(alignPtr: cast[pointer](nil), pad: default(array[63, byte]))
  var st = DbusIter(alignPtr: cast[pointer](nil), pad: default(array[63, byte]))
  var vals = [a, b]
  if iterAppend(msg, addr top) == 0'u32 or iterOpen(addr top, DbusTypeStruct, cast[cstring](cast[pointer](nil)), addr st) == 0'u32: return false
  for i in 0 .. 1: discard iterBasic(addr st, DbusTypeInt32, addr vals[i])
  iterClose(addr top, addr st) != 0'u32

proc appendBool*(e: AtspiExporter; msg: pointer; v: bool): bool =
  let append = cast[DbusAppendArgsFn](symPtr(e, cstring("dbus_message_append_args")))
  if append == nil: return false
  var b: uint32 = (if v: 1'u32 else: 0'u32)
  append(msg, DbusTypeBool, addr b, DbusTypeInvalid) != 0

proc appendActions*(e: AtspiExporter; msg: pointer; actions: seq[(string, string, string)]): bool =
  ## Appends an a(sss) action array.
  let iterAppend = cast[proc (msg, it: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_init_append")))
  let iterOpen = cast[proc (it: pointer; typ: cint; contained: cstring; sub: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_open_container")))
  let iterBasic = cast[proc (it: pointer; typ: cint; value: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_append_basic")))
  let iterClose = cast[proc (it: pointer; sub: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_close_container")))
  if iterAppend == nil or iterOpen == nil or iterBasic == nil or iterClose == nil: return false
  var top = DbusIter(alignPtr: cast[pointer](nil), pad: default(array[63, byte])); var arr = DbusIter(alignPtr: cast[pointer](nil), pad: default(array[63, byte]))
  if iterAppend(msg, addr top) == 0'u32 or iterOpen(addr top, DbusTypeArray, cstring("(sss)"), addr arr) == 0'u32: return false
  for (name, desc, key) in actions:
    var st = DbusIter(alignPtr: cast[pointer](nil), pad: default(array[63, byte]))
    var nTmp = name; var n = cast[cstring](nTmp.toCString)
    var dTmp = desc; var d = cast[cstring](dTmp.toCString)
    var kTmp = key; var k = cast[cstring](kTmp.toCString)
    if iterOpen(addr arr, DbusTypeStruct, cast[cstring](cast[pointer](nil)), addr st) == 0'u32: continue
    discard iterBasic(addr st, DbusTypeString, addr n)
    discard iterBasic(addr st, DbusTypeString, addr d)
    discard iterBasic(addr st, DbusTypeString, addr k)
    discard iterClose(addr arr, addr st)
  iterClose(addr top, addr arr) != 0'u32

proc beginEvent*(e: AtspiExporter; sig: pointer; it: ptr DbusIter): bool =
  let iterAppend = cast[proc (msg, it: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_init_append")))
  if iterAppend == nil: return false
  iterAppend(sig, it) != 0'u32

proc putStr*(e: AtspiExporter; it: ptr DbusIter; v: string): bool =
  let iterBasic = cast[proc (it: pointer; typ: cint; value: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_append_basic")))
  if iterBasic == nil: return false
  var sTmp = v
  var sC = cast[cstring](sTmp.toCString)
  iterBasic(it, DbusTypeString, addr sC) != 0'u32

proc putI32*(e: AtspiExporter; it: ptr DbusIter; v: int32): bool =
  let iterBasic = cast[proc (it: pointer; typ: cint; value: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_append_basic")))
  if iterBasic == nil: return false
  var x = v
  iterBasic(it, DbusTypeInt32, addr x) != 0'u32

proc putVariantI32*(e: AtspiExporter; it: ptr DbusIter; v: int32): bool =
  let iterOpen = cast[proc (it: pointer; typ: cint; contained: cstring; sub: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_open_container")))
  let iterClose = cast[proc (it: pointer; sub: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_close_container")))
  if iterOpen == nil or iterClose == nil: return false
  var sub = DbusIter(alignPtr: cast[pointer](nil), pad: default(array[63, byte]))
  if iterOpen(it, cint('v'), cstring("i"), addr sub) == 0'u32: return false
  discard e.putI32(addr sub, v)
  iterClose(it, addr sub) != 0'u32

proc putVariantRef*(e: AtspiExporter; it: ptr DbusIter; busName, path: string): bool =
  ## Variant holding one (so) accessible reference.
  let iterOpen = cast[proc (it: pointer; typ: cint; contained: cstring; sub: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_open_container")))
  let iterBasic = cast[proc (it: pointer; typ: cint; value: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_append_basic")))
  let iterClose = cast[proc (it: pointer; sub: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_close_container")))
  if iterOpen == nil or iterBasic == nil or iterClose == nil: return false
  var varC = DbusIter(alignPtr: cast[pointer](nil), pad: default(array[63, byte]))
  var st = DbusIter(alignPtr: cast[pointer](nil), pad: default(array[63, byte]))
  if iterOpen(it, cint('v'), cstring("(so)"), addr varC) == 0'u32: return false
  if iterOpen(addr varC, DbusTypeStruct, cast[cstring](cast[pointer](nil)), addr st) == 0'u32: return false
  var bnTmp = busName; var bn = cast[cstring](bnTmp.toCString)
  var opTmp = path; var op = cast[cstring](opTmp.toCString)
  discard iterBasic(addr st, DbusTypeString, addr bn)
  discard iterBasic(addr st, DbusTypeObjectPath, addr op)
  discard iterClose(addr varC, addr st)
  iterClose(it, addr varC) != 0'u32

proc putEmptyDict*(e: AtspiExporter; it: ptr DbusIter): bool =
  ## Appends an empty a{sv} properties dictionary.
  let iterOpen = cast[proc (it: pointer; typ: cint; contained: cstring; sub: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_open_container")))
  let iterClose = cast[proc (it: pointer; sub: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_iter_close_container")))
  if iterOpen == nil or iterClose == nil: return false
  var sub = DbusIter(alignPtr: cast[pointer](nil), pad: default(array[63, byte]))
  if iterOpen(it, DbusTypeArray, cstring("{sv}"), addr sub) == 0'u32: return false
  iterClose(it, addr sub) != 0'u32

proc sendSignal*(e: AtspiExporter; sig: pointer) =
  let send = cast[proc (conn, msg: pointer; serial: ptr uint32): uint32 {.cdecl.}](symPtr(e, cstring("dbus_connection_send")))
  let flushFn = cast[proc (conn: pointer) {.cdecl.}](symPtr(e, cstring("dbus_connection_flush")))
  if send != nil and e.conn != nil:
    var serial: uint32 = 0
    discard send(cast[pointer](e.conn), sig, addr serial)
    if flushFn != nil: flushFn(cast[pointer](e.conn))
  let unref = cast[proc (msg: pointer) {.cdecl.}](symPtr(e, cstring("dbus_message_unref")))
  if sig != nil and unref != nil: unref(sig)

proc newEventSignal*(e: AtspiExporter; path, eventName: string): nil pointer =
  let newSig = cast[proc (path, iface, name: cstring): pointer {.cdecl.}](symPtr(e, cstring("dbus_message_new_signal")))
  if newSig == nil: return cast[pointer](nil)
  var pTmp = path; var p = cast[cstring](pTmp.toCString)
  var nTmp = eventName; var n = cast[cstring](nTmp.toCString)
  newSig(p, cstring("org.a11y.atspi.Event.Object"), n)

proc errorReply*(e: AtspiExporter; msg: pointer; name, text: string): nil pointer =
  let newErr = cast[proc (msg: pointer; name, message: cstring): pointer {.cdecl.}](symPtr(e, cstring("dbus_message_new_error")))
  if newErr == nil: return cast[pointer](nil)
  var nTmp = name; var n = cast[cstring](nTmp.toCString)
  var tTmp = text; var tc = cast[cstring](tTmp.toCString)
  newErr(msg, n, tc)
