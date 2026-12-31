## POSIX PTY host for the embedded terminal (ADR-019 T2): forkpty spawn,
## nonblocking master reads, resize ioctl, process-group kill. Layer 3
## (backends): the only place terminal processes exist; contracts/core/
## widgets only ever see opaque int32 handles and byte chunks. Windows uses
## the sibling ConPTY backend (pty_win32.nim); non-POSIX/non-Windows hosts
## get unavailable ops below.

when defined(linux) or defined(macosx) or defined(bsd):
  import std/[os, tables]
  import std/posix/posix
  import contracts/terminal_types

  proc execvp(file: cstring; argv: pointer): cint {.importc: "execvp", header: "<unistd.h>".}
  proc ioctl(fd: cint; request: culong; argp: pointer): cint {.importc: "ioctl", header: "<sys/ioctl.h>".}
  proc killpg(pgrp: Pid; sig: cint): cint {.importc: "killpg", header: "<signal.h>".}
  when defined(osx):
    proc variadicFcntl(fd: cint; cmd: cint): cint {.varargs, importc: "fcntl", sideEffect.}
    proc fcntl3(fd: cint; cmd: cint; arg: cint): cint {.inline.} =
      variadicFcntl(fd, cmd, arg)
  else:
    # std/posix.fcntl is `{.varargs.}` with two declared args. `nimony n`
    # monomorphizes importc stubs by C name, leaving the F_SETFL argument
    # unbound. One fixed-arity binding covers both calls on non-Apple POSIX.
    proc fcntl3(fd: cint; cmd: cint; arg: cint): cint {.
      importc: "fcntl", header: "<fcntl.h>", sideEffect.}
  const SIGHUP: cint = 1

  const
    # forkpty lives in libc since glibc 2.34 (libutil.so.1 is an empty compat
    # archive there, so dlsym would fail); macOS keeps it in libutil.
    LibUtil = when defined(macosx): "/usr/lib/libutil.dylib"
              else: "libc.so.6"
    TiocSwinsz: culong = when defined(macosx): 0x80087467'u64
                       else: 0x5413'u64

  type
    WinSize = object
      wsRow, wsCol, wsXpixel, wsYpixel: cushort
    PtyProc = object
      fd: cint
      pid: Pid
    PtyRegistry = ref object
      procs: Table[int32, PtyProc]
      nextId: int32

  proc cForkpty(amaster: ptr cint; slaveName: cstring; termp: pointer;
                winp: ptr WinSize): Pid {.importc: "forkpty", dynlib: LibUtil.}
  proc cSetenv(name, value: cstring; overwrite: cint): cint {.
    importc: "setenv", header: "<stdlib.h>".}

  proc resolveArgv(argv: openArray[string]): seq[string] =
    if argv.len > 0:
      result = @argv
    else:
      var shell = ""
      try:
        shell = getEnv("SHELL")
      except ErrorCode:
        shell = ""
      result = @[(if shell.len > 0: shell else: "/bin/sh")]

  proc reapNoHang(reg: PtyRegistry; id: int32): bool =
    ## True when the child has exited (reaped now or already).
    try:
      let p = reg.procs[id]
      var status: cint = 0
      let r = waitpid(p.pid, status, WNOHANG)
      result = r == p.pid
    except ErrorCode:
      result = false

  proc spawnPty(reg: PtyRegistry; argv: openArray[string]; cwd: string;
                cols, rows: int32): int32 =
    let resolved = resolveArgv(argv)
    if resolved.len == 0 or resolved[0].len == 0:
      return 0'i32
    var argvKeep: seq[string] = @[]
    var argvC: seq[cstring] = @[]
    for a in resolved:
      argvKeep.add(a)
      argvC.add(toCString(argvKeep[argvKeep.high]))
    argvC.add(cast[cstring](nil))
    var master: cint = -1
    var ws = WinSize(wsRow: cushort(clamp(rows, 1'i32, 1000'i32)),
                     wsCol: cushort(clamp(cols, 1'i32, 10000'i32)),
                     wsXpixel: 0'u16, wsYpixel: 0'u16)
    let pid = cForkpty(addr master, cast[cstring](nil), cast[pointer](nil), addr ws)
    if pid < 0:
      return 0'i32
    if pid == 0'i32: # child: slave is controlling tty on fd 0/1/2 (forkpty);
      # NOTE: `master` is only set in the parent, so it stays -1 here.
      discard cSetenv("TERM", "xterm-256color", 1)
      if cwd.len > 0:
        var cwdVar = cwd
        discard chdir(toCString(cwdVar))
      discard execvp(argvC[0], cast[pointer](addr argvC[0]))
      exitnow(127) # noreturn; execvp only returns on failure
    if master < 0:
      return 0'i32
    let flags = fcntl3(master, F_GETFL, 0'i32)
    discard fcntl3(master, F_SETFL, flags or O_NONBLOCK)
    inc reg.nextId
    reg.procs[reg.nextId] = PtyProc(fd: master, pid: pid)
    result = reg.nextId

  proc writePty(reg: PtyRegistry; id: int32; data: string) =
    try:
      if id notin reg.procs or data.len == 0:
        return
      let fd = reg.procs[id].fd
      if fd < 0:
        return
      var sent = 0
      var dataVar = data
      while sent < data.len:
        let n = write(fd, addr toOpenArray(dataVar, sent, dataVar.high)[0], data.len - sent)
        if n <= 0:
          break
        sent += int(n)
    except ErrorCode:
      discard

  proc resizePty(reg: PtyRegistry; id: int32; cols, rows: int32) =
    try:
      if id notin reg.procs:
        return
      let fd = reg.procs[id].fd
      if fd < 0:
        return
      var ws = WinSize(wsRow: cushort(clamp(rows, 1'i32, 1000'i32)),
                       wsCol: cushort(clamp(cols, 1'i32, 10000'i32)),
                       wsXpixel: 0'u16, wsYpixel: 0'u16)
      discard ioctl(fd, TiocSwinsz, addr ws)
    except ErrorCode:
      discard

  proc killPty(reg: PtyRegistry; id: int32) =
    try:
      if id notin reg.procs:
        return
      let p = reg.procs[id]
      discard killpg(p.pid, SIGHUP)
      var status: cint = 0
      discard waitpid(p.pid, status, 0'i32)
      if p.fd >= 0:
        discard close(p.fd)
      reg.procs.del(id)
    except ErrorCode:
      discard

  proc pollPty(reg: PtyRegistry): seq[PtyDataChunk] =
    result = @[]
    try:
      var deadIds: seq[int32] = @[]
      var ids: seq[int32] = @[]
      for id in keys(uncheckedBorrow(reg.procs)):
        ids.add(id)
      for id in ids:
        if id notin reg.procs: continue
        let p = reg.procs[id]
        if p.fd < 0:
          if reg.reapNoHang(id):
            deadIds.add(id)
          continue
        var pfd = PollFd(fd: p.fd, events: POLLIN)
        if poll(addr pfd, 1, 0) <= 0:
          continue
        var outData = ""
        var buf = newString(65536)
        while outData.len < 256 * 1024:
          let n = read(p.fd, addr toOpenArray(buf, 0, buf.high)[0], buf.len)
          if n > 0:
            outData.add(buf[0 ..< int(n)])
            continue
          if n == 0 or (pfd.revents and POLLHUP) != 0'i16:
            # Slave side closed (all writers gone): drain done, mark dead.
            buf.setLen(0)
            break
          break # EAGAIN
        if outData.len > 0:
          result.add((id: id, data: outData))
        if pfd.revents != 0'i16 and (pfd.revents and (POLLHUP or POLLERR)) != 0'i16:
          let kept = reg.procs[id]
          discard close(kept.fd)
          var updated = kept
          updated.fd = -1
          reg.procs[id] = updated
          if reg.reapNoHang(id):
            deadIds.add(id)
      for id in deadIds:
        result.add((id: id, data: ""))
        reg.procs.del(id)
    except ErrorCode:
      discard
  proc makePtyOps*(): TerminalPtyOps =
    ## POSIX PTY ops (forkpty). Closures capture one registry; no threadvars.
    let reg = PtyRegistry(procs: initTable[int32, PtyProc](), nextId: 0'i32)
    result = TerminalPtyOps(
      spawn: proc (argv: openArray[string]; cwd: string;
                   cols, rows: int32): int32 {.closure, gcsafe, raises: [].} =
        try: return reg.spawnPty(argv, cwd, cols, rows)
        except ErrorCode: return 0'i32,
      write: proc (id: int32; data: string) {.closure, gcsafe, raises: [].} =
        try: reg.writePty(id, data)
        except ErrorCode: discard,
      resize: proc (id: int32; cols, rows: int32) {.closure, gcsafe, raises: [].} =
        try: reg.resizePty(id, cols, rows)
        except ErrorCode: discard,
      kill: proc (id: int32) {.closure, gcsafe, raises: [].} =
        try: reg.killPty(id)
        except ErrorCode: discard,
      poll: proc (): seq[PtyDataChunk] {.closure, gcsafe, raises: [].} =
        try: return reg.pollPty()
        except ErrorCode: return @[]
    )

else:
  import contracts/terminal_types

  proc makePtyOps*(): TerminalPtyOps =
    ## No POSIX PTY on this OS (Windows uses pty_win32 ConPTY):
    ## all procs nil -> widgets render the unavailable state.
    TerminalPtyOps()
