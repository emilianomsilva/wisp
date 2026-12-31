## Runtime resource measurements for benchmarks: startup timings, binary size,
## live RSS/peak RSS (/proc/self/status), and VRAM estimates.
## Layer 4 (app): stdlib + os file reads only.

import std/[os, syncio, strutils]

type
  StartupMetrics* = object
    bootMs*: float32
    platformMs*: float32
    rendererMs*: float32
    firstFrameMs*: float32
    totalMs*: float32

proc readProcKb(key: string): int64 =
  ## Reads a "VmRSS:" / "VmHWM:" style value from /proc/self/status (Linux).
  result = 0
  let p = "/proc/self/status"
  if not fileExists(p): return
  try:
    for line in readFile(p).splitLines():
      if line.startsWith(key):
        let parts = line.split()
        for i in 1 ..< parts.len:
          try:
            return int64(parseInt(parts[i]))
          except ErrorCode:
            discard
  except ErrorCode:
    result = 0

when defined(windows):
  type
    WinProcessMemoryCounters = object
      cb: uint32
      pageFaultCount: uint32
      peakWorkingSetSize: csize_t
      workingSetSize: csize_t
      quotaPeakPagedPoolUsage: csize_t
      quotaPagedPoolUsage: csize_t
      quotaPeakNonPagedPoolUsage: csize_t
      quotaNonPagedPoolUsage: csize_t
      pagefileUsage: csize_t
      peakPagefileUsage: csize_t

  proc winGetCurrentProcess(): pointer {.
    importc: "GetCurrentProcess", stdcall, dynlib: "kernel32.dll".}
  proc winGetProcessMemoryInfo(hProcess: pointer;
                               counters: ptr WinProcessMemoryCounters;
                               cb: uint32): cint {.
    importc: "GetProcessMemoryInfo", stdcall, dynlib: "psapi.dll".}

  proc readWinMemoryKb(peak: bool): int64 =
    result = 0'i64
    var pmc = WinProcessMemoryCounters(cb: uint32(sizeof(WinProcessMemoryCounters)),
      pageFaultCount: 0'u32, peakWorkingSetSize: csize_t(0),
      workingSetSize: csize_t(0), quotaPeakPagedPoolUsage: csize_t(0),
      quotaPagedPoolUsage: csize_t(0), quotaPeakNonPagedPoolUsage: csize_t(0),
      quotaNonPagedPoolUsage: csize_t(0), pagefileUsage: csize_t(0),
      peakPagefileUsage: csize_t(0))
    if winGetProcessMemoryInfo(winGetCurrentProcess(), addr pmc,
                               uint32(sizeof(WinProcessMemoryCounters))) != 0:
      let bytes = if peak: uint64(pmc.peakWorkingSetSize)
                  else: uint64(pmc.workingSetSize)
      result = int64(bytes div 1024'u64)

proc currentRssKb*(): int64 =
  when defined(windows): readWinMemoryKb(false)
  else: readProcKb("VmRSS:")

proc peakRssKb*(): int64 =
  when defined(windows): readWinMemoryKb(true)
  else: readProcKb("VmHWM:")

proc binarySizeBytes*(path = ""): int64 {.raises.} =
  let target = if path.len > 0: path else: getAppFilename()
  if target.len == 0 or not fileExists(target): return 0
  int64(getFileSize(target))

proc fmtB(n: int64): string =
  if n <= 0: result = "n/a"
  elif n >= 1024'i64 * 1024'i64: result = $(n div (1024'i64 * 1024'i64)) & " MB"
  elif n >= 1024'i64: result = $(n div 1024'i64) & " KB"
  else: result = $n & " B"

proc formatBytes*(n: int64): string = fmtB(n)

proc msBetween*(startTicks, endTicks: int64): float32 =
  float32(endTicks - startTicks) / 1.0e6'f32

proc formatStartup*(s: StartupMetrics): string =
  "startup=" & $int(s.totalMs * 1000.0'f32) & " us (boot=" &
  $int(s.bootMs * 1000.0'f32) & " us platform=" &
  $int(s.platformMs * 1000.0'f32) & " us renderer=" &
  $int(s.rendererMs * 1000.0'f32) & " us firstFrame=" &
  $int(s.firstFrameMs * 1000.0'f32) & " us)"

when defined(linux):
  proc cMadvise(baseAddr: pointer; length: csize_t; advice: cint): cint
    {.importc: "madvise", header: "<sys/mman.h>".}
  proc parseHexU(s: string): uint =
    var v = 0'u
    for c in s:
      v = v shl 4
      if c >= '0' and c <= '9': v += uint(ord(c) - ord('0'))
      elif c >= 'a' and c <= 'f': v += uint(ord(c) - ord('a') + 10)
      elif c >= 'A' and c <= 'F': v += uint(ord(c) - ord('A') + 10)
    result = v
  proc parseDecI(s: string): int64 =
    var v = 0'i64
    for c in s:
      if c >= '0' and c <= '9': v = v * 10'i64 + int64(ord(c) - ord('0'))
    result = v
  proc dropCleanMapping(path, perms: string; startA, endA: uint;
                        privDirty, privClean: int64): int64 =
    result = 0
    if path.len == 0 or path[0] != '/': return
    if perms.len < 2 or perms[0] != 'r' or perms[1] == 'w': return
    if privDirty != 0 or privClean != 0: return
    let len = endA - startA
    if len == 0: return
    if cMadvise(cast[pointer](startA), csize_t(len), 4) == 0:
      result = int64(len)
  proc dropCleanSharedLibPages(): int64 =
    ## Drops clean, read-only, file-backed pages of mapped shared libraries
    ## (MADV_DONTNEED). Unused vendor/driver code (e.g. LLVM for hardware
    ## drivers) leaves RSS immediately; pages actually needed refault from
    ## the OS page cache on demand. Private/COW pages are never touched.
    result = 0
    try:
      let txt = readFile("/proc/self/smaps")
      var startA = 0'u
      var endA = 0'u
      var perms = ""
      var path = ""
      var privDirty = 0'i64
      var privClean = 0'i64
      var valid = false
      for line in txt.splitLines():
        let toks = line.splitWhitespace()
        if toks.len == 0: continue
        if toks[0] == "Private_Dirty:":
          if toks.len > 1: privDirty = parseDecI(toks[1])
          continue
        if toks[0] == "Private_Clean:":
          if toks.len > 1: privClean = parseDecI(toks[1])
          continue
        if toks.len >= 5 and toks[1].len == 4:
          let dash = toks[0].find('-')
          if dash > 0:
            if valid:
              result += dropCleanMapping(path, perms, startA, endA, privDirty, privClean)
            startA = parseHexU(toks[0][0 ..< dash])
            endA = parseHexU(toks[0][dash + 1 .. ^1])
            perms = toks[1]
            path = if toks.len > 5: toks[5] else: ""
            privDirty = 0'i64; privClean = 0'i64; valid = true
      if valid:
        result += dropCleanMapping(path, perms, startA, endA, privDirty, privClean)
    except ErrorCode: discard

proc reclaimHeapMemory*(): int64 =
  ## Runs yrc cycle collection and returns freed allocator pages to the OS.
  ## Cheap enough for idle/idle-after-rebuild use; no shared-lib trimming.
  GC_fullCollect()
  result = int64(releaseFreePages())

proc trimRuntimeMemory*(): int64 =
  ## Reclaims transient allocator pages (Nimony yrc heap) and, on Linux,
  ## advises away unreferenced clean shared-library pages. Safe to call after
  ## startup/first frame; returns an approximate byte count reclaimed/advised.
  result = reclaimHeapMemory()
  when defined(linux):
    result += dropCleanSharedLibPages()
  result += reclaimHeapMemory()
