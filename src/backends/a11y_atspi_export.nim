## AT-SPI2 accessible-object export over the accessibility bus
## (org.a11y.atspi.Accessible / Application / Component dispatch).
## Pure-Nim libdbus dynlib usage; objects are registered on a private
## connection to the AT-SPI2 bus and served through the a11y_atspi projection.
## Layer 3 (backends): imports contracts/*, sibling backends and std/* ONLY.

import std/dynlib
import contracts/os_types
import ./[a11y_atspi, a11y_atspi_dbus, a11y_atspi_registry, a11y_atspi_wire,
          a11y_atspi_xml]

const
  AtspiRootPath = AtSpiRootPath
  AtspiNullPath = "/org/a11y/atspi/null"
  HandlerHandled = 0'i32
  HandlerNotHandled = 1'i32

proc initAtspiExporter*(lib: pointer = nil): nil AtspiExporter =
  ## Loads libdbus-1 (or reuses the bridge's handle) without connecting.
  var hPtr: nil pointer = lib
  if hPtr == nil:
    let loaded = loadLib("libdbus-1.so.3")
    hPtr = cast[pointer](loaded)
  if hPtr == nil: return nil
  result = AtspiExporter(lib: hPtr, conn: cast[pointer](nil), uniqueName: "", objects: @[], registered: false)

proc emitStateChanged*(e: AtspiExporter; path, stateName: string; on: bool): bool
proc emitChildrenChanged*(e: AtspiExporter; path: string; added: bool;
                          index: int32; childPath: string): bool

proc setTree*(e: AtspiExporter; tree: A11yTree) =
  ## Projects the core a11y tree onto AT-SPI2 accessible objects and, when
  ## connected, emits focus/children AT-SPI2 events for the delta.
  if e == nil: return
  let old = e.tree
  e.tree = tree
  e.objects = projectA11yTree(tree)
  if e.conn == nil: return
  if tree.focusedId != old.focusedId:
    if old.focusedId.len > 0: discard e.emitStateChanged(a11yObjectPath(old.focusedId), "focused", false)
    if tree.focusedId.len > 0: discard e.emitStateChanged(a11yObjectPath(tree.focusedId), "focused", true)
  if tree.nodes.len != old.nodes.len:
    discard e.emitChildrenChanged(AtspiRootPath, tree.nodes.len > old.nodes.len, 0'i32,
                                  a11yObjectPath(if tree.nodes.len > 0: tree.nodes[0].id else: ""))

proc objectAt(e: AtspiExporter; path: string): AtSpiObject =
  result = AtSpiObject()
  for i in 0 ..< e.objects.len:
    let o = e.objects[i]
    if o.path == path: return o
  ## The registered root path serves the tree's root accessible.
  if path == AtspiRootPath and e.objects.len > 0: return e.objects[0]


proc newMethodCall*(e: AtspiExporter; path, iface, member: string): nil pointer =
  ## Builds a method-call message (also used by the headless dispatcher test).
  let newCall = cast[proc (dest, path, iface, member: cstring): pointer {.cdecl.}](symPtr(e, cstring("dbus_message_new_method_call")))
  if newCall == nil: return cast[pointer](nil)
  var destVar = e.uniqueName
  let dest = if e.uniqueName.len > 0: toCString(destVar) else: cast[cstring](cast[pointer](nil))
  var pathVar = path
  var ifaceVar = iface
  var memberVar = member
  result = newCall(dest, toCString(pathVar), toCString(ifaceVar), toCString(memberVar))
  ## A reply needs a non-zero reply_serial: real calls get one from the bus,
  ## locally built test calls set it explicitly.
  let setSerial = cast[proc (msg: pointer; serial: uint32): uint32 {.cdecl.}](symPtr(e, cstring("dbus_message_set_serial")))
  if result != nil and setSerial != nil: discard setSerial(result, 1'u32)

proc replyString*(e: AtspiExporter; msg: pointer): string =
  ## Reads the first string argument of a reply (test/debug helper).
  result = ""
  if msg == nil: return ""
  let getArgs = cast[DbusGetArgsFn](symPtr(e, cstring("dbus_message_get_args")))
  if getArgs == nil: return ""
  var raw: cstring = cast[cstring](cast[pointer](nil))
  if getArgs(msg, cast[pointer](nil), DbusTypeString, addr raw, DbusTypeInvalid) != 0'u32 and raw != cast[cstring](cast[pointer](nil)):
    result = $raw

proc unrefMsg*(e: AtspiExporter; msg: pointer) =
  let unref = cast[proc (msg: pointer) {.cdecl.}](symPtr(e, cstring("dbus_message_unref")))
  if msg != nil and unref != nil: unref(msg)

proc emitStateChanged*(e: AtspiExporter; path, stateName: string; on: bool): bool =
  ## Emits org.a11y.atspi.Event.Object.StateChanged (siiva{sv}).
  if e == nil or e.conn == nil: return false
  let sig = e.newEventSignal(path, "StateChanged")
  if sig == nil: return false
  var it: DbusIter = DbusIter(alignPtr: cast[pointer](nil), pad: default(array[63, byte]))
  result = e.beginEvent(sig, addr it) and e.putStr(addr it, stateName) and
    e.putI32(addr it, 0'i32) and e.putI32(addr it, 0'i32) and
    e.putVariantI32(addr it, (if on: 1'i32 else: 0'i32)) and e.putEmptyDict(addr it)
  e.sendSignal(sig)

proc emitChildrenChanged*(e: AtspiExporter; path: string; added: bool;
                          index: int32; childPath: string): bool =
  ## Emits org.a11y.atspi.Event.Object.ChildrenChanged (siiva{sv}); the
  ## variant carries the affected child accessible reference.
  result = false
  if e == nil or e.conn == nil: return false
  let sig = e.newEventSignal(path, "ChildrenChanged")
  if sig == nil: return false
  var it: DbusIter = DbusIter(alignPtr: cast[pointer](nil), pad: default(array[63, byte]))
  result = e.beginEvent(sig, addr it) and e.putStr(addr it, "children-changed") and
    e.putI32(addr it, (if added: 0'i32 else: 1'i32)) and e.putI32(addr it, index) and
    e.putVariantRef(addr it, e.uniqueName, childPath) and e.putEmptyDict(addr it)
  e.sendSignal(sig)

proc handleCall*(e: AtspiExporter; msg: pointer): nil pointer =
  ## Dispatches one AT-SPI2 method call and returns the reply message (or an
  ## error reply). Returns nil when the message is not a method call.
  if e == nil or msg == nil: return cast[pointer](nil)
  let getPath = cast[proc (msg: pointer): nil cstring {.cdecl.}](symPtr(e, cstring("dbus_message_get_path")))
  let getIface = cast[proc (msg: pointer): nil cstring {.cdecl.}](symPtr(e, cstring("dbus_message_get_interface")))
  let getMember = cast[proc (msg: pointer): nil cstring {.cdecl.}](symPtr(e, cstring("dbus_message_get_member")))
  let newRet = cast[proc (msg: pointer): nil pointer {.cdecl.}](symPtr(e, cstring("dbus_message_new_method_return")))
  if getPath == nil or getIface == nil or getMember == nil or newRet == nil: return cast[pointer](nil)
  let p0 = getPath(msg)
  let i0 = getIface(msg)
  let m0 = getMember(msg)
  let path = if p0 == cast[cstring](cast[pointer](nil)): "" else: $p0
  let iface = if i0 == cast[cstring](cast[pointer](nil)): "" else: $i0
  let member = if m0 == cast[cstring](cast[pointer](nil)): "" else: $m0
  let obj = e.objectAt(path)
  result = newRet(msg)
  if result == nil: return cast[pointer](nil)
  if iface == "org.freedesktop.DBus.Introspectable" and member == "Introspect":
    discard e.appendString(result, AtspiIntrospectionXml)
  elif iface == "org.a11y.atspi.Accessible":
    case member
    of "GetName": discard e.appendString(result, if obj.name.len > 0: obj.name else: e.tree.rootTitle)
    of "GetRoleName": discard e.appendString(result, obj.roleName)
    of "GetDescription": discard e.appendString(result, obj.hint)
    of "GetChildCount": discard e.appendInt32(result, int32(obj.childPaths.len))
    of "GetChildren": discard e.appendChildren(result, obj.childPaths)
    of "GetParent":
      let parentPath = if obj.parentPath == AtspiRootPath: AtspiNullPath else: obj.parentPath
      discard e.appendRef(result, e.uniqueName, parentPath)
    of "GetIndexInParent": discard e.appendInt32(result, 0'i32)
    of "GetInterfaces": discard e.appendStringArray(result, @[
      "org.a11y.atspi.Accessible", "org.a11y.atspi.Component"])
    else:
      e.unrefMsg(result)
      let errReplyM = e.errorReply(msg, "org.freedesktop.DBus.Error.UnknownMethod", "Unknown method " & member)
      result = errReplyM
  elif iface == "org.a11y.atspi.Component":
    case member
    of "GetExtents":
      discard e.appendInts4(result, int32(obj.rect.x), int32(obj.rect.y), int32(obj.rect.w), int32(obj.rect.h))
    of "GetPosition": discard e.appendInts2(result, int32(obj.rect.x), int32(obj.rect.y))
    of "GetSize": discard e.appendInts2(result, int32(obj.rect.w), int32(obj.rect.h))
    of "Contains": discard e.appendBool(result, true)
    of "GrabFocus": discard e.appendBool(result, obj.focusable)
    else:
      e.unrefMsg(result)
      let errReplyM = e.errorReply(msg, "org.freedesktop.DBus.Error.UnknownMethod", "Unknown method " & member)
      result = errReplyM
  elif iface == "org.a11y.atspi.Action":
    case member
    of "GetActions": discard e.appendActions(result, @[("click", "Clicks the widget", "")])
    of "GetActionName": discard e.appendString(result, "click")
    of "DoAction":
      if e.onAction != nil: e.onAction(obj.path)
      discard e.appendBool(result, e.onAction != nil)
    else:
      e.unrefMsg(result)
      let errReplyM = e.errorReply(msg, "org.freedesktop.DBus.Error.UnknownMethod", "Unknown method " & member)
      result = errReplyM
  elif iface == "org.a11y.atspi.Application":
    case member
    of "GetToolkitName": discard e.appendString(result, "wisp")
    of "GetApplicationBusName": discard e.appendString(result, e.uniqueName)
    else:
      e.unrefMsg(result)
      let errReply = e.errorReply(msg, "org.freedesktop.DBus.Error.UnknownMethod", "Unknown method " & member)
      result = errReply
  else:
    e.unrefMsg(result)
    let errReply2 = e.errorReply(msg, "org.freedesktop.DBus.Error.UnknownMethod", "Unknown interface " & iface)
    result = errReply2

proc registerEvent*(e: AtspiExporter; eventName: string): bool =
  ## Registers an AT-SPI2 event listener with the accessibility registry.
  if e == nil or e.conn == nil: return false
  let conn = cast[pointer](e.conn)
  var nameVar = e.uniqueName
  var eventVar = eventName
  registryRegisterEvent(cast[LibHandle](e.lib), conn, toCString(nameVar), toCString(eventVar))

proc onPathMessage(conn, msg, userData: pointer): cint {.cdecl.} =
  discard conn
  let e = cast[AtspiExporter](userData)
  if e == nil: return HandlerNotHandled
  let reply = e.handleCall(msg)
  if reply == nil: return HandlerNotHandled
  let send = cast[proc (conn, msg: pointer; serial: ptr uint32): uint32 {.cdecl.}](symPtr(e, cstring("dbus_connection_send")))
  if send != nil and e.conn != nil:
    let conn = cast[pointer](e.conn)
    var serial: uint32 = 0
    discard send(conn, reply, addr serial)
  e.unrefMsg(reply)
  HandlerHandled

proc connect*(e: AtspiExporter; address: string): bool =
  ## Opens a private connection to the accessibility bus and registers the
  ## root accessible object. Address comes from AT_SPI_BUS_ADDRESS.
  if e == nil or e.lib == nil or address.len == 0: return false
  let errInit = cast[proc (err: pointer) {.cdecl.}](symPtr(e, cstring("dbus_error_init")))
  let errFree = cast[proc (err: pointer) {.cdecl.}](symPtr(e, cstring("dbus_error_free")))
  let openPrivate = cast[proc (address: cstring; err: pointer): pointer {.cdecl.}](symPtr(e, cstring("dbus_connection_open_private")))
  let busRegister = cast[proc (conn, err: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_bus_register")))
  let uniqueName = cast[proc (conn: pointer): nil cstring {.cdecl.}](symPtr(e, cstring("dbus_bus_get_unique_name")))
  let setExit = cast[proc (conn: pointer; exitOnDisconnect: uint32) {.cdecl.}](symPtr(e, cstring("dbus_connection_set_exit_on_disconnect")))
  let registerPath = cast[proc (conn: pointer; path: cstring; vtable, userData: pointer): uint32 {.cdecl.}](symPtr(e, cstring("dbus_connection_register_object_path")))
  if errInit == nil or openPrivate == nil or busRegister == nil or registerPath == nil: return false
  var err = DbusErrorObj()
  errInit(addr err)
  var addrVar = address
  e.conn = openPrivate(toCString(addrVar), addr err)
  if e.conn == nil:
    if errFree != nil: errFree(addr err)
    return false
  let conn0 = cast[pointer](e.conn)
  if busRegister(conn0, addr err) == 0'u32:
    if errFree != nil: errFree(addr err)
    return false
  if errFree != nil: errFree(addr err)
  if setExit != nil: setExit(conn0, 0'u32)
  if uniqueName != nil:
    let un = uniqueName(conn0)
    if un != cast[cstring](cast[pointer](nil)): e.uniqueName = $un
  type ObjectPathVTable = object
    unregisterFunction: nil pointer
    messageFunction: DbusMessageFn
    pad1, pad2, pad3, pad4: nil pointer
  var vt = ObjectPathVTable(unregisterFunction: cast[pointer](nil), messageFunction: onPathMessage, pad1: cast[pointer](nil), pad2: cast[pointer](nil), pad3: cast[pointer](nil), pad4: cast[pointer](nil))
  e.registered = registerPath(conn0, AtspiRootPath.cstring, addr vt, cast[pointer](e)) != 0'u32
  for i in 0 ..< e.objects.len:
    let o = e.objects[i]
    if o.path != AtspiRootPath:
      var pVar = o.path
      discard registerPath(conn0, toCString(pVar), addr vt, cast[pointer](e))
  result = e.registered

proc pump*(e: AtspiExporter; timeoutMs: int32 = 0'i32) =
  ## Dispatches pending bus messages (call once per frame while connected).
  if e == nil or e.conn == nil: return
  let conn = cast[pointer](e.conn)
  let rwd = cast[proc (conn: pointer; timeoutMs: cint): uint32 {.cdecl.}](symPtr(e, cstring("dbus_connection_read_write_dispatch")))
  if rwd != nil: discard rwd(conn, cint(timeoutMs))

proc destroy*(e: AtspiExporter) =
  if e == nil: return
  if e.conn != nil:
    let conn = cast[pointer](e.conn)
    let closeConn = cast[proc (conn: pointer) {.cdecl.}](symPtr(e, cstring("dbus_connection_close")))
    let unrefConn = cast[proc (conn: pointer) {.cdecl.}](symPtr(e, cstring("dbus_connection_unref")))
    if closeConn != nil: closeConn(conn)
    if unrefConn != nil: unrefConn(conn)
    e.conn = cast[pointer](nil)
  e.registered = false
