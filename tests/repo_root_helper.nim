## Repository-root CWD helper for test runners and standalone test mains.
## Suites read fixtures/spec/locales via relative paths, so entry points
## normalize the process CWD before invoking any test code.

import std/[dirs, os, paths]

proc findRepoRoot*(): string {.raises.} =
  ## Walk upward from the current directory looking for wisp.nimble (or legacy wisp.nimble).
  var dir = os.getCurrentDir()
  while dir.len > 0:
    if fileExists(dir / "wisp.nimble") or fileExists(dir / "wisp.nimble"):
      return dir
    let parent = parentDir(dir)
    if parent == dir:
      break
    dir = parent
  raise IOError

proc ensureRepoRoot*() {.raises.} =
  ## Switch the process CWD to the repository root.
  setCurrentDir(path(findRepoRoot()))
