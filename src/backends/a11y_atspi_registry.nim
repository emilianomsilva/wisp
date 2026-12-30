## AT-SPI2 registry event-listener registration over raw libdbus
## (org.a11y.atspi.Registry.RegisterEvent). Layer 3 (backends):
## imports std/[dynlib] ONLY.

import std/dynlib

const
  DbusTypeString = cint('s')
  DbusTypeArray = cint('a')
  DbusTypeInvalid = cint('\0')

type
  DbusErrorObj = object
    name, msg: nil cstring
    dummy1: cuint
    dummy2: nil pointer

  DbusIter = object
    ## Opaque iterator storage: libdbus treats it as opaque, so a buffer
    ## larger than the real struct (pointer-aligned) is safe.
    alignPtr: nil pointer
    pad: array[63, byte]

proc symAddr0(lib: LibHandle; name: cstring): nil pointer {.inline.} =
  if lib == nil: return nil
  lib.symAddr(name)

proc appendString(lib: LibHandle; msg: pointer; v: cstring): bool =
  let append = cast[proc (msg: pointer; firstArgType: cint): cint {.cdecl, varargs.}](symAddr0(lib, cstring("dbus_message_append_args")))
  if append == nil: return false
  var s: cstring = v
  append(msg, DbusTypeString, addr s, DbusTypeInvalid) != 0

proc appendEmptyStringArray(lib: LibHandle; msg: pointer): bool =
  ## Appends an empty `as` (no properties requested).
  let iterAppend = cast[proc (msg, it: pointer): uint32 {.cdecl.}](symAddr0(lib, cstring("dbus_message_iter_init_append")))
  let iterOpen = cast[proc (it: pointer; typ: cint; contained: cstring; sub: pointer): uint32 {.cdecl.}](symAddr0(lib, cstring("dbus_message_iter_open_container")))
  let iterClose = cast[proc (it: pointer; sub: pointer): uint32 {.cdecl.}](symAddr0(lib, cstring("dbus_message_iter_close_container")))
  if iterAppend == nil or iterOpen == nil or iterClose == nil: return false
  var top = DbusIter(alignPtr: nil, pad: default(array[63, byte]))
  var arr = DbusIter(alignPtr: nil, pad: default(array[63, byte]))
  if iterAppend(msg, addr top) == 0'u32: return false
  if iterOpen(addr top, DbusTypeArray, cstring("s"), addr arr) == 0'u32: return false
  iterClose(addr top, addr arr) != 0'u32

proc registryRegisterEvent*(lib: LibHandle; conn: pointer; busName, eventName: cstring): bool =
  ## Registers this connection as an AT-SPI2 event listener. Returns false
  ## when not connected, libdbus lacks a symbol, or the registry replies
  ## with a D-Bus error.
  result = false
  if lib == nil or conn == nil or busName.len == 0: return false
  let newCall = cast[proc (dest, path, iface, member: cstring): pointer {.cdecl.}](symAddr0(lib, cstring("dbus_message_new_method_call")))
  let sendReply = cast[proc (conn, msg: pointer; timeout: int32; err: pointer): pointer {.cdecl.}](symAddr0(lib, cstring("dbus_connection_send_with_reply_and_block")))
  let unref = cast[proc (msg: pointer) {.cdecl.}](symAddr0(lib, cstring("dbus_message_unref")))
  let errInit = cast[proc (err: pointer) {.cdecl.}](symAddr0(lib, cstring("dbus_error_init")))
  let errFree = cast[proc (err: pointer) {.cdecl.}](symAddr0(lib, cstring("dbus_error_free")))
  if newCall == nil or sendReply == nil: return false
  let msg = newCall("org.a11y.atspi.Registry".cstring, "/org/a11y/atspi/registry".cstring,
                    "org.a11y.atspi.Registry".cstring, "RegisterEvent".cstring)
  if msg == nil: return false
  defer: (if unref != nil: unref(msg))
  if not appendString(lib, msg, eventName): return false
  if not appendEmptyStringArray(lib, msg): return false
  if not appendString(lib, msg, busName): return false
  var err = DbusErrorObj()
  if errInit != nil: errInit(addr err)
  let reply = sendReply(conn, msg, 5000'i32, addr err)
  if errFree != nil: errFree(addr err)
  if reply != nil:
    ## A D-Bus error reply is still a message: only METHOD_RETURN counts.
    let getType = cast[proc (msg: pointer): cint {.cdecl.}](symAddr0(lib, cstring("dbus_message_get_type")))
    result = getType == nil or getType(reply) == 2'i32
    if unref != nil: unref(reply)
