## Windows ConPTY host for the embedded terminal (ADR-019): pseudoconsole
## spawn (pipe pair + STARTUPINFOEX attribute), non-blocking UTF-8 output
## polling via PeekNamedPipe/ReadFile, UTF-8 input writes, resize and
## process-tree kill. Layer 3 (backends): the only place Windows terminal
## processes exist. ConPTY entry points are resolved dynamically from
## kernel32 so pre-1809 Windows reports unavailable instead of failing.

when defined(windows):
  import std/[os, tables]
  import contracts/terminal_types
  import ./win32_abi

  const
    ProcThreadAttributePseudoConsole = 0x00020016'u
    ExtendedStartupInfoPresent = 0x00080000'u32
    CreateUnicodeEnvironment = 0x00000400'u32
    StartfUseShowWindow = 0x00000001'u32
    WaitObject0 = 0x00000000'u32
    ErrorBrokenPipe = 109'u32
    ErrorInvalidHandle = 6'u32
    MaxPollBytes = 256 * 1024
    PipeBufferBytes = 65536'u32

  type
    CtHandle = nil pointer
    CtCoord {.bycopy.} = object
      x*: int16
      y*: int16
    StartupInfoW {.bycopy.} = object
      cb*: uint32
      lpReserved*: nil ptr uint16
      lpDesktop*: nil ptr uint16
      lpTitle*: nil ptr uint16
      dwX*: uint32
      dwY*: uint32
      dwXSize*: uint32
      dwYSize*: uint32
      dwXCountChars*: uint32
      dwYCountChars*: uint32
      dwFillAttribute*: uint32
      dwFlags*: uint32
      wShowWindow*: uint16
      cbReserved2*: uint16
      lpReserved2*: nil pointer
      hStdInput*: nil CtHandle
      hStdOutput*: nil CtHandle
      hStdError*: nil CtHandle
    StartupInfoExW {.bycopy.} = object
      startupInfo*: StartupInfoW
      lpAttributeList*: nil pointer
    ProcessInformation {.bycopy.} = object
      hProcess*: nil CtHandle
      hThread*: nil CtHandle
      dwProcessId*: uint32
      dwThreadId*: uint32
    CreatePseudoConsoleProc = proc (size: CtCoord; hInput, hOutput: nil CtHandle;
                                    dwFlags: uint32;
                                    phPC: nil ptr CtHandle): int32 {.stdcall, raises: [].}
    ResizePseudoConsoleProc = proc (pc: nil CtHandle; size: CtCoord): int32 {.stdcall, raises: [].}
    ClosePseudoConsoleProc = proc (pc: nil CtHandle) {.stdcall, raises: [].}

  proc ctCreatePipe(phRead, phWrite: nil ptr CtHandle; sa: nil pointer;
                    size: uint32): cint {.
    importc: "CreatePipe", stdcall, dynlib: "kernel32.dll".}
  proc ctPeekNamedPipe(hPipe: nil CtHandle; buffer: nil pointer; bufSize: uint32;
                       bytesRead: nil ptr uint32; totalAvail: nil ptr uint32;
                       leftThisMsg: nil ptr uint32): cint {.
    importc: "PeekNamedPipe", stdcall, dynlib: "kernel32.dll".}
  proc ctReadFile(hFile: nil CtHandle; buf: nil pointer; toRead: uint32;
                  readNow: nil ptr uint32; overlapped: nil pointer): cint {.
    importc: "ReadFile", stdcall, dynlib: "kernel32.dll".}
  proc ctWriteFile(hFile: nil CtHandle; buf: nil pointer; toWrite: uint32;
                   writtenNow: nil ptr uint32; overlapped: nil pointer): cint {.
    importc: "WriteFile", stdcall, dynlib: "kernel32.dll".}
  proc ctCloseHandle(h: nil CtHandle): cint {.
    importc: "CloseHandle", stdcall, dynlib: "kernel32.dll".}
  proc ctGetModuleHandleW(name: nil ptr uint16): nil CtHandle {.
    importc: "GetModuleHandleW", stdcall, dynlib: "kernel32.dll".}
  proc ctGetProcAddress(module: nil CtHandle; name: cstring): nil pointer {.
    importc: "GetProcAddress", stdcall, dynlib: "kernel32.dll".}
  proc ctCreateProcessW(appName: nil ptr uint16; cmdLine: nil ptr uint16;
                        procAttr, threadAttr: nil pointer; inherit: cint;
                        flags: uint32; env: nil pointer; curDir: nil ptr uint16;
                        startup: nil pointer; info: nil pointer): cint {.
    importc: "CreateProcessW", stdcall, dynlib: "kernel32.dll".}
  proc ctInitializeProcThreadAttributeList(list: nil pointer; count: uint32;
                                           flags: uint32;
                                           size: nil ptr csize_t): cint {.
    importc: "InitializeProcThreadAttributeList", stdcall, dynlib: "kernel32.dll".}
  proc ctUpdateProcThreadAttribute(list: nil pointer; flags: uint32;
                                   attr: csize_t; value: nil pointer;
                                   valueSize: csize_t; prev: nil pointer;
                                   retSize: nil pointer): cint {.
    importc: "UpdateProcThreadAttribute", stdcall, dynlib: "kernel32.dll".}
  proc ctDeleteProcThreadAttributeList(list: nil pointer) {.
    importc: "DeleteProcThreadAttributeList", stdcall, dynlib: "kernel32.dll".}
  proc ctWaitForSingleObject(h: nil CtHandle; ms: uint32): uint32 {.
    importc: "WaitForSingleObject", stdcall, dynlib: "kernel32.dll".}
  proc ctTerminateProcess(h: nil CtHandle; code: uint32): cint {.
    importc: "TerminateProcess", stdcall, dynlib: "kernel32.dll".}
  proc ctGetLastError(): uint32 {.
    importc: "GetLastError", stdcall, dynlib: "kernel32.dll".}

  type
    ConPtySession = object
      pc*: nil CtHandle
      hInWrite*: nil CtHandle
      hOutRead*: nil CtHandle
      hProcess*: nil CtHandle
      exited*: bool
      exitSeen*: bool
    ConPtyRegistry = ref object
      sessions*: Table[int32, ConPtySession]
      nextId*: int32
      createPc*: nil CreatePseudoConsoleProc
      resizePc*: nil ResizePseudoConsoleProc
      closePc*: nil ClosePseudoConsoleProc

  proc coordFor(cols, rows: int32): CtCoord =
    CtCoord(x: int16(clamp(cols, 1'i32, 10000'i32)),
            y: int16(clamp(rows, 1'i32, 1000'i32)))

  proc loadConPtyApis(reg: ConPtyRegistry): bool =
    let k32 = ctGetModuleHandleW(nil)
    if k32 == nil:
      return false
    let pCreate = ctGetProcAddress(k32, "CreatePseudoConsole")
    let pResize = ctGetProcAddress(k32, "ResizePseudoConsole")
    let pClose = ctGetProcAddress(k32, "ClosePseudoConsole")
    if pCreate == nil or pResize == nil or pClose == nil:
      return false
    reg.createPc = cast[CreatePseudoConsoleProc](pCreate)
    reg.resizePc = cast[ResizePseudoConsoleProc](pResize)
    reg.closePc = cast[ClosePseudoConsoleProc](pClose)
    true

  proc closeSession(reg: ConPtyRegistry; id: int32) =
    if id notin reg.sessions:
      return
    let s = reg.sessions.getOrDefault(id)
    # Close client-side pipe ends first so conhost's pending writes fail fast
    # and ClosePseudoConsole cannot block on a full output pipe.
    if s.hInWrite != nil:
      discard ctCloseHandle(s.hInWrite)
    if s.hOutRead != nil:
      discard ctCloseHandle(s.hOutRead)
    if s.pc != nil and reg.closePc != nil:
      reg.closePc(s.pc)
    if s.hProcess != nil:
      discard ctCloseHandle(s.hProcess)
    reg.sessions.del(id)

  proc spawnConPty(reg: ConPtyRegistry; argv: openArray[string]; cwd: string;
                   cols, rows: int32): int32 =
    if reg.createPc == nil or reg.resizePc == nil or reg.closePc == nil:
      return 0'i32
    var inRead, inWrite, outRead, outWrite: nil CtHandle = nil
    if ctCreatePipe(addr inRead, addr inWrite, nil, PipeBufferBytes) == 0:
      return 0'i32
    if ctCreatePipe(addr outRead, addr outWrite, nil, PipeBufferBytes) == 0:
      discard ctCloseHandle(inRead)
      discard ctCloseHandle(inWrite)
      return 0'i32
    var pc: nil CtHandle = nil
    let hr = reg.createPc(coordFor(cols, rows), inRead, outWrite, 0'u32, addr pc)
    # ConPTY duplicated its own ends; parent only keeps inWrite/outRead.
    discard ctCloseHandle(inRead)
    discard ctCloseHandle(outWrite)
    if hr != 0'i32 or pc == nil:
      discard ctCloseHandle(inWrite)
      discard ctCloseHandle(outRead)
      return 0'i32

    var attrList: nil pointer = nil
    var attrInited = false
    var attrSize: csize_t = 0'u
    discard ctInitializeProcThreadAttributeList(nil, 1'u32, 0'u32, addr attrSize)
    if attrSize > 0'u:
      attrList = alloc0(int(attrSize))
    if attrList != nil and
       ctInitializeProcThreadAttributeList(attrList, 1'u32, 0'u32, addr attrSize) != 0:
      attrInited = true

    var created = false
    var pi = default(ProcessInformation)
    if attrInited and ctUpdateProcThreadAttribute(
        attrList, 0'u32,
        csize_t(ProcThreadAttributePseudoConsole), pc,
        csize_t(sizeof(CtHandle)), nil, nil) != 0:
      var siEx = default(StartupInfoExW)
      siEx.startupInfo.cb = uint32(sizeof(StartupInfoExW))
      siEx.startupInfo.dwFlags = StartfUseShowWindow
      siEx.startupInfo.wShowWindow = 0'u16
      siEx.lpAttributeList = attrList
      let resolved = resolveWin32Argv(argv, getEnv("ComSpec"))
      var cmdLine = utf8ToUtf16Le(buildWin32CommandLine(resolved))
      var cwdWide: seq[uint16] = @[]
      var cwdPtr: nil ptr uint16 = nil
      if cwd.len > 0 and dirExists(cwd):
        cwdWide = utf8ToUtf16Le(cwd)
        if cwdWide.len > 0:
          cwdPtr = addr cwdWide[0]
      if cmdLine.len > 0:
        created = ctCreateProcessW(
          nil, addr cmdLine[0], nil, nil, 0'i32,
          CreateUnicodeEnvironment or ExtendedStartupInfoPresent,
          nil, cwdPtr, cast[pointer](addr siEx), cast[pointer](addr pi)) != 0

    if attrInited:
      ctDeleteProcThreadAttributeList(attrList)
    if attrList != nil:
      dealloc(attrList)
    if not created:
      reg.closePc(pc)
      discard ctCloseHandle(inWrite)
      discard ctCloseHandle(outRead)
      return 0'i32
    discard ctCloseHandle(pi.hThread)
    inc reg.nextId
    reg.sessions[reg.nextId] = ConPtySession(
      pc: pc, hInWrite: inWrite, hOutRead: outRead, hProcess: pi.hProcess)
    result = reg.nextId

  proc writeConPty(reg: ConPtyRegistry; id: int32; data: string) =
    if id notin reg.sessions or data.len == 0:
      return
    let h = reg.sessions.getOrDefault(id).hInWrite
    if h == nil:
      return
    var sent = 0
    while sent < data.len:
      let chunk = min(data.len - sent, 32768)
      var chunkStr = data[sent ..< sent + chunk]
      var written: uint32 = 0
      if ctWriteFile(h, cast[pointer](toCString(chunkStr)), uint32(chunk), addr written, nil) == 0 or
         written == 0'u32:
        break
      sent += int(written)

  proc resizeConPty(reg: ConPtyRegistry; id: int32; cols, rows: int32) =
    if id notin reg.sessions:
      return
    let s = reg.sessions.getOrDefault(id)
    if s.pc == nil or reg.resizePc == nil:
      return
    discard reg.resizePc(s.pc, coordFor(cols, rows))

  proc killConPty(reg: ConPtyRegistry; id: int32) =
    if id notin reg.sessions:
      return
    let s = reg.sessions.getOrDefault(id)
    if s.hProcess != nil:
      discard ctTerminateProcess(s.hProcess, 1'u32)
      discard ctWaitForSingleObject(s.hProcess, 1000'u32)
    closeSession(reg, id)

  proc pollConPty(reg: ConPtyRegistry): seq[PtyDataChunk] =
    result = @[]
    var ids: seq[int32] = @[]
    for id in keys(uncheckedBorrow(reg.sessions)):
      ids.add(id)
    for id in ids:
      if id notin reg.sessions:
        continue
      let s = reg.sessions.getOrDefault(id)
      if s.hProcess != nil and not s.exited:
        if ctWaitForSingleObject(s.hProcess, 0'u32) == WaitObject0:
          var updated = s
          updated.exited = true
          reg.sessions[id] = updated
      var outData = ""
      var pipeClosed = s.hOutRead == nil
      while not pipeClosed and outData.len < MaxPollBytes:
        var avail: uint32 = 0
        if ctPeekNamedPipe(s.hOutRead, nil, 0'u32, nil, addr avail, nil) == 0:
          let err = ctGetLastError()
          if err == ErrorBrokenPipe or err == ErrorInvalidHandle or
             reg.sessions.getOrDefault(id).exited:
            pipeClosed = true
          break
        if avail == 0'u32:
          break
        let want = min(int(avail), 65536)
        var buf = newString(want)
        var got: uint32 = 0
        if ctReadFile(s.hOutRead, cast[pointer](toCString(buf)), uint32(want), addr got, nil) == 0 or
           got == 0'u32:
          pipeClosed = true
          break
        buf.setLen(int(got))
        outData.add(buf)
        if int(got) < want:
          break
      if outData.len > 0:
        result.add((id: id, data: outData))
      let cur = reg.sessions.getOrDefault(id)
      let exitedNow = cur.exited
      if pipeClosed or (exitedNow and cur.exitSeen and outData.len == 0):
        closeSession(reg, id)
        result.add((id: id, data: ""))
      elif exitedNow:
        # One poll of grace so conhost can flush trailing output after exit.
        var updated = cur
        updated.exitSeen = true
        reg.sessions[id] = updated

  proc makeWin32PtyOps*(): TerminalPtyOps =
    ## Windows ConPTY ops. ConPTY is resolved dynamically (Windows 10 1809+);
    ## when unavailable, nil spawn procs render the unavailable state.
    let reg = ConPtyRegistry(sessions: initTable[int32, ConPtySession]())
    if not loadConPtyApis(reg):
      return TerminalPtyOps()
    result = TerminalPtyOps(
      spawn: proc (argv: openArray[string]; cwd: string;
                   cols, rows: int32): int32 {.closure, gcsafe, raises: [].} =
        reg.spawnConPty(argv, cwd, cols, rows),
      write: proc (id: int32; data: string) {.closure, gcsafe, raises: [].} =
        reg.writeConPty(id, data),
      resize: proc (id: int32; cols, rows: int32) {.closure, gcsafe, raises: [].} =
        reg.resizeConPty(id, cols, rows),
      kill: proc (id: int32) {.closure, gcsafe, raises: [].} =
        reg.killConPty(id),
      poll: proc (): seq[PtyDataChunk] {.closure, gcsafe, raises: [].} =
        reg.pollConPty()
    )
