## Phase 11 Zero-SDL2 Native OS Desktop App: AetherVault Media & Accessibility Studio (-nim).
## Layer 4 (app): wires pure-Nim platform_native (X11/GLX + Xdnd + Clipboard, 0% SDL2),
## OS file/folder/save dialogs, D-Bus accessibility announcement bridge (not an
## AT-SPI2 accessible tree), and the unified render_backend selector (OpenGL 3.3
## Core default, opt-in Vulkan via env).

import std/[dirs, monotimes, os, paths, syncio]
import contracts/[events, os_types]
import core/[animator, draw_builder, flex_solver]
import backends/[a11y_linux, os_services, platform_native, render_backend, render_vulkan]
import ./[bootstrap, runtime_metrics, runtime_state, vault_state]

const
  VaultIr = slurp("../../build/media_vault_p11.ssir.json")
  LocaleEn = slurp("../../locales/en-US.json")

proc handleOsDialogAction(app: var VaultApp; plat: NativePlatform; trayTitle: string) =
  let act = app.pendingAction
  app.pendingAction = poaNone
  case act
  of poaNone: discard
  of poaOpenFiles:
    let res = openFileDialog(FileDialogSpec(
      kind: fdOpenMultiple, title: "Open Media Assets",
      filters: @[FileFilterSpec(label: "All Assets", patterns: @["*"])]
    ))
    if res.accepted:
      app.ingestDroppedOrPickedPaths(res.paths, "OPENED")
      discard sendDesktopNotification(trayTitle, "Loaded " & $res.paths.len & " file(s)")
  of poaSelectFolder:
    let res = openFileDialog(FileDialogSpec(kind: fdSelectFolder, title: "Select Watch Folder"))
    if res.accepted and res.paths.len > 0:
      var found: seq[string] = @[]
      try:
        for kind, entry in walkDir(path(res.paths[0])):
          if kind == pcFile and found.len < 200: found.add($entry)
      except ErrorCode as e:
        app.syncA11yInspector("Folder read failed: " & $ord(e))
      if found.len > 0:
        app.ingestDroppedOrPickedPaths(found, "DIR")
      discard sendDesktopNotification(trayTitle, "Indexed " & $found.len & " files from " & res.paths[0])
  of poaSaveManifest:
    let res = openFileDialog(FileDialogSpec(
      kind: fdSaveFile, title: "Export Vault Manifest", defaultName: "vault_manifest.json"
    ))
    if res.accepted and res.paths.len > 0:
      try:
        writeFile(res.paths[0], app.buildManifestJson())
        discard sendDesktopNotification(trayTitle, "Saved manifest to " & res.paths[0])
        app.syncA11yInspector("Saved manifest")
      except ErrorCode as e:
        app.syncA11yInspector("Save failed: " & $ord(e))
  discard plat

proc runVaultApp() {.raises.} =
  let boot = initAppBootstrap()
  discard trimRuntimeMemory()
  let font = boot.font
  let measure = boot.measure
  var app = initVaultApp(VaultIr, LocaleEn)
  app.animator.reducedMotion = boot.appearance.reducedMotion
  registerAppIcons(app.screen)
  let st = initAppState("wisp-vault")
  let win = stateWindowSize(st, int32(app.screen.refW1), int32(app.screen.refH1),
                            480'i32, 520'i32)
  restoreVaultState(app, st)

  let plat = initNativePlatform(
    title = app.screen.title,
    width = win.w, height = win.h,
    minW = 480'i32, minH = 520'i32, hidden = false
  )
  defer: plat.destroy()

  let a11y = initA11yBridge()
  defer: a11y.destroy()
  let tray = buildVaultTraySpec()

  let renderer = initRenderBackend(plat, font)
  defer: renderer.destroy()
  renderer.registerImages(app.screen.images)
  discard trimRuntimeMemory()
  let vkLabel =
    if renderer.activeKind == gbVulkan:
      let vk = probeVulkanSupport()
      if vk.available: "Vulkan " & $vk.apiMajor & "." & $vk.apiMinor & ": " & vk.primaryGpuName
      else: "Vulkan 1.x"
    else: "OpenGL 3.3 Core"
  let a11yLabel = if a11y.atspiAvailable: "A11y Announcement Bridge (DBus)" else: "A11y Tree (Local Only)"
  app.setHardwareBadges("Display: " & plat.backendSummary, vkLabel, a11yLabel)
  a11y.publishA11ySnapshot(app.latestA11yTree, app.latestAnnouncement)

  let clipboard = makeClipboardOps(plat)
  var keyEv = TextInputEvent()
  var dt = 0.0'f32
  var hadInput = false
  var prevW = 0'i32; var prevH = 0'i32
  var prevA11yId = app.latestA11yTree.focusedId
  var prevAnnouncement = app.latestAnnouncement
  var needsRedraw = true
  var lastSaveNs = getMonoTime().ticks

  while true:
    maybeAutosaveState(st, lastSaveNs)
    let sizes = plat.getSizes()
    if sizes.logicalW != prevW or sizes.logicalH != prevH:
      prevW = sizes.logicalW; prevH = sizes.logicalH
      discard stateTrackWindow(st, sizes.logicalW, sizes.logicalH)
      resolveHybridLayout(app.screen, float32(sizes.logicalW), float32(sizes.logicalH))
      app.syncA11yInspector()
      needsRedraw = true

    if needsRedraw:
      buildFrameDrawCmds(app.screen, app.input, app.listRows, app.animator, app.overlays,
                         measure, app.cmds, float32(sizes.logicalW), float32(sizes.logicalH))
      renderer.renderFrame(plat, sizes.logicalW, sizes.logicalH, sizes.drawableW, sizes.drawableH,
                           app.screen.backgroundColor, app.cmds)
      needsRedraw = false

    let timeoutMs =
      if hasActiveAnimations(app.animator) or app.input.mouseDown: 8'i32
      elif app.input.focusedId.len > 0: 100'i32
      else: 500'i32
    if not plat.pollEvents(timeoutMs, app.input, keyEv, dt, hadInput):
      break

    let drops = plat.popDroppedFiles()
    if drops.len > 0:
      for d in drops: app.ingestDroppedOrPickedPaths(d.paths, "DROP")
      needsRedraw = true

    let stepped = stepVaultFrame(app, keyEv, clipboard, measure, dt)
    if app.pendingAction != poaNone:
      handleOsDialogAction(app, plat, tray.tooltip)
      needsRedraw = true

    if app.latestA11yTree.focusedId != prevA11yId or app.latestAnnouncement != prevAnnouncement:
      prevA11yId = app.latestA11yTree.focusedId
      prevAnnouncement = app.latestAnnouncement
      a11y.publishA11ySnapshot(app.latestA11yTree, app.latestAnnouncement)

    plat.syncCursor(app.input.hoveredId, app.screen.nodes)
    plat.syncIme(app.input.focusedId, app.screen.nodes)
    if hadInput or stepped:
      persistVaultState(app, st)
      needsRedraw = true
  let fin = plat.getSizes()
  discard stateTrackWindow(st, fin.logicalW, fin.logicalH)
  persistVaultState(app, st)
  saveState(st)

when isMainModule:
  try:
    runVaultApp()
  except ErrorCode:
    quit(1)
