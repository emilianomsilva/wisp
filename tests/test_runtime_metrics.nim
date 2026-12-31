## Runtime metrics test: binary size, RSS/peak RSS, formatting helpers.
import std/[assertions, strutils, syncio]
import app/runtime_metrics

proc main() {.raises.} =
  let bin = binarySizeBytes()
  doAssert bin > 0'i64, "binary size should be readable"
  doAssert formatBytes(0'i64) == "n/a"
  doAssert formatBytes(2048'i64) == "2 KB"
  doAssert formatBytes(3'i64 * 1024'i64 * 1024'i64) == "3 MB"
  let rss = currentRssKb()
  let peak = peakRssKb()
  doAssert rss > 0'i64 and peak >= rss
  let st = StartupMetrics(bootMs: 12.5'f32, platformMs: 20.0'f32,
                          rendererMs: 5.0'f32, firstFrameMs: 30.0'f32,
                          totalMs: 67.5'f32)
  let s = formatStartup(st)
  doAssert s.find("67500 us") >= 0 and s.find("boot=12500 us") >= 0
  let trimmed = trimRuntimeMemory()
  doAssert trimmed >= 0'i64
  echo "test_runtime_metrics passed (binary=", formatBytes(bin), " rss=", rss,
       " KB peak=", peak, " KB)."

when isMainModule:
  try: main()
  except ErrorCode: quit(1)
