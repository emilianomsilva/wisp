## AT-SPI2 D-Bus exporter shared types and libdbus symbol lookup.
## Layer 3 (backends): imports std/[dynlib] and sibling backends ONLY.

import std/dynlib
import contracts/os_types
import ./a11y_atspi

const
  DbusTypeString* = cint('s')
  DbusTypeObjectPath* = cint('o')
  DbusTypeInt32* = cint('i')
  DbusTypeArray* = cint('a')
  DbusTypeStruct* = cint('r')
  DbusTypeBool* = cint('b')
  DbusTypeInvalid* = cint('\0')

type
  DbusErrorObj* = object
    name*, msg*: nil cstring
    dummy1*: cuint
    dummy2*: nil pointer

  DbusIter* = object
    ## Opaque iterator storage: libdbus treats it as opaque, so a buffer
    ## larger than the real struct (pointer-aligned) is safe.
    alignPtr*: nil pointer
    pad*: array[63, byte]

  DbusMessageFn* = nil proc (conn, msg, userData: pointer): cint {.cdecl.}
  DbusAppendArgsFn* = proc (msg: pointer; firstArgType: cint): cint {.cdecl, varargs.}
  DbusGetArgsFn* = proc (msg, err: pointer; firstArgType: cint): uint32 {.cdecl, varargs.}

  AtspiExporter* = ref object
    lib*: nil pointer
    conn*: nil pointer
    uniqueName*: string
    tree*: A11yTree
    objects*: seq[AtSpiObject]
    registered*: bool
    onAction*: nil proc (path: string) {.closure.}

proc symPtr*(e: AtspiExporter; name: cstring): nil pointer {.inline.} =
  if e == nil or e.lib == nil: return nil
  cast[LibHandle](e.lib).symAddr(name)
