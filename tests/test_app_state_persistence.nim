## Default app UI-state persistence roundtrips for every headless app controller.
import std/[assertions, dirs, os, paths, strutils, syncio]
import contracts/[events, geometry, style]
import core/[interaction, text_input]
import widgets/widgets
import app/[demo_state, desk_state, hybrid_state, pipeline_state, runtime_state,
         showcase_state, studio_state, vault_state]
import ./repo_root_helper

proc fakeMeasure(text: string; fontSize: float32; fontWeight: int32;
                 mono: bool): float32 =
  discard fontWeight; discard mono
  float32(text.len) * fontSize * 0.5'f32

proc refreshFilter(app: var DemoApp; q: string) =
  app.screen.nodes[findNodeIndex(app.screen.nodes, "searchBox")].text = q
  app.applyFilter(resetScroll = true)

proc main() {.raises.} =
  ensureRepoRoot()
  let base = "/tmp/opencode/wisp_app_state_test"
  if dirExists(base): removeDir(path(base))
  putEnv("WISP_STATE_DIR", base)
  # --- runtime_state window + autosave helpers ---
  var ws = initAppState("test-window")
  discard stateTrackWindow(ws, 1440, 900)
  doAssert ws.dirty
  var savedNs = 0'i64
  maybeAutosaveState(ws, savedNs, 600_000_000'i64)
  doAssert not ws.dirty and savedNs == 600_000_000'i64
  let dims = stateWindowSize(initAppState("test-window"), 1100, 760, 800, 560)
  doAssert dims.w == 1440 and dims.h == 900
  # --- DemoApp ---
  let demoIr = readFile("build/main.ssir.json")
  let enJson = readFile("locales/en-US.json")
  let ptJson = readFile("locales/pt-BR.json")
  var demo = initDemoApp(demoIr, enJson, ptJson)
  demo.activeTab = dtFavorites
  demo.exportCounter = 7
  demo.i18n.activeLocale = "pt-BR"
  refreshFilter(demo, "ação")
  let demoSt = initAppState("test-demo-state")
  persistDemoState(demo, demoSt)
  saveState(demoSt)
  var demo2 = initDemoApp(demoIr, enJson, ptJson)
  restoreDemoState(demo2, initAppState("test-demo-state"))
  doAssert demo2.activeTab == dtFavorites
  doAssert demo2.exportCounter == 7
  doAssert demo2.i18n.activeLocale == "pt-BR"
  doAssert demo2.screen.nodes[findNodeIndex(demo2.screen.nodes, "searchBox")].text == "ação"
  # --- ShowcaseApp ---
  let scIr = readFile("build/showcase_phase9.ssir.json")
  let arJson = readFile("locales/ar-SA.json")
  var sc = initShowcaseApp(scIr, enJson, ptJson, arJson)
  sc.i18n.activeLocale = "pt-BR"
  sc.screen.nodes[findNodeIndex(sc.screen.nodes, "searchBox")].text = "über"
  sc.screen.nodes[findNodeIndex(sc.screen.nodes, "notesEditor")].text = "rascunho ✓"
  sc.applySearchFilter(resetScroll = true)
  let scSt = initAppState("test-showcase-state")
  persistShowcaseState(sc, scSt)
  saveState(scSt)
  var sc2 = initShowcaseApp(scIr, enJson, ptJson, arJson)
  restoreShowcaseState(sc2, initAppState("test-showcase-state"))
  doAssert sc2.i18n.activeLocale == "pt-BR"
  doAssert sc2.screen.nodes[findNodeIndex(sc2.screen.nodes, "searchBox")].text == "über"
  doAssert sc2.screen.nodes[findNodeIndex(sc2.screen.nodes, "notesEditor")].text == "rascunho ✓"
  # --- PipelineApp ---
  let pipeIr = readFile("build/cloud_pipeline_p10.ssir.json")
  var pipe = initPipelineApp(pipeIr, enJson)
  pipe.stage2Open = false; pipe.extraChipsShown = true; pipe.compactGrid = true
  pipe.activeChips["chipProd"] = true
  pipe.screen.nodes[findNodeIndex(pipe.screen.nodes, "pipelineSearch")].text = "rust"
  let pipeSt = initAppState("test-pipeline-state")
  persistPipelineState(pipe, pipeSt)
  saveState(pipeSt)
  var pipe2 = initPipelineApp(pipeIr, enJson)
  restorePipelineState(pipe2, initAppState("test-pipeline-state"), 1200.0'f32, 800.0'f32)
  doAssert not pipe2.stage2Open and pipe2.extraChipsShown and pipe2.compactGrid
  doAssert pipe2.activeChips.getOrDefault("chipProd", false)
  doAssert pipe2.screen.nodes[findNodeIndex(pipe2.screen.nodes, "pipelineSearch")].text == "rust"
  # --- HybridApp ---
  let hybIr = readFile("build/hybrid_widgets_p14.ssir.json")
  var hyb = initHybridApp(hybIr, demoIr, enJson, ptJson, fakeMeasure)
  hyb.useLight = true; hyb.showTerminal = true; hyb.onlyActive = true
  hyb.filterQuery = "ação"; hyb.formsNotes = "nota persistida"; hyb.formsPriority = 2'i32
  hyb.formsSlider = 75.0'f32; hyb.formsUrgent = true
  hyb.items.add(HybridItem(label: "Custom item", active: true))
  let hybSt = initAppState("test-hybrid-state")
  persistHybridState(hyb, hybSt)
  saveState(hybSt)
  var hyb2 = initHybridApp(hybIr, demoIr, enJson, ptJson, fakeMeasure)
  restoreHybridState(hyb2, initAppState("test-hybrid-state"), 1200.0'f32, 800.0'f32, fakeMeasure)
  doAssert hyb2.useLight and hyb2.showTerminal and hyb2.onlyActive and hyb2.formsUrgent
  doAssert hyb2.filterQuery == "ação" and hyb2.formsNotes == "nota persistida"
  doAssert hyb2.formsPriority == 2'i32 and hyb2.formsSlider == 75.0'f32
  doAssert hyb2.items.len == 7 and hyb2.items[6].label == "Custom item"
  doAssert hyb2.screen.nodes[findNodeIndex(hyb2.screen.nodes, "wFilterInput")].text == "ação"
  # --- DeskApp ---
  let deskIr = readFile("build/quant_desk_p12.ssir.json")
  var desk = initDeskApp(deskIr)
  desk.selectSymbol(2'i32)
  desk.toggleRiskAlert()
  desk.tickCount = 9'i32
  let deskSt = initAppState("test-desk-state")
  persistDeskState(desk, deskSt)
  saveState(deskSt)
  var desk2 = initDeskApp(deskIr)
  restoreDeskState(desk2, initAppState("test-desk-state"))
  doAssert desk2.symbolIdx == 2'i32 and desk2.riskAlert and desk2.tickCount == 9'i32
  # --- StudioApp ---
  let studioIr = readFile("build/studio_3d_table_p13.ssir.json")
  var studio = initStudioApp(studioIr)
  studio.autoOrbit = false; studio.wireframe = true; studio.useSphere = true
  studio.lightPct = 50.0'f32; studio.presetIdx = 1'i32; studio.orbitYaw = 1.2'f32
  let studioSt = initAppState("test-studio-state")
  persistStudioState(studio, studioSt)
  saveState(studioSt)
  var studio2 = initStudioApp(studioIr)
  restoreStudioState(studio2, initAppState("test-studio-state"))
  doAssert not studio2.autoOrbit and studio2.wireframe and studio2.useSphere
  doAssert studio2.lightPct == 50.0'f32 and studio2.presetIdx == 1'i32
  doAssert abs(studio2.orbitYaw - 1.2'f32) < 0.001'f32
  # --- VaultApp ---
  let vaultIr = readFile("build/media_vault_p11.ssir.json")
  var vault = initVaultApp(vaultIr, enJson)
  vault.ingestDroppedOrPickedPaths(@["/tmp/foo.png", "/tmp/bar.wav"], "OPENED")
  let vaultSt = initAppState("test-vault-state")
  persistVaultState(vault, vaultSt)
  saveState(vaultSt)
  var vault2 = initVaultApp(vaultIr, enJson)
  restoreVaultState(vault2, initAppState("test-vault-state"))
  doAssert vault2.droppedCount == 2 and vault2.importedAssets.len == 2
  doAssert vault2.allAssets[0].contains("foo.png")
  echo "test_app_state_persistence passed (7 app controllers + window helpers)."

when isMainModule:
  try: main()
  except ErrorCode: quit(1)
