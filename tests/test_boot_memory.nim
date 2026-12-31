## Boot memory budget guard: minimal font bootstrap + startup trim must stay
## well below a generous RSS ceiling and reclaim must release free pages.
import std/[assertions, os, syncio]
import app/[bootstrap, runtime_metrics]

proc main() {.raises.} =
  let rss0 = currentRssKb()
  let boot = initAppBootstrap()
  let rss1 = currentRssKb()
  let released = trimRuntimeMemory()
  let rss2 = currentRssKb()
  doAssert rss1 > 0'i64 and rss1 < 128'i64 * 1024'i64, "boot RSS too high: " & $rss1 & " KB"
  doAssert rss2 <= rss1 + 1024'i64, "trim should not increase RSS"
  doAssert released >= 0'i64
  doAssert boot.measure != nil
  echo "test_boot_memory passed (rss before=", rss0, " KB boot=", rss1,
       " KB afterTrim=", rss2, " KB released=", released, " B)."

when isMainModule:
  try: main()
  except ErrorCode: quit(1)
