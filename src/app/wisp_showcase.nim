## wisp_showcase — Flagship single-window showcase for the wisp GUI library.
## Designed for clean GitHub screenshots, low memory (single-tab mount), and
## near-zero idle CPU. Uses a warm flame accent palette matching assets/wisp.svg.

import std/[os, strutils, syncio, tables]
import contracts/[draw_cmd, events, geometry, i18n_types, nodes, scene_types, style,
                  terminal_types, typography_types, widget_types]
import core/[animator, draw_builder, frame_step, gesture_recognizers, icon_fallback,
             interaction, mesh3d_forms, overlay, scene3d]
import backends/[font_stb, platform_native, render_backend, render_gl]
import widgets/widgets
when not defined(wispTiny):
  import wisp_lucide_icons
import ./[bootstrap, native_popup_host, showcase_3d_ext, showcase_frame_ext]

const
  TabLabels = ["Overview", "Forms & Text", "Layout & Data", "2D & 3D", "Motion", "Terminal"]
  TabSubtitles = [
    "Declarative native GUI with zero SDL2, hardware 2D/3D, and low memory overhead",
    "Rune-safe UTF-8 inputs, toggles, sliders, and styled rich typography",
    "Constraint layout, baseline alignment, wrap rows, stacks, and accordions",
    "Hardware-accelerated 2D vector and 3D lit scenes (paused by default)",
    "On-demand animations, smooth switchers, dialogs, sheets, and popups",
    "Embedded POSIX/Win32 PTY terminal with selection and scrollback"
  ]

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

func rgb(r, g, b: uint8; a = 255'u8): Color {.inline.} =
  Color(r: r, g: g, b: b, a: a)

proc wispDarkTheme(): ThemeData =
  ## Obsidian Flame palette matching assets/wisp.svg with soft hairline borders.
  ThemeData(
    bgApp: rgb(11, 14, 20),
    bgSurface: rgb(17, 22, 32),
    bgElevated: rgb(24, 31, 46),
    border: rgb(35, 45, 63),
    textMain: rgb(241, 245, 249),
    textMuted: rgb(139, 155, 180),
    accent: rgb(234, 88, 12),
    accentHover: rgb(249, 115, 22),
    accentActive: rgb(194, 65, 12),
    accentFg: rgb(253, 186, 116),
    selectionColor: rgb(249, 115, 22, 75),
    danger: rgb(239, 68, 68),
    dangerHover: rgb(248, 113, 113),
    dangerActive: rgb(185, 28, 28),
    onAccent: rgb(255, 255, 255),
    onDanger: rgb(255, 255, 255),
    onSuccess: rgb(6, 78, 59),
    onWarning: rgb(69, 26, 3),
    onInfo: rgb(8, 47, 73),
    focusRing: rgb(251, 146, 60),
    fontFamily: "Inter",
    fontSizeBase: 14.0'f32,
    fontSizeTitle: 22.0'f32,
    radiusSm: 6.0'f32,
    radiusMd: 10.0'f32,
    radiusLg: 14.0'f32,
    radiusXl: 18.0'f32,
    spacingMd: 16.0'f32,
    surfaceLow: rgb(14, 18, 26),
    surfaceBase: rgb(17, 22, 32),
    surfaceHigh: rgb(24, 31, 46),
    surfaceHighest: rgb(33, 42, 60),
    success: rgb(16, 185, 129),
    successHover: rgb(52, 211, 153),
    warning: rgb(245, 158, 11),
    warningHover: rgb(251, 191, 36),
    info: rgb(56, 189, 248),
    infoHover: rgb(125, 211, 252)
  )

proc wispLightTheme(): ThemeData =
  ## Porcelain Flame light palette with quiet whisper-thin borders.
  ThemeData(
    bgApp: rgb(245, 247, 251),
    bgSurface: rgb(255, 255, 255),
    bgElevated: rgb(238, 242, 248),
    border: rgb(220, 227, 238),
    textMain: rgb(15, 23, 42),
    textMuted: rgb(90, 107, 132),
    accent: rgb(234, 88, 12),
    accentHover: rgb(249, 115, 22),
    accentActive: rgb(194, 65, 12),
    accentFg: rgb(194, 65, 12),
    selectionColor: rgb(234, 88, 12, 55),
    danger: rgb(220, 38, 38),
    dangerHover: rgb(239, 68, 68),
    dangerActive: rgb(185, 28, 28),
    onAccent: rgb(255, 255, 255),
    onDanger: rgb(255, 255, 255),
    onSuccess: rgb(255, 255, 255),
    onWarning: rgb(69, 26, 3),
    onInfo: rgb(255, 255, 255),
    focusRing: rgb(234, 88, 12),
    fontFamily: "Inter",
    fontSizeBase: 14.0'f32,
    fontSizeTitle: 22.0'f32,
    radiusSm: 6.0'f32,
    radiusMd: 10.0'f32,
    radiusLg: 14.0'f32,
    radiusXl: 18.0'f32,
    spacingMd: 16.0'f32,
    surfaceLow: rgb(248, 250, 253),
    surfaceBase: rgb(255, 255, 255),
    surfaceHigh: rgb(238, 242, 248),
    surfaceHighest: rgb(226, 232, 240),
    success: rgb(5, 150, 105),
    successHover: rgb(16, 185, 129),
    warning: rgb(217, 119, 6),
    warningHover: rgb(245, 158, 11),
    info: rgb(2, 132, 199),
    infoHover: rgb(14, 165, 233)
  )

proc themeOf(app: WispShowcase): ThemeData =
  if app.useLight: wispLightTheme() else: wispDarkTheme()

proc surfaceCard(id: string; th: ThemeData; body: seq[Widget];
                 pad = 20.0'f32; gap = 12.0'f32; bg = Color()): Widget =
  let fill = if bg.a > 0'u8: bg else: th.bgSurface
  container(
    id = id, bg = fill, border = th.border, borderWidth = 1.0'f32,
    radius = th.radiusLg, padding = padAll(pad), theme = th,
    child = column(id = id & ":col", gap = gap, children = body)
  )

proc cardHeader(id, title, subtitle: string; th: ThemeData): Widget =
  column(id = id, gap = 3.0'f32, children = @[
    text(id = id & ":t", text = title, fontSize = 15.0'f32, fontWeight = 700'i32,
         color = th.textMain, theme = th),
    text(id = id & ":s", text = subtitle, fontSize = 12.5'f32, fontWeight = 400'i32,
         color = th.textMuted, theme = th)
  ])

proc metricCard(id, label, value, detail: string; accentCol: Color; th: ThemeData): Widget =
  expanded(
    child = surfaceCard(id, th, @[
      text(id = id & ":lbl", text = label, fontSize = 11.5'f32, fontWeight = 600'i32,
           color = th.textMuted, theme = th),
      text(id = id & ":val", text = value, fontSize = 21.0'f32, fontWeight = 700'i32,
           color = accentCol, theme = th),
      text(id = id & ":det", text = detail, fontSize = 12.0'f32, fontWeight = 400'i32,
           color = th.textMuted, theme = th)
    ], pad = 16.0'f32, gap = 6.0'f32)
  )

proc iconTile(id, label: string; kind: IconKind; th: ThemeData): Widget =
  container(
    id = id, bg = th.bgElevated, border = th.border, borderWidth = 1.0'f32,
    radius = th.radiusMd, padding = padXY(12.0'f32, 10.0'f32), theme = th,
    child = row(id = id & ":r", gap = 8.0'f32, crossAlign = caaCenter, children = @[
      fallbackIcon(id = id & ":ic", kind = kind, size = 18.0'f32, theme = th),
      text(id = id & ":lb", text = label, fontSize = 12.5'f32, fontWeight = 500'i32,
           color = th.textMain, theme = th)
    ])
  )

proc winCtrlButton(id, glyph: string; danger: bool; th: ThemeData;
                   onPress: proc () {.closure.}): Widget =
  var btn = button(
    id = id, text = glyph,
    variant = (if danger: bvDanger else: bvGhost),
    fixedW = 32.0'f32, fixedH = 28.0'f32,
    theme = th, onPress = onPress
  )
  btn.styleNormal.bgColor = (if danger: rgb(0, 0, 0, 0) else: th.bgElevated)
  btn.styleNormal.borderColor = (if danger: th.border else: th.border)
  btn.styleNormal.textColor = th.textMuted
  btn.styleNormal.borderWidth = 1.0'f32
  btn.styleNormal.padding = padAll(0.0'f32)
  btn.styleHover.padding = padAll(0.0'f32)
  btn.styleActive.padding = padAll(0.0'f32)
  btn.styleFocus.padding = padAll(0.0'f32)
  if danger:
    btn.styleHover.bgColor = th.danger
    btn.styleHover.borderColor = th.danger
    btn.styleHover.textColor = rgb(255, 255, 255)
  else:
    btn.styleHover.bgColor = th.surfaceHighest
    btn.styleHover.borderColor = th.border
    btn.styleHover.textColor = th.textMain
  btn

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
        button(id = "ovGo3d", text = "Open 2D / 3D Scene", variant = bvPrimary, theme = th,
               onPress = proc () {.closure.} =
                 a.tab = 3'i32
                 a.statusText = "Switched to 2D & 3D viewports"),
        button(id = "ovGoForms", text = "Explore Forms", variant = bvDefault, theme = th,
               onPress = proc () {.closure.} =
                 a.tab = 1'i32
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

proc buildMediaTab(app: WispShowcase; th: ThemeData): seq[Widget] =
  let a = app
  @[
    surfaceCard("mdCtrl", th, @[
      row(id = "mdBar", gap = 12.0'f32, crossAlign = caaCenter, children = @[
        expanded(child = cardHeader("mdHdr", "Live 2D Vector & 3D Lit Scenes",
                                    "Orbit is paused by default so idle CPU stays near zero", th)),
        button(id = "mdPlay", text = (if a.anim3d: "Pause Orbit" else: "Play Orbit"),
               variant = bvPrimary, theme = th,
               onPress = proc () {.closure.} =
                 a.anim3d = not a.anim3d
                 a.statusText = (if a.anim3d: "3D orbit running" else: "3D orbit paused (idle)")),
        button(id = "mdReset", text = "Reset View", variant = bvDefault, theme = th,
               onPress = proc () {.closure.} = a.orbitYaw = 0.45'f32)
      ])
    ], pad = 18.0'f32, gap = 10.0'f32),
    surfaceCard("md3dCard", th, @[
      text(id = "md3dLbl", text = "3D Lit Scene with Directional Shadow Map",
           fontSize = 13.0'f32, fontWeight = 600'i32, color = th.textMuted, theme = th),
      scene3dView(id = "showcase3d",
                  scene = buildShowcaseScene3D(a.orbitYaw, a.waveMesh, th, a.useLight),
                  fixedH = 290.0'f32, theme = th)
    ], pad = 16.0'f32, gap = 10.0'f32),
    surfaceCard("md2dCard", th, @[
      text(id = "md2dLbl", text = "2D Vector Scene Graph",
           fontSize = 13.0'f32, fontWeight = 600'i32, color = th.textMuted, theme = th),
      scene2dView(id = "showcase2d",
                  scene = buildShowcaseScene2D(a.orbitYaw, th),
                  fixedH = 175.0'f32, theme = th)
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
    of 1'i32: buildFormsTab(a, th)
    of 2'i32: buildDataTab(a, th)
    of 3'i32: buildMediaTab(a, th)
    of 4'i32: buildMotionTab(a, th)
    else: buildTerminalTab(a, th)

  let brandMark = container(
    id = "brandMark", bg = th.accent, radius = th.radiusMd,
    fixedW = 34.0'f32, fixedH = 34.0'f32, theme = th,
    child = align(0.5'f32, 0.5'f32,
                  child = text(id = "brandGlyph", text = "W", fontSize = 17.0'f32,
                               fontWeight = 800'i32, color = th.onAccent, theme = th))
  )

  let sidebar = container(
    id = "sidebar", bg = th.surfaceLow,
    fixedW = 224.0'f32, padding = padAll(16.0'f32), theme = th,
    child = column(id = "sbCol", gap = 18.0'f32, children = @[
      row(id = "brandRow", gap = 10.0'f32, crossAlign = caaCenter, children = @[
        brandMark,
        column(id = "brandTxt", gap = 1.0'f32, children = @[
          text(id = "brandName", text = "wisp", fontSize = 18.0'f32, fontWeight = 800'i32,
               color = th.textMain, theme = th),
          text(id = "brandVer", text = "v0.1.0 · Nimony 6", fontSize = 11.0'f32,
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

  let topBar = container(
    id = "topBar", bg = th.bgApp,
    padding = padXY(28.0'f32, 16.0'f32), theme = th,
    child = row(id = "topRow", gap = 12.0'f32, crossAlign = caaCenter, children = @[
      expanded(
        child = column(id = "topTitles", gap = 2.0'f32, children = @[
          text(id = "topTitle", text = TabLabels[tIdx], fontSize = 20.0'f32,
               fontWeight = 700'i32, color = th.textMain, theme = th),
          text(id = "topSub", text = TabSubtitles[tIdx], fontSize = 12.5'f32,
               color = th.textMuted, theme = th)
        ])
      ),
      chip(id = "topFps", label = $int(a.fpsSmooth) & " fps", selected = false, theme = th),
      row(id = "winCtrls", gap = 6.0'f32, crossAlign = caaCenter, children = @[
        winCtrlButton("winMin", "–", false, th, proc () {.closure.} = a.wantMin = true),
        winCtrlButton("winMax", (if a.isMaximized: "❐" else: "□"), false, th,
                      proc () {.closure.} = a.wantMaxToggle = true),
        winCtrlButton("winClose", "×", true, th, proc () {.closure.} = a.wantClose = true)
      ])
    ])
  )

  let content = expanded(
    child = singleChildScroll(
      id = "contentScroll",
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
    padding = padXY(18.0'f32, 7.0'f32), theme = th,
    child = row(id = "ftrRow", gap = 12.0'f32, crossAlign = caaCenter, children = @[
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
  if app.tab == 5'i32:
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
  let boot = initAppBootstrap()
  let font = boot.font
  let measure = boot.measure
  let metrics = boot.metrics
  var startTab = 0'i32
  let tabEnv = getEnv("WISP_START_TAB").strip()
  if tabEnv.len > 0:
    try:
      startTab = clamp(int32(parseInt(tabEnv)), 0'i32, int32(TabLabels.len - 1))
    except ErrorCode: discard
  var app = WispShowcase(
    screen: ScreenIR(title: "wisp showcase", refW1: 1120.0'f32, refH1: 740.0'f32),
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
    fpsSmooth: 60.0'f32
  )
  let plat = initNativePlatform(title = "wisp showcase", width = 1120'i32, height = 740'i32,
                                minW = 820'i32, minH = 560'i32, hidden = false)
  defer: plat.destroy()
  let clip = plat.makeClipboardOps()
  app.termOps = makeTerminalOps()
  when not defined(wispTiny):
    initLucideIcons()
  let rb = initRenderBackend(plat, font)
  app.backendName = if rb.activeKind == gbVulkan: "Vulkan 1.x" else: "OpenGL 3.3"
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

  while true:
    let sz = plat.getSizes()
    if sz.logicalW != prevW or sz.logicalH != prevH:
      prevW = sz.logicalW; prevH = sz.logicalH
      needsRebuild = true
    var th = app.themeOf()
    applyOsAppearance(th, app.animator, boot.appearance)
    if needsRebuild:
      app.currentTree = app.buildTree()
      rebuildWidgetClosures(app.currentTree, app.router)
      scratch.setLen(0)
      app.layoutRects.clear()
      reconcileAndLayout(app.currentTree, float32(sz.logicalW), float32(sz.logicalH),
                         app.retained, nodes, app.input, scratch, measure,
                         theme = th, layoutRects = addr app.layoutRects, metrics = metrics)
      app.screen.nodes = nodes
      app.screen.backgroundColor = th.bgApp
      app.screen.refW1 = float32(sz.logicalW)
      app.screen.refH1 = float32(sz.logicalH)
      app.overlays = initOverlays(app.screen)
      if app.animator.tracks.len == 0 or app.prevLight != app.useLight or app.prevTab != app.tab:
        app.animator = initAnimator(app.screen, app.overlays.openIds)
        app.animator.reducedMotion = boot.appearance.reducedMotion
        app.prevLight = app.useLight
        app.prevTab = app.tab
      needsRebuild = false
      needsPresent = true
    if needsPresent:
      if app.tab == 3'i32:
        refreshAnimatedScenes(app.screen, app.orbitYaw, app.waveMesh, th, app.useLight)
      let dpiScale = max(1.0'f32, float32(sz.drawableW) / max(1.0'f32, float32(sz.logicalW)))
      buildFrameDrawCmds(app.screen, app.input, initTable[string, seq[string]](),
                         app.animator, app.overlays, measure, app.cmds,
                         float32(sz.logicalW), float32(sz.logicalH),
                         termHosts = app.termHosts, dpiScale = dpiScale)
      var sc3d: seq[tuple[frame: Scene3DFrame, clipRect: Rect]] = @[]
      if app.tab == 3'i32:
        for vp in collectScene3DViewports(app.screen.nodes):
          if vp.rect.w > 2.0'f32 and vp.rect.h > 2.0'f32:
            sc3d.add((frame: vp.frame, clipRect: vp.rect))
      rb.renderFrame(plat, sz.logicalW, sz.logicalH, sz.drawableW, sz.drawableH,
                     th.bgApp, app.cmds, sc3d)
      needsPresent = false

    let active = hasActiveAnimations(app.animator) or app.animCtrl.playing or
                 (app.tab == 3'i32 and app.anim3d) or
                 (app.tab == 5'i32 and app.termHosts.len > 0) or
                 app.input.focusedId.len > 0
    let timeoutMs = if active: 16'i32 else: 100'i32
    if not plat.pollEvents(timeoutMs, app.input, keyEv, dt, hadInput):
      break
    if dt > 0.0001'f32 and dt < 0.5'f32:
      app.fpsSmooth = app.fpsSmooth * 0.9'f32 + (1.0'f32 / dt) * 0.1'f32
    if app.tab == 3'i32 and app.anim3d and not boot.appearance.reducedMotion:
      app.orbitYaw += dt * 0.9'f32
      needsPresent = true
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

when isMainModule:
  try:
    runShowcase()
  except ErrorCode:
    quit(1)
