## Native TUI terminal platform (POSIX termios raw mode + ANSI output).
## Full key decoding, SGR mouse, pending-sequence buffering and diff-present.
## Layer 3 (backends): imports contracts/* and std/* ONLY.

import std/[math, monotimes, os, strutils]
import contracts/[events, nodes, os_types, style]

when defined(linux) or defined(bsd) or defined(macosx):
  import std/posix/posix

  type
    Termios = object
      c_iflag, c_oflag, c_cflag, c_lflag: uint32
      c_line: uint8
      c_cc: array[32, uint8]
      c_ispeed, c_ospeed: uint32
    WinSize = object
      wsRow, wsCol, wsXpixel, wsYpixel: cushort

  proc tcgetattr(fd: cint; t: pointer): cint {.importc: "tcgetattr", header: "<termios.h>".}
  proc tcsetattr(fd, action: cint; t: pointer): cint {.importc: "tcsetattr", header: "<termios.h>".}
  proc ioctl(fd: cint; request: culong; argp: pointer): cint {.importc: "ioctl", header: "<sys/ioctl.h>".}

  const
    Tcsanow = 0.cint
    Icanon = 0x2'u32
    Echo = 0x8'u32
    Isig = 0x1'u32
    Iexten = 0x8000'u32
    Ixon = 0x400'u32
    Icrnl = 0x100'u32
    Vtime = 5
    Vmin = 6
    TiocGwinsz: culong = when defined(macosx): 0x40087468'u64 else: 0x5413'u64

  type
    TuiPlatform* = ref object
      cols*, rows*: int32
      orig: Termios
      rawActive*: bool
      quitRequested*: bool
      pending: string
      lastNs: int64

  proc terminalSize(): tuple[cols, rows: int32] =
    var ws = WinSize(wsRow: 0'u16, wsCol: 0'u16, wsXpixel: 0'u16, wsYpixel: 0'u16)
    if ioctl(1.cint, TiocGwinsz, addr ws) == 0 and ws.wsCol > 0'u16 and ws.wsRow > 0'u16:
      return (int32(ws.wsCol), int32(ws.wsRow))
    proc parseDim(s: string; fallback: int32): int32 =
      var v = 0'i32
      var got = false
      for ch in s.strip():
        if ch in {'0'..'9'}:
          v = v * 10'i32 + int32(ord(ch) - ord('0'))
          got = true
        else: return fallback
      if got: max(8'i32, v) else: fallback
    let c = getEnv("COLUMNS")
    let r = getEnv("LINES")
    if c.len > 0 and r.len > 0:
      return (max(20'i32, parseDim(c, 100'i32)), max(8'i32, parseDim(r, 30'i32)))
    (100'i32, 30'i32)

  proc writeAll(fd: cint; s: string) =
    var off = 0
    var sv = s
    let base = cast[pointer](toCString(sv))
    while off < s.len:
      let p = cast[pointer](cast[uint](base) + uint(off))
      let n = write(fd, p, s.len - off)
      if n <= 0: break
      off += int(n)

  proc initTuiPlatform*(): TuiPlatform {.raises.} =
    let sz = terminalSize()
    result = TuiPlatform(cols: sz.cols, rows: sz.rows, rawActive: false,
                         quitRequested: false, pending: "",
                         lastNs: getMonoTime().ticks)
    if tcgetattr(0.cint, cast[pointer](addr result.orig)) == 0:
      var raw = result.orig
      raw.c_lflag = raw.c_lflag and not (Icanon or Echo or Isig or Iexten)
      raw.c_iflag = raw.c_iflag and not (Ixon or Icrnl)
      raw.c_cc[Vmin] = 0'u8
      raw.c_cc[Vtime] = 0'u8
      if tcsetattr(0.cint, Tcsanow, cast[pointer](addr raw)) == 0:
        result.rawActive = true
    ## Alternate screen, hidden cursor, SGR mouse reporting, clear + home.
    writeAll(1.cint, "\e[?1049h\e[?25l\e[?1000h\e[?1006h\e[2J\e[H")

  proc destroy*(p: TuiPlatform) =
    if p == nil: return
    writeAll(1.cint, "\e[?1006l\e[?1000l\e[0m\e[?25h\e[?1049l")
    if p.rawActive:
      discard tcsetattr(0.cint, Tcsanow, cast[pointer](addr p.orig))
      p.rawActive = false

  proc getSizes*(p: TuiPlatform): tuple[logicalW, logicalH, drawableW, drawableH: int32] =
    let sz = terminalSize()
    p.cols = sz.cols; p.rows = sz.rows
    let lw = max(20'i32, p.cols * 8'i32)
    let lh = max(8'i32, p.rows * 16'i32)
    (lw, lh, lw, lh)

  proc present*(p: TuiPlatform; ansi: string) =
    if p != nil and ansi.len > 0: writeAll(1.cint, ansi)

  proc readMore(data: var string) =
    var buf = newString(256)
    let n = read(0.cint, addr toOpenArray(buf, 0, buf.high)[0], 256)
    if n > 0:
      data.add(buf[0 ..< n])

  proc parseMouse(body: string; b, x, y: var int): bool =
    if body.len < 2 or body[0] != '<': return false
    var vals: array[3, int] = [0, 0, 0]
    var count = 0
    var i = 1
    while i < body.len and count < 3:
      if body[i] in {'0'..'9'}:
        var v = 0
        while i < body.len and body[i] in {'0'..'9'}:
          v = v * 10 + int(ord(body[i]) - ord('0'))
          inc i
        vals[count] = v
        inc count
      elif body[i] == ';':
        inc i
      else:
        break
    if count < 3: return false
    b = vals[0]; x = vals[1]; y = vals[2]
    true

  proc applyMods(body: string; ev: var TextInputEvent) =
    let semi = body.find(';')
    if semi < 0 or semi + 1 >= body.len: return
    var i = semi + 1
    var modv = 0
    while i < body.len and body[i] in {'0'..'9'}:
      modv = modv * 10 + int(ord(body[i]) - ord('0'))
      inc i
    if modv > 0:
      let m = modv - 1
      ev.shiftDown = (m and 1) != 0
      ev.altDown = (m and 2) != 0
      ev.ctrlDown = (m and 4) != 0
      ev.superDown = (m and 8) != 0

  proc firstParam(body: string): int =
    var v = 0
    var got = false
    for ch in body:
      if ch in {'0'..'9'}:
        v = v * 10 + int(ord(ch) - ord('0')); got = true
      elif ch == ';': break
      else: break
    if got: v else: 0

  proc utf8Len(b0: uint8): int =
    if b0 < 0x80'u8: 1
    elif (b0 and 0xE0'u8) == 0xC0'u8: 2
    elif (b0 and 0xF0'u8) == 0xE0'u8: 3
    elif (b0 and 0xF8'u8) == 0xF0'u8: 4
    else: 1

  proc parseTuiInput*(data: string; ev: var TextInputEvent; input: var UiInputState;
                      quitReq: var bool; consumed: var int): bool =
    ## Parses one key/mouse event; false when an escape sequence is incomplete.
    consumed = 0
    if data.len == 0: return false
    let b0 = uint8(data[0])
    if b0 == 27'u8:
      if data.len == 1:
        consumed = 1; ev.keyAction = kaEscape; return true
      let b1 = uint8(data[1])
      if b1 == '['.uint8 or b1 == 'O'.uint8:
        if data.len < 3: return false
        var idx = 2
        while idx < data.len:
          let c = uint8(data[idx])
          if c >= 0x40'u8 and c <= 0x7E'u8: break
          inc idx
        if idx >= data.len: return false
        let final = char(uint8(data[idx]))
        let body = if idx > 2: data[2 ..< idx] else: ""
        consumed = idx + 1
        if b1 == '['.uint8:
          case final
          of 'A': ev.keyAction = kaUp; applyMods(body, ev)
          of 'B': ev.keyAction = kaDown; applyMods(body, ev)
          of 'C': ev.keyAction = kaRight; applyMods(body, ev)
          of 'D': ev.keyAction = kaLeft; applyMods(body, ev)
          of 'H': ev.keyAction = kaHome; applyMods(body, ev)
          of 'F': ev.keyAction = kaEnd; applyMods(body, ev)
          of 'Z': ev.keyAction = kaTab; ev.shiftDown = true
          of '~':
            let p0 = firstParam(body)
            case p0
            of 1, 7: ev.keyAction = kaHome
            of 4, 8: ev.keyAction = kaEnd
            of 2: ev.keyAction = kaInsert
            of 3: ev.keyAction = kaDelete
            of 5: ev.keyAction = kaPageUp
            of 6: ev.keyAction = kaPageDown
            else: ev.keyAction = kaNone
            applyMods(body, ev)
          of 'M', 'm':
            var mb = 0; var mx = 0; var my = 0
            if parseMouse(body, mb, mx, my):
              input.mouseX = float32(max(1, mx) - 1) * 8.0'f32 + 4.0'f32
              input.mouseY = float32(max(1, my) - 1) * 16.0'f32 + 8.0'f32
              if final == 'M':
                if (mb and 64) != 0:
                  if (mb and 1) != 0: input.wheelDeltaY = -1.0'f32
                  else: input.wheelDeltaY = 1.0'f32
                elif (mb and 32) == 0:
                  input.mouseJustPressed = true
                  input.mouseDown = true
                  let btn = mb and 3
                  if btn == 1: input.middleMouseDown = true
                  elif btn == 2: input.rightMouseDown = true
              else:
                input.mouseJustReleased = true
                input.mouseDown = false
            else:
              ev.keyAction = kaNone
          of 'I', 'O': ev.keyAction = kaNone
          else: ev.keyAction = kaNone
        else:
          case final
          of 'A': ev.keyAction = kaUp
          of 'B': ev.keyAction = kaDown
          of 'C': ev.keyAction = kaRight
          of 'D': ev.keyAction = kaLeft
          of 'H': ev.keyAction = kaHome
          of 'F': ev.keyAction = kaEnd
          else: ev.keyAction = kaNone
        return true
      if b1 >= 32'u8:
        let need = utf8Len(b1)
        if data.len < 1 + need: return false
        ev.altDown = true
        ev.textInput = data[1 ..< 1 + need]
        consumed = 1 + need
        return true
      consumed = 1
      ev.keyAction = kaEscape
      return true
    if b0 == 3'u8:
      quitReq = true; ev.keyAction = kaEscape; consumed = 1; return true
    if b0 == 9'u8:
      consumed = 1; ev.keyAction = kaTab; return true
    if b0 == 10'u8 or b0 == 13'u8:
      consumed = 1; ev.keyAction = kaEnter; return true
    if b0 == 127'u8 or b0 == 8'u8:
      consumed = 1; ev.keyAction = kaBackspace; return true
    if b0 == 1'u8:
      consumed = 1; ev.keyAction = kaSelectAll; return true
    if b0 == 22'u8:
      consumed = 1; ev.keyAction = kaPaste; return true
    if b0 == 24'u8:
      consumed = 1; ev.keyAction = kaCut; return true
    if b0 == 25'u8:
      consumed = 1; ev.keyAction = kaRedo; return true
    if b0 == 26'u8:
      consumed = 1; ev.keyAction = kaUndo; return true
    if b0 < 32'u8:
      consumed = 1; ev.keyAction = kaNone; return true
    let need = utf8Len(b0)
    if data.len < need: return false
    ev.textInput = data[0 ..< need]
    consumed = need
    true

  proc pollEvents*(p: TuiPlatform; timeoutMs: int32; input: var UiInputState;
                   keyEv: var TextInputEvent; dt: var float32; hadInput: var bool): bool =
    input.mouseJustPressed = false; input.mouseJustReleased = false
    input.wheelDeltaY = 0.0'f32; input.wheelDeltaX = 0.0'f32
    input.rightMouseDown = false; input.middleMouseDown = false
    keyEv = TextInputEvent(); hadInput = false
    var data = p.pending
    p.pending = ""
    var pfd = PollFd(fd: 0.cint, events: POLLIN)
    var waitMs = if data.len > 0: 0.cint else: cint(timeoutMs)
    var ready = poll(addr pfd, 1, waitMs)
    if ready > 0 and (pfd.revents and POLLIN) != 0'i16:
      readMore(data)
    var consumed = 0
    var quitReq = false
    var parsed = false
    if data.len > 0:
      parsed = parseTuiInput(data, keyEv, input, quitReq, consumed)
      if not parsed:
        ## Give a split escape/UTF-8 sequence one short extra read to complete.
        if poll(addr pfd, 1, 12.cint) > 0 and (pfd.revents and POLLIN) != 0'i16:
          readMore(data)
          parsed = parseTuiInput(data, keyEv, input, quitReq, consumed)
      if not parsed:
        if uint8(data[0]) == 27'u8:
          keyEv.keyAction = kaEscape
          consumed = 1
        else:
          consumed = 1
        parsed = true
      if consumed > 0:
        if consumed < data.len: p.pending = data[consumed .. ^1]
        hadInput = true
    if quitReq: p.quitRequested = true
    let nowNs = getMonoTime().ticks
    dt = clamp(float32(nowNs - p.lastNs) / 1.0e9'f32, 0.0'f32, 0.1'f32)
    p.lastNs = nowNs
    result = not p.quitRequested

  proc syncCursor*(p: TuiPlatform; hoveredId: string; nodes: openArray[InteractiveNode]) =
    discard p; discard hoveredId; discard nodes

  proc syncIme*(p: TuiPlatform; focusedId: string; nodes: openArray[InteractiveNode]) =
    discard p; discard focusedId; discard nodes

  proc describeTuiBackend*(): string =
    "POSIX TUI backend (termios raw mode, SGR mouse, ANSI truecolor/256/16 diff cells)"

else:
  type TuiPlatform* = ref object
    cols*, rows*: int32
    rawActive*, quitRequested*: bool
  proc initTuiPlatform*(): TuiPlatform = TuiPlatform(cols: 100, rows: 30)
  proc destroy*(p: TuiPlatform) = discard p
  proc getSizes*(p: TuiPlatform): tuple[logicalW, logicalH, drawableW, drawableH: int32] =
    (p.cols * 8'i32, p.rows * 16'i32, p.cols * 8'i32, p.rows * 16'i32)
  proc present*(p: TuiPlatform; ansi: string) = discard p; discard ansi
  proc pollEvents*(p: TuiPlatform; timeoutMs: int32; input: var UiInputState;
                   keyEv: var TextInputEvent; dt: var float32; hadInput: var bool): bool =
    discard timeoutMs; discard input; discard keyEv; discard dt; discard hadInput; discard p; false
  proc syncCursor*(p: TuiPlatform; hoveredId: string; nodes: openArray[InteractiveNode]) =
    discard p; discard hoveredId; discard nodes
  proc syncIme*(p: TuiPlatform; focusedId: string; nodes: openArray[InteractiveNode]) =
    discard p; discard focusedId; discard nodes
  proc describeTuiBackend*(): string = "TUI backend unavailable on this target"
