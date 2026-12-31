## wisp_showcase — Flagship single-window showcase for the wisp GUI library.
## Designed for clean GitHub screenshots, low memory (single-tab mount), and
## near-zero idle CPU. Uses a warm flame accent palette matching assets/wisp.svg.

import std/[monotimes, os, strutils, syncio, tables]
import contracts/[draw_cmd, events, geometry, i18n_types, nodes, scene_types, style,
                  terminal_types, typography_types, widget_types]
import core/[animator, draw_builder, frame_step, gesture_recognizers, icon_fallback,
             interaction, mesh3d_forms, overlay, scene3d]
import backends/[font_stb, platform_native, render_backend, render_gl]
import widgets/widgets
when not defined(wispTiny):
  import wisp_lucide_icons
import ./[bootstrap, native_popup_host, runtime_metrics, runtime_state, showcase_3d_ext,
         showcase_frame_ext, showcase_editor_panel, showcase_kit_panels, showcase_bench,
         wisp_runtime]

const
  TabLabels = ["Overview", "Kit & Widgets", "Forms & Text", "Layout & Data",
               "2D Scene", "3D Scene", "TUI Panel", "Themes & Tweaks",
               "Motion & Overlays", "Benchmarks", "Terminal", "Markdown / Typst"]
  TabSubtitles = [
    "Comprehensive single-window showcase: kit, themes, 2D/3D, TUI, terminal and benchmarks",
    "All kit widgets: forms, feedback, data, charts, code, markdown, navigation and chrome",
    "Rune-safe UTF-8 inputs, toggles, sliders, and styled rich typography",
    "Constraint layout, baseline alignment, wrap rows, stacks, and accordions",
    "Centralized 2D vector scene graph with rotation, polygons, paths and animation",
    "Centralized 3D lit scene with shadows, terrain, torus, helix and beacons",
    "Terminal-cell TUI preview rendered through the shared kit pipeline",
    "17 FOSS theme packs plus live token tweaks (compact, radius, spacing, border)",
    "On-demand animations, smooth switchers, dialogs, sheets, and popups",
    "Headless timings for layout, draw, TUI, CPU raster, scenes and themes",
    "Embedded POSIX/Win32 PTY terminal with selection and scrollback",
    "Native rich Markdown/Typst editor with live preview and IDE theme packs"
  ]
  TabKit = 1'i32
  TabForms = 2'i32
  TabData = 3'i32
  Tab2d = 4'i32
  Tab3d = 5'i32
  TabTui = 6'i32
  TabThemes = 7'i32
  TabMotion = 8'i32
  TabBench = 9'i32
  TabTerminal = 10'i32
  TabEditor = 11'i32

type
  WispShowcase = ref object
    screen: ScreenIR
    retained: RetainedStateStore
    input: UiInputState
    events: seq[UiEvent]
    cmds: seq[DrawCmd]
    animator: AnimatorState
    overlays: OverlayState
    router: WidgetEventRouter
    tracker: GestureTracker
    layoutRects: Table[string, Rect]
    termOps: TerminalPtyOps
    termHosts: Table[string, TerminalHost]
    docHosts: Table[string, DocViewHost]
    currentTree: Widget
    tab: int32
    prevTab: int32
    useLight: bool
    prevLight: bool
    counter: int32
    segIdx: int32
    checked: bool
    switched: bool
    sliderVal: float32
    expanded: bool
    animOn: bool
    showDialog: bool
    showSheet: bool
    showPopup: bool
    animCtrl: AnimationController
    orbitYaw: float32
    anim3d: bool
    waveMesh: BuiltMeshData
    statusText: string
    backendName: string
    fpsSmooth: float32
    isMaximized: bool
    wantMin: bool
    wantMaxToggle: bool
    wantClose: bool
    popupHost: NativePopupHost
    themesJson: string
    themeCache: ThemeData
    themeCacheEnv: string
    themeCacheFamily: string
    themeCacheJson: string
    themeCacheLight: bool
    themeCacheValid: bool
    kitState: ShowcaseKitState
    font: FontEngine
    measure: TextMeasurer
    state: nil AppState
    lastW, lastH: int32
    frames, rebuilds, presents, drawCmdTotal: int64

const
  ShowcaseThemesJson = slurp("../../assets/wisp_themes.json")

proc wispDarkTheme(jsonText = ShowcaseThemesJson): ThemeData =
  ## Obsidian Flame palette matching assets/wisp.svg — parsed from strict JSON schema.
  parseThemeFromJson(jsonText, defaultDarkTheme())

proc wispLightTheme(jsonText = ShowcaseThemesJson): ThemeData =
  ## Porcelain Flame light palette — parsed from strict JSON schema.
  parseThemeFromJson(jsonText, defaultLightTheme(), useLightKey = true)

proc themeOf(app: WispShowcase): ThemeData =
  let envName = envThemeName()
  let fam = if app.kitState != nil: app.kitState.themeFamily else: ""
  if not app.themeCacheValid or app.themeCacheEnv != envName or
     app.themeCacheFamily != fam or app.themeCacheJson != app.themesJson or
     app.themeCacheLight != app.useLight:
    var base: ThemeData
    if envName.len > 0:
      base = themeByName(envName, app.useLight)
    else:
      let js = if app.themesJson.len > 0: app.themesJson else: ShowcaseThemesJson
      base = if app.useLight: wispLightTheme(js) else: wispDarkTheme(js)
    app.themeCache = base
    app.themeCacheEnv = envName
    app.themeCacheFamily = fam
    app.themeCacheJson = app.themesJson
    app.themeCacheLight = app.useLight
    app.themeCacheValid = true
  showcaseTheme(app.kitState, app.themeCache, app.useLight)

proc syncShowcaseState(app: WispShowcase) =
  let st = app.state
  if st == nil: return
  st.stateSetInt("ui.tab", int64(app.tab))
  st.stateSetBool("theme.light", app.useLight)
  if app.kitState != nil:
    st.stateSet("theme.pack", app.kitState.themeFamily)
    st.stateSetBool("theme.compact", app.kitState.compact)
    st.stateSetFloat("theme.radius", app.kitState.radiusOverride)
    st.stateSetFloat("theme.spacing", app.kitState.spacingOverride)
    st.stateSetFloat("theme.border", app.kitState.borderOverride)
    st.stateSetInt("tui.page", int64(app.kitState.page))
    st.stateSetBool("tui.truecolor", app.kitState.tuiTruecolor)
    st.stateSet("editor.draft", app.kitState.edText)
    st.stateSet("editor.path", app.kitState.edPath)
    st.stateSet("editor.mode", if app.kitState.edMode == 1'i32: "typst" else: "markdown")
    st.stateSetBool("editor.preview", app.kitState.edPreviewOpen)
    st.stateSetBool("editor.dirty", app.kitState.edDirty)
    st.stateSet("editor.find", app.kitState.edFind)
    st.stateSet("editor.replace", app.kitState.edReplace)
  if app.lastW > 0'i32 and app.lastH > 0'i32:
    st.stateSetInt("window.width", int64(app.lastW))
    st.stateSetInt("window.height", int64(app.lastH))

proc surfaceCard(id: string; th: ThemeData; body: seq[Widget];
                 pad = -1.0'f32; gap = -1.0'f32; bg = Color()): Widget =
  let fill = if bg.a > 0'u8: bg else: th.bgSurface
  let p = if pad >= 0.0'f32: pad else: th.spacingMd + th.spacingXs
  let g = if gap >= 0.0'f32: gap else: th.spacingSm + th.spacingXs
  container(
    id = id, bg = fill, border = th.border, borderWidth = th.borderWidth,
    radius = th.radiusLg, padding = padAll(p), theme = th,
    child = column(id = id & ":col", gap = g, children = body)
  )

proc cardHeader(id, title, subtitle: string; th: ThemeData): Widget =
  column(id = id, gap = th.spacingXs, children = @[
    text(id = id & ":t", text = title, fontSize = th.fontSizeLg,
         fontWeight = th.fontWeightBold, color = th.textMain, theme = th),
    text(id = id & ":s", text = subtitle, fontSize = th.fontSizeSm,
         fontWeight = th.fontWeightRegular, color = th.textMuted, theme = th)
  ])

proc metricCard(id, label, value, detail: string; accentCol: Color; th: ThemeData): Widget =
  expanded(
    child = surfaceCard(id, th, @[
      text(id = id & ":lbl", text = label, fontSize = th.fontSizeXs,
           fontWeight = th.fontWeightSemiBold, color = th.textMuted, theme = th),
      text(id = id & ":val", text = value, fontSize = th.fontSizeTitle,
           fontWeight = th.fontWeightBold, color = accentCol, theme = th),
      text(id = id & ":det", text = detail, fontSize = th.fontSizeSm,
           fontWeight = th.fontWeightRegular, color = th.textMuted, theme = th)
    ], pad = th.spacingMd, gap = th.spacingSm - th.spacingXs / 2.0'f32)
  )

proc iconTile(id, label: string; kind: IconKind; th: ThemeData): Widget =
  container(
    id = id, bg = th.bgElevated, border = th.border, borderWidth = th.borderWidth,
    radius = th.radiusMd,
    padding = padXY(th.spacingSm + th.spacingXs, th.spacingSm + th.spacingXs / 2.0'f32),
    theme = th,
    child = row(id = id & ":r", gap = th.spacingSm, crossAlign = caaCenter, children = @[
      fallbackIcon(id = id & ":ic", kind = kind, size = th.fontSizeLg, theme = th),
      text(id = id & ":lb", text = label, fontSize = th.fontSizeSm,
           fontWeight = th.fontWeightMedium, color = th.textMain, theme = th)
    ])
  )

proc buildOverviewTab(app: WispShowcase; th: ThemeData): seq[Widget] =
  let a = app
  @[
    surfaceCard("ovHero", th, @[
      row(id = "ovHeroTop", gap = 10.0'f32, crossAlign = caaCenter, children = @[
        chip(id = "ovPill", label = "Nimony 6.0.0+", selected = true, theme = th),
        chip(id = "ovZero", label = "Zero SDL2", selected = false, theme = th),
        chip(id = "ovMit", label = "MIT License", selected = false, theme = th)
      ]),
      text(id = "ovHeadline", text = "Native compiled GUI, built from scratch.",
           fontSize = 28.0'f32, fontWeight = 700'i32, color = th.textMain, theme = th),
      text(id = "ovDesc",
           text = "Declarative widgets, deterministic constraint layout, shelf-packed UTF-8 text, hardware 2D/3D scenes, overlays, and an embedded PTY terminal in pure Nimony.",
           fontSize = 14.0'f32, color = th.textMuted, wrapText = true, theme = th),
      row(id = "ovCtas", gap = 10.0'f32, crossAlign = caaCenter, children = @[
        button(id = "ovGo3d", text = "Open 2D Scene", variant = bvPrimary, theme = th,
               onPress = proc () {.closure.} =
                 a.tab = Tab2d
                 a.statusText = "Switched to 2D scene panel"),
        button(id = "ovGoKit", text = "Explore Kit", variant = bvDefault, theme = th,
               onPress = proc () {.closure.} =
                 a.tab = TabKit
                 a.statusText = "Switched to Kit & Widgets"),
        button(id = "ovGoForms", text = "Explore Forms", variant = bvDefault, theme = th,
               onPress = proc () {.closure.} =
                 a.tab = TabForms
                 a.statusText = "Switched to Forms & Text"),
        button(id = "ovInc", text = "Count: " & $a.counter, variant = bvGhost, theme = th,
               onPress = proc () {.closure.} =
                 inc a.counter
                 a.statusText = "Counter incremented to " & $a.counter)
      ])
    ], pad = 18.0'f32, gap = 10.0'f32),
    row(id = "ovMetrics", gap = 12.0'f32, children = @[
      metricCard("mBackend", "RENDER BACKEND", a.backendName, "Linear sRGB + MSAA pipeline", th.accentFg, th),
      metricCard("mSafety", "MEMORY MODEL", "yrc + checks", "Explicit nilability & ErrorCode", th.success, th),
      metricCard("mPerf", "FRAME RATE", $int(a.fpsSmooth) & " fps", "Single-tab mount · low idle CPU", th.info, th)
    ]),
    row(id = "ovSplit", gap = 14.0'f32, children = @[
      expanded(
        child = surfaceCard("ovCtlCard", th, @[
          cardHeader("ovCtlHdr", "Interactive Controls", "Theme-synced primitives with smooth focus rings", th),
          segmented(id = "ovSeg", options = @["Desktop", "Headless", "GPU"],
                    selectedIndex = a.segIdx, theme = th),
          progressLinear(id = "ovProg",
                         value = clamp(float32((a.counter mod 10'i32) + 2'i32) / 11.0'f32, 0.15'f32, 1.0'f32),
                         theme = th),
          row(id = "ovToggles", gap = 16.0'f32, children = @[
            checkbox(id = "ovChk", label = "Strict bounds", checked = a.checked, theme = th,
                     onEvent = proc (ev: UiEvent) {.closure.} =
                       if ev.kind == evChange: a.checked = not a.checked),
            switchCtl(id = "ovSw", on = a.switched, label = "Compact UI", theme = th,
                      onEvent = proc (ev: UiEvent) {.closure.} =
                        if ev.kind == evChange: a.switched = not a.switched)
          ])
        ], pad = 18.0'f32, gap = 14.0'f32)
      ),
      expanded(
        child = surfaceCard("ovIcCard", th, @[
          cardHeader("ovIcHdr", "Vector Icon Pack", "Crisp scalable icons via wisp-lucide-icons", th),
          wrap(id = "ovIcWrap", gap = 8.0'f32, children = @[
            iconTile("icHome", "Home", ikHome, th),
            iconTile("icSearch", "Search", ikSearch, th),
            iconTile("icCheck", "Check", ikCheck, th),
            iconTile("icStar", "Star", ikStar, th),
            iconTile("icMail", "Mail", ikMail, th),
            iconTile("icSet", "Settings", ikSettings, th)
          ])
        ], pad = 18.0'f32, gap = 14.0'f32)
      )
    ])
  ]

proc buildFormsTab(app: WispShowcase; th: ThemeData): seq[Widget] =
  let a = app
  @[
    surfaceCard("fmCard", th, @[
      cardHeader("fmHdr", "UTF-8 Inputs & Editors", "Full Unicode editing with rune-safe caret movement", th),
      textInput(id = "fmName", text = "ação · coração · €100 · 日本語",
                placeholder = "Type UTF-8 text...", theme = th),
      textArea(id = "fmNote",
               text = "Multiline editor with selection, clipboard, and smooth scrolling.\nTry arrow keys, Home/End, Ctrl+A.",
               fixedH = 110.0'f32, theme = th),
      row(id = "fmToggles", gap = 20.0'f32, children = @[
        checkbox(id = "fmChk", label = "Enable strict checks", checked = a.checked, theme = th,
                 onEvent = proc (ev: UiEvent) {.closure.} =
                   if ev.kind == evChange: a.checked = not a.checked),
        switchCtl(id = "fmSw", on = a.switched, label = "Compact mode", theme = th,
                  onEvent = proc (ev: UiEvent) {.closure.} =
                    if ev.kind == evChange: a.switched = not a.switched)
      ]),
      slider(id = "fmSld", value = a.sliderVal, minValue = 0.0'f32, maxValue = 100.0'f32, theme = th)
    ], pad = 22.0'f32, gap = 14.0'f32),
    surfaceCard("fmRichCard", th, @[
      cardHeader("fmRichHdr", "Rich Typography", "Mixed weights, italics, and semantic colors in one run", th),
      richText(id = "fmRichTxt", theme = th, spans = @[
        RichSpan(text: "wisp ", bold: true, color: th.accentFg),
        RichSpan(text: "renders "),
        RichSpan(text: "styled text runs", italic: true, color: th.textMain),
        RichSpan(text: " with shelf-packed glyphs, linear-light blending, and crisp UTF-8 fallback.")
      ])
    ], pad = 22.0'f32, gap = 12.0'f32)
  ]

proc buildDataTab(app: WispShowcase; th: ThemeData): seq[Widget] =
  let a = app
  @[
    surfaceCard("dtPanel", th, @[
      cardHeader("dtHdr", "Accordion & Layer Architecture", "Clean separation from pure contracts to OS adapters", th),
      expansionTile(
        id = "dtExp", theme = th, initiallyExpanded = a.expanded,
        header = text(id = "dtExpHdr", text = "Architecture Layers", fontWeight = 600'i32, theme = th),
        body = text(id = "dtExpBody",
                    text = "contracts -> core -> widgets -> backends -> app. Only the active tab is mounted at runtime.",
                    color = th.textMuted, wrapText = true, theme = th)
      ),
      divider(id = "dtDiv", thickness = 1.0'f32, color = th.border, theme = th),
      row(id = "dtBtns", gap = 10.0'f32, children = @[
        button(id = "dtTog", text = (if a.expanded: "Collapse Details" else: "Expand Details"),
               variant = bvDefault, theme = th,
               onPress = proc () {.closure.} = a.expanded = not a.expanded)
      ])
    ], pad = 22.0'f32, gap = 12.0'f32),
    buildLayoutSection(th)
  ]

proc build2DTab(app: WispShowcase; th: ThemeData): seq[Widget] =
  let a = app
  @[
    surfaceCard("md2Ctrl", th, @[
      row(id = "md2Bar", gap = 12.0'f32, crossAlign = caaCenter, children = @[
        expanded(child = cardHeader("md2Hdr", "Centralized 2D Vector Scene Graph",
                                    "Rotating rect, orbiting circle, star polygon and sine strip", th)),
        button(id = "md2Play", text = (if a.anim3d: "Pause Motion" else: "Play Motion"),
               variant = bvPrimary, theme = th,
               onPress = proc () {.closure.} =
                 a.anim3d = not a.anim3d
                 a.statusText = (if a.anim3d: "2D/3D motion running" else: "2D/3D motion paused")),
        button(id = "md2Reset", text = "Reset View", variant = bvDefault, theme = th,
               onPress = proc () {.closure.} = a.orbitYaw = 0.45'f32)
      ])
    ], pad = 18.0'f32, gap = 10.0'f32),
    surfaceCard("md2Card", th, @[
      text(id = "md2Lbl", text = "2D SceneGraph (PixiJS-style vectors & transforms)",
           fontSize = 13.0'f32, fontWeight = 600'i32, color = th.textMuted, theme = th),
      scene2dView(id = "showcase2d",
                  scene = buildShowcaseScene2D(a.orbitYaw, th),
                  fixedH = 320.0'f32, theme = th)
    ], pad = 16.0'f32, gap = 10.0'f32)
  ]

proc build3DTab(app: WispShowcase; th: ThemeData): seq[Widget] =
  let a = app
  @[
    surfaceCard("md3Ctrl", th, @[
      row(id = "md3Bar", gap = 12.0'f32, crossAlign = caaCenter, children = @[
        expanded(child = cardHeader("md3Hdr", "Centralized 3D Lit Scene",
                                    "Terrain, metallic torus, orbiting icosphere, helix and beacons with shadows", th)),
        button(id = "md3Play", text = (if a.anim3d: "Pause Orbit" else: "Play Orbit"),
               variant = bvPrimary, theme = th,
               onPress = proc () {.closure.} =
                 a.anim3d = not a.anim3d
                 a.statusText = (if a.anim3d: "3D orbit running" else: "3D orbit paused (idle)")),
        button(id = "md3Reset", text = "Reset View", variant = bvDefault, theme = th,
               onPress = proc () {.closure.} = a.orbitYaw = 0.45'f32)
      ])
    ], pad = 18.0'f32, gap = 10.0'f32),
    surfaceCard("md3Card", th, @[
      text(id = "md3Lbl", text = "3D Lit Scene with Directional Shadow Map",
           fontSize = 13.0'f32, fontWeight = 600'i32, color = th.textMuted, theme = th),
      scene3dView(id = "showcase3d",
                  scene = buildShowcaseScene3D(a.orbitYaw, a.waveMesh, th, a.useLight),
                  fixedH = 420.0'f32, theme = th)
    ], pad = 16.0'f32, gap = 10.0'f32)
  ]

proc buildMotionTab(app: WispShowcase; th: ThemeData): seq[Widget] {.raises.} =
  let a = app
  @[
    surfaceCard("moCtrl", th, @[
      cardHeader("moHdr", "On-Demand Motion & Transitions",
                 "Zero background spin loops — animations tick only when triggered", th),
      row(id = "moBtns", gap = 10.0'f32, children = @[
        button(id = "moPlay", text = "Play Cycle", variant = bvPrimary, theme = th,
               onPress = proc () {.closure.} =
                 try:
                   startController(a.animCtrl, 1'i32)
                   a.statusText = "Playing animation cycle"
                 except ErrorCode: discard),
        button(id = "moSwap", text = "Toggle Switcher", variant = bvDefault, theme = th,
               onPress = proc () {.closure.} = a.animOn = not a.animOn)
      ]),
      animatedSwitcher(id = "moSw", duration = 0.28'f32,
                       child = chip(id = "moSwChip",
                                    label = (if a.animOn: "State: Active" else: "State: Ready"),
                                    selected = a.animOn, theme = th)),
      animatedBuilder(id = "moAb", controller = a.animCtrl,
                      builder = proc (v: float32): Widget {.closure.} =
                        progressLinear(id = "moProg", value = clamp(v, 0.05'f32, 1.0'f32), theme = th))
    ], pad = 22.0'f32, gap = 14.0'f32),
    surfaceCard("moOv", th, @[
      cardHeader("moOvHdr", "Overlays & Modal Layers",
                 "Keyboard-dismissible dialogs, bottom sheets, and anchored popups", th),
      row(id = "moOvBtns", gap = 10.0'f32, children = @[
        button(id = "moDlg", text = "Open Dialog", variant = bvDefault, theme = th,
               onPress = proc () {.closure.} = a.showDialog = true),
        button(id = "moSheet", text = "Open Sheet", variant = bvDefault, theme = th,
               onPress = proc () {.closure.} = a.showSheet = true),
        button(id = "moPop", text = "Toggle Popup", variant = bvGhost, theme = th,
               onPress = proc () {.closure.} = a.showPopup = not a.showPopup)
      ])
    ], pad = 22.0'f32, gap = 14.0'f32)
  ]

proc buildTerminalTab(app: WispShowcase; th: ThemeData): seq[Widget] =
  @[
    surfaceCard("tmCard", th, @[
      cardHeader("tmHdr", "Embedded PTY Terminal",
                 "Lazy-mounted only when this tab is active", th),
      terminalView(id = "wispTerm", fontSize = 13.0'f32, fixedH = 440.0'f32, theme = th)
    ], pad = 18.0'f32, gap = 12.0'f32)
  ]

proc makeNavButton(a: WispShowcase; idx: int32; label: string; th: ThemeData): Widget =
  ## Separate proc frame so each button closure captures its own `idx`
  ## rather than sharing a loop-scoped environment slot.
  let active = a.tab == idx
  var nb = button(
    id = "nav:" & $idx,
    text = label,
    variant = (if active: bvPrimary else: bvNav),
    fixedW = 192.0'f32,
    theme = th,
    onPress = proc () {.closure.} =
      a.tab = idx
      a.statusText = "Viewing " & label
  )
  nb.styleNormal.textAlign = taLeft
  nb.styleHover.textAlign = taLeft
  nb.styleActive.textAlign = taLeft
  nb

proc buildTree(app: WispShowcase): Widget {.raises.} =
  let a = app
  let th = app.themeOf()
  let tIdx = int(clamp(a.tab, 0'i32, int32(TabLabels.len - 1)))

  var navItems: seq[Widget] = @[
    text(id = "navLabel", text = "EXPLORE", fontSize = 10.5'f32, fontWeight = 700'i32,
         color = th.textMuted, theme = th)
  ]
  for i in 0 ..< TabLabels.len:
    navItems.add(makeNavButton(a, int32(i), TabLabels[i], th))

  let body =
    case a.tab
    of 0'i32: buildOverviewTab(a, th)
    of TabKit: buildKitWidgetsTab(a.kitState, th)
    of TabForms: buildFormsTab(a, th)
    of TabData: buildDataTab(a, th)
    of Tab2d: build2DTab(a, th)
    of Tab3d: build3DTab(a, th)
    of TabTui: buildTuiTab(a.kitState, th, a.measure)
    of TabThemes: buildThemeTab(a.kitState, th, a.useLight)
    of TabMotion: buildMotionTab(a, th)
    of TabBench: buildBenchmarkTab(a.kitState, th, a.measure, a.font)
    of TabTerminal: buildTerminalTab(a, th)
    else: @[buildEditorTab(a.kitState, th)]

  let brandMark = container(
    id = "brandMark", bg = th.accent, radius = th.radiusMd,
    fixedW = th.spacingLg + th.spacingSm + th.spacingXs / 2.0'f32,
    fixedH = th.spacingLg + th.spacingSm + th.spacingXs / 2.0'f32, theme = th,
    child = align(0.5'f32, 0.5'f32,
                  child = text(id = "brandGlyph", text = "W", fontSize = 17.0'f32,
                               fontWeight = 800'i32, color = th.onAccent, theme = th))
  )

  let sidebar = container(
    id = "sidebar", bg = th.surfaceLow,
    fixedW = th.spacingLg * 9.0'f32, padding = padAll(th.spacingMd), theme = th,
    child = column(id = "sbCol", gap = th.spacingMd + th.spacingXs / 2.0'f32, children = @[
      row(id = "brandRow", gap = 10.0'f32, crossAlign = caaCenter, children = @[
        brandMark,
        column(id = "brandTxt", gap = 1.0'f32, children = @[
          text(id = "brandName", text = "wisp", fontSize = 18.0'f32, fontWeight = 800'i32,
               color = th.textMain, theme = th),
          text(id = "brandVer", text = "v0.2.0 · Nimony 6", fontSize = 11.0'f32,
               color = th.textMuted, theme = th)
        ])
      ]),
      column(id = "navCol", gap = 6.0'f32, children = navItems),
      expanded(child = sizedBox(w = 1.0'f32, h = 1.0'f32)),
      surfaceCard("sbStatus", th, @[
        row(id = "sbStatRow", gap = 6.0'f32, crossAlign = caaCenter, children = @[
          container(id = "sbDot", bg = th.success, radius = 4.0'f32,
                    fixedW = 8.0'f32, fixedH = 8.0'f32, theme = th,
                    child = sizedBox(w = 8.0'f32, h = 8.0'f32)),
          text(id = "sbBack", text = a.backendName, fontSize = 12.0'f32,
               fontWeight = 600'i32, color = th.textMain, theme = th)
        ]),
        text(id = "sbMeta", text = "yrc · boundchecks on", fontSize = 11.0'f32,
             color = th.textMuted, theme = th),
        button(id = "sbTheme", text = (if a.useLight: "Switch to Dark" else: "Switch to Light"),
               variant = bvDefault, fixedW = 164.0'f32, theme = th,
               onPress = proc () {.closure.} =
                 a.useLight = not a.useLight
                 a.statusText = "Theme: " & (if a.useLight: "Porcelain Light" else: "Obsidian Dark"))
      ], pad = 14.0'f32, gap = 8.0'f32, bg = th.bgSurface)
    ])
  )

  var topBar = container(
    id = "topBar", bg = th.bgApp,
    padding = padXY(th.spacingLg + th.spacingXs, th.spacingMd), theme = th,
    child = row(id = "topRow", gap = 12.0'f32, crossAlign = caaCenter, children = @[
      expanded(
        child = column(id = "topTitles", gap = 2.0'f32, children = @[
          text(id = "topTitle", text = TabLabels[tIdx], fontSize = th.fontSizeTitle,
               fontWeight = 700'i32, color = th.textMain, theme = th),
          text(id = "topSub", text = TabSubtitles[tIdx], fontSize = th.fontSizeSm,
               color = th.textMuted, theme = th)
        ])
      ),
      chip(id = "topFps", label = $int(a.fpsSmooth) & " fps", selected = false, theme = th),
      uiWindowControls(isMaximized = a.isMaximized, theme = th,
        onMin = proc () {.closure.} = a.wantMin = true,
        onMax = proc () {.closure.} = a.wantMaxToggle = true,
        onClose = proc () {.closure.} = a.wantClose = true)
    ])
  )
  topBar.dragRegion = true

  let content = expanded(
    child = singleChildScroll(
      id = "contentScroll", theme = th,
      child = padding(
        EdgeInsets(top: 4.0'f32, right: 28.0'f32, bottom: 24.0'f32, left: 28.0'f32),
        column(id = "contentCol", gap = 12.0'f32, children = body)
      )
    )
  )

  let mainArea = expanded(
    child = container(
      id = "mainArea", bg = th.bgApp, theme = th,
      child = column(id = "mainCol", children = @[
        topBar,
        divider(id = "topDiv", thickness = 1.0'f32, color = th.border, theme = th),
        content
      ])
    )
  )

  let statusBar = container(
    id = "ftr", bg = th.surfaceLow,
    padding = padXY(th.spacingMd + th.spacingXs / 2.0'f32,
                    th.spacingSm - th.spacingXs / 4.0'f32), theme = th,
    child = row(id = "ftrRow", gap = th.spacingSm + th.spacingXs, crossAlign = caaCenter, children = @[
      expanded(child = text(id = "statusLbl", text = a.statusText, fontSize = 11.5'f32,
                            color = th.textMuted, theme = th)),
      text(id = "brandFtr", text = "wisp · native nimony gui", fontSize = 11.5'f32,
           color = th.textMuted, theme = th)
    ])
  )

  var rootCh: seq[Widget] = @[
    column(id = "shell", children = @[
      expanded(child = row(id = "workspace", children = @[sidebar, mainArea])),
      divider(id = "ftrDiv", thickness = 1.0'f32, color = th.border, theme = th),
      statusBar
    ])
  ]
  for ov in buildShowcaseOverlays(a.showDialog, a.showSheet, a.showPopup, th,
      proc () {.closure.} = a.showDialog = false,
      proc () {.closure.} = a.showSheet = false):
    rootCh.add(ov)
  result = stack(id = "rootStack", alignX = 0.5'f32, alignY = 0.5'f32, children = rootCh)

proc stepFrame(app: var WispShowcase; keyEv: TextInputEvent; clip: ClipboardOps;
               dt: float32; measure: TextMeasurer; winH: float32): FrameStep {.raises.} =
  result = FrameStep(structural: false, present: false)
  app.events.setLen(0)
  let stepped = stepCoreFrameWithOverlays(app.screen, app.overlays, app.animator,
                                          app.input, keyEv, clip, dt, measure, winH, app.events)
  result.structural = stepped.navHandled or stepped.formsChanged or stepped.viewportsChanged or stepped.consumedOverlay
  app.docHosts = stepDocumentWidgets(app.screen.nodes, app.retained, app.input,
                                     app.events, measure, app.screen.direction, keyEv)
  if app.docHosts.len > 0:
    result.present = true
  if app.tab == TabTerminal:
    app.termHosts = stepTerminalWidgets(app.screen.nodes, app.retained, app.input, [keyEv],
                                        app.termOps, clip, dt, measure, app.events)
    if app.termHosts.len > 0:
      result.present = true
  applyRetainedWidgetEvents(app.screen.nodes, app.retained, app.events)
  syncRetainedState(app.screen.nodes, app.retained, app.input.hoveredId, dt)
  if hasActiveRetainedAnimations(app.retained):
    result.structural = true
  stepAnimations(app.animator, app.screen, app.input, app.overlays.openIds, dt)
  if hasActiveAnimations(app.animator):
    result.present = true
  if app.animCtrl.playing:
    discard stepController(app.animCtrl, dt)
    result.structural = true
  if app.events.len > 0:
    result.structural = true
  discard dispatchEvents(app.router, app.events)
  discard dispatchGestures(app.currentTree, app.layoutRects, app.tracker, app.input,
                           dt, app.router, app.events)
  if keyEv.keyAction == kaEscape and (app.showDialog or app.showSheet or app.showPopup):
    app.showDialog = false; app.showSheet = false; app.showPopup = false
    result.structural = true

proc runShowcase() {.raises.} =
  let tRunStart = getMonoTime().ticks
  let benchMode = getEnv("WISP_SHOWCASE_AUTOBENCH").len > 0 or
                  getEnv("WISP_SHOWCASE_BENCH").len > 0
  let appState: nil AppState = if benchMode: nil else: initAppState("wisp-showcase")
  let boot = initAppBootstrap()
  discard trimRuntimeMemory()
  let tBoot = getMonoTime().ticks
  let font = boot.font
  let measure = boot.measure
  let metrics = boot.metrics
  var startTab = if appState != nil:
                   int32(clamp(appState.stateGetInt("ui.tab", 0), 0, TabLabels.len - 1))
                 else: 0'i32
  let tabEnv = getEnv("WISP_START_TAB").strip()
  if tabEnv.len > 0:
    try:
      startTab = clamp(int32(parseInt(tabEnv)), 0'i32, int32(TabLabels.len - 1))
    except ErrorCode: discard
  let useLight = if appState != nil: appState.stateGetBool("theme.light", false) else: false
  let winW = if appState != nil:
               int32(clamp(appState.stateGetInt("window.width", 1120), 820, 7680))
             else: 1120'i32
  let winH = if appState != nil:
               int32(clamp(appState.stateGetInt("window.height", 740), 560, 4320))
             else: 740'i32
  var kitState = initShowcaseKitState()
  if appState != nil:
    kitState.themeFamily = appState.stateGet("theme.pack", "")
    kitState.compact = appState.stateGetBool("theme.compact", false)
    kitState.radiusOverride = appState.stateGetFloat("theme.radius", -1.0'f32)
    kitState.spacingOverride = appState.stateGetFloat("theme.spacing", -1.0'f32)
    kitState.borderOverride = appState.stateGetFloat("theme.border", -1.0'f32)
    kitState.page = int32(appState.stateGetInt("tui.page", 0))
    kitState.tuiTruecolor = appState.stateGetBool("tui.truecolor", true)
    kitState.edText = appState.stateGet("editor.draft", "")
    kitState.edPath = appState.stateGet("editor.path", "")
    kitState.edMode = if appState.stateGet("editor.mode", "markdown") == "typst": 1'i32 else: 0'i32
    kitState.edPreviewOpen = appState.stateGetBool("editor.preview", true)
    kitState.edDirty = appState.stateGetBool("editor.dirty", false)
    kitState.edFind = appState.stateGet("editor.find", "")
    kitState.edReplace = appState.stateGet("editor.replace", "")
  var app = WispShowcase(
    screen: ScreenIR(title: "wisp showcase", refW1: float32(winW), refH1: float32(winH)),
    retained: initRetainedStore(),
    router: initWidgetEventRouter(),
    tracker: initGestureTracker(),
    layoutRects: initTable[string, Rect](),
    termHosts: initTable[string, TerminalHost](),
    animCtrl: initAnimationController(1.8'f32),
    tab: startTab,
    orbitYaw: 0.45'f32,
    prevTab: -1'i32,
    anim3d: false,
    sliderVal: 62.0'f32,
    checked: true,
    switched: true,
    waveMesh: buildWaveTerrainMesh(16'i32, 0.22'f32),
    statusText: "Ready — single-tab mount keeps memory & CPU low",
    fpsSmooth: 60.0'f32,
    themesJson: readThemeOverride(ShowcaseThemesJson),
    kitState: kitState,
    useLight: useLight,
    state: appState,
    font: font,
    measure: measure
  )
  let savedState = appState
  if savedState != nil:
    defer:
      syncShowcaseState(app)
      saveState(savedState)
  let tPlatStart = getMonoTime().ticks
  let wantBackend = selectGpuBackend()
  let plat = initNativePlatform(title = "wisp showcase", width = winW, height = winH,
                                minW = 820'i32, minH = 560'i32, hidden = false,
                                software = wantBackend == gbSoftware)
  defer: plat.destroy()
  let tPlatEnd = getMonoTime().ticks
  discard trimRuntimeMemory()
  let clip = plat.makeClipboardOps()
  app.kitState.clipboard = clip
  app.termOps = makeTerminalOps()
  when not defined(wispTiny):
    initLucideIcons()
  let tRbStart = getMonoTime().ticks
  let rb = initRenderBackend(plat, font, wantBackend)
  let tRbEnd = getMonoTime().ticks
  discard trimRuntimeMemory()
  app.backendName = if rb.activeKind == gbVulkan: "Vulkan 1.x" else: "OpenGL 3.3"
  var startup = StartupMetrics(bootMs: msBetween(tRunStart, tBoot),
                               platformMs: msBetween(tPlatStart, tPlatEnd),
                               rendererMs: msBetween(tRbStart, tRbEnd))
  var binBytes = 0'i64
  try:
    binBytes = binarySizeBytes()
  except ErrorCode:
    binBytes = 0'i64
  var autoBench = getEnv("WISP_SHOWCASE_AUTOBENCH").len > 0
  var autoBenchStart = 0'i64
  var autoBenchFrames = 0'i64
  defer:
    rb.destroy()
    closeNativePopupHost(app.popupHost)
  rb.registerImages(app.screen.images)

  var keyEv = TextInputEvent()
  var dt = 0.016'f32
  var hadInput = false
  var prevW = 0'i32; var prevH = 0'i32
  var needsRebuild = true
  var needsPresent = true
  var nodes: seq[InteractiveNode] = @[]
  var scratch: seq[UiEvent] = @[]
  var lastThemeMtime = themeOverrideMtime()
  var lastStatsNs = 0'i64
  var th = app.themeOf()
  useKitTheme(th)
  applyOsAppearance(th, app.animator, boot.appearance)
  var heapDirty = false

  while true:
    inc app.frames
    let nowStats = getMonoTime().ticks
    if app.frames == 1 or nowStats - lastStatsNs >= 500_000_000'i64:
      lastStatsNs = nowStats
      let rssKb = currentRssKb()
      let peakKb = peakRssKb()
      let vramBytes = rb.estimatedVramBytes()
      app.kitState.liveStats =
        formatStartup(startup) & "\n" &
        "binary=" & formatBytes(binBytes) & " (" & $binBytes & " B)  backend=" & app.backendName & "\n" &
        "RAM current=" & formatBytes(rssKb * 1024'i64) & " (" & $rssKb & " KB)  peak=" &
        formatBytes(peakKb * 1024'i64) & "\n" &
        "VRAM estimated=" & formatBytes(vramBytes) & " (" & $vramBytes & " B)\n" &
        "frames=" & $app.frames & " rebuilds=" & $app.rebuilds &
        " presents=" & $app.presents & " drawCmds=" & $app.drawCmdTotal
    let mt = themeOverrideMtime()
    if mt != lastThemeMtime:
      lastThemeMtime = mt
      try:
        let next = readThemeOverride(ShowcaseThemesJson)
        if next != app.themesJson:
          app.themesJson = next
          app.statusText = "Theme file reloaded"
          needsRebuild = true
      except ErrorCode: discard
    let sz = plat.getSizes()
    app.lastW = sz.logicalW; app.lastH = sz.logicalH
    if sz.logicalW != prevW or sz.logicalH != prevH:
      prevW = sz.logicalW; prevH = sz.logicalH
      needsRebuild = true
    if needsRebuild:
      inc app.rebuilds
      th = app.themeOf()
      useKitTheme(th)
      applyOsAppearance(th, app.animator, boot.appearance)
      heapDirty = true
      app.currentTree = app.buildTree()
      rebuildWidgetClosures(app.currentTree, app.router)
      scratch.setLen(0)
      app.layoutRects.clear()
      reconcileAndLayout(app.currentTree, float32(sz.logicalW), float32(sz.logicalH),
                         app.retained, nodes, app.input, scratch, measure,
                         theme = th, layoutRects = addr app.layoutRects, metrics = metrics)
      app.screen.nodes = nodes
      app.docHosts = collectDocumentHosts(app.screen.nodes, app.retained, measure, ldLtr)
      app.screen.backgroundColor = th.bgApp
      app.screen.refW1 = float32(sz.logicalW)
      app.screen.refH1 = float32(sz.logicalH)
      app.overlays = initOverlays(app.screen, th.tooltipDelay, th.tooltipDismiss)
      if app.animator.tracks.len == 0 or app.prevLight != app.useLight or app.prevTab != app.tab:
        app.animator = initAnimator(app.screen, app.overlays.openIds)
        app.animator.reducedMotion = boot.appearance.reducedMotion
        app.prevLight = app.useLight
        app.prevTab = app.tab
      needsRebuild = false
      needsPresent = true
    if needsPresent:
      if app.tab == Tab2d or app.tab == Tab3d:
        refreshAnimatedScenes(app.screen, app.orbitYaw, app.waveMesh, th, app.useLight)
      let dpiScale = max(1.0'f32, float32(sz.drawableW) / max(1.0'f32, float32(sz.logicalW)))
      buildFrameDrawCmds(app.screen, app.input, initTable[string, seq[string]](),
                         app.animator, app.overlays, measure, app.cmds,
                         float32(sz.logicalW), float32(sz.logicalH),
                         docHosts = app.docHosts, termHosts = app.termHosts,
                         dpiScale = dpiScale)
      var sc3d: seq[tuple[frame: Scene3DFrame, clipRect: Rect]] = @[]
      if app.tab == Tab3d:
        for vp in collectScene3DViewports(app.screen.nodes):
          if vp.rect.w > 2.0'f32 and vp.rect.h > 2.0'f32:
            sc3d.add((frame: vp.frame, clipRect: vp.rect))
      rb.renderFrame(plat, sz.logicalW, sz.logicalH, sz.drawableW, sz.drawableH,
                     th.bgApp, app.cmds, sc3d)
      inc app.presents
      inc app.drawCmdTotal, int64(app.cmds.len)
      if startup.totalMs <= 0.0'f32:
        let nowT = getMonoTime().ticks
        startup.firstFrameMs = msBetween(tRbEnd, nowT)
        startup.totalMs = msBetween(tRunStart, nowT)
        discard trimRuntimeMemory()
        if autoBench: autoBenchStart = nowT
      needsPresent = false

    let active = hasActiveAnimations(app.animator) or app.animCtrl.playing or
                 (app.tab == Tab3d and app.anim3d) or
                 (app.tab == TabTerminal and app.termHosts.len > 0) or
                 app.input.focusedId.len > 0
    let timeoutMs = if active: 16'i32 else: 100'i32
    if not plat.pollEvents(timeoutMs, app.input, keyEv, dt, hadInput):
      break
    if dt > 0.0001'f32 and dt < 0.5'f32:
      app.fpsSmooth = app.fpsSmooth * 0.9'f32 + (1.0'f32 / dt) * 0.1'f32
    let animate3d = (app.tab == Tab2d or app.tab == Tab3d) and app.anim3d and
                    not boot.appearance.reducedMotion
    if animate3d:
      app.orbitYaw += dt * 0.9'f32
      needsPresent = true
    if autoBench and startup.totalMs > 0.0'f32:
      needsPresent = true
    ## Idle skip: with no input, animations or bench, stepFrame/post work is
    ## unnecessary; wake once per poll timeout (~0% CPU).
    if not (hadInput or keyEv.keyAction != kaNone or keyEv.textInput.len > 0 or
            active or autoBench or animate3d):
      if heapDirty:
        let st = app.state
        if st != nil:
          syncShowcaseState(app)
          saveState(st)
        discard reclaimHeapMemory()
        heapDirty = false
      continue
    let step = stepFrame(app, keyEv, clip, dt, measure, float32(sz.logicalH))
    if app.wantMin:
      app.wantMin = false
      plat.minimizeWindow()
    if app.wantMaxToggle:
      app.wantMaxToggle = false
      app.isMaximized = not app.isMaximized
      plat.setWindowMaximized(app.isMaximized)
      needsRebuild = true
    if app.wantClose:
      break
    if step.structural or pointerBusy(app.input, keyEv):
      needsRebuild = true
    if hadInput or step.present:
      needsPresent = true
    syncWidgetNativePopups(app.popupHost, plat, app.screen.nodes, app.overlays, rb, measure, th)
    plat.syncCursor(app.input.hoveredId, app.screen.nodes)
    plat.syncIme(app.input.focusedId, app.screen.nodes)
    if autoBench and startup.totalMs > 0.0'f32:
      inc autoBenchFrames
      let elapsed = msBetween(autoBenchStart, getMonoTime().ticks)
      if autoBenchFrames >= 120'i64 or elapsed >= 2000.0'f32:
        let fps = if elapsed > 0.0'f32: float32(autoBenchFrames) * 1000.0'f32 / elapsed else: 0.0'f32
        let rssNow = currentRssKb()
        let peakNow = peakRssKb()
        let vramNow = rb.estimatedVramBytes()
        echo "=== wisp showcase live benchmark ==="
        echo formatStartup(startup)
        echo "binary=", formatBytes(binBytes), " (", binBytes, " B)"
        echo "RAM current=", formatBytes(rssNow * 1024'i64), " (", rssNow,
             " KB) peak=", formatBytes(peakNow * 1024'i64)
        echo "VRAM estimated=", formatBytes(vramNow), " (", vramNow, " B)"
        echo "frames=", autoBenchFrames, " elapsed_us=", int(elapsed * 1000.0'f32),
             " avg_fps=", int(fps), " rebuilds=", app.rebuilds, " presents=", app.presents,
             " drawCmds=", app.drawCmdTotal
        break

  if app.state != nil:
    syncShowcaseState(app)
    saveState(app.state)

when isMainModule:
  try:
    if getEnv("WISP_SHOWCASE_BENCH").len > 0:
      let t0 = getMonoTime().ticks
      let boot = initAppBootstrap()
      let bootMs = msBetween(t0, getMonoTime().ticks)
      discard trimRuntimeMemory()
      echo runShowcaseBenchmark(boot.font, boot.measure, defaultDarkTheme(), bootMs)
    else:
      runShowcase()
  except ErrorCode:
    quit(1)
