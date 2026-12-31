## TUI playground: kit widget tree rendered in a terminal via wisp_tui_runtime.
## Run: nimony c -r src/app/tui_playground_main.nim (Ctrl+C exits).
## Features: 3 pages, tabs/nav, forms, charts, table, SGR mouse, diff frames,
## truecolor/256/16 palettes, WISP_THEME/WISP_TUI_COLOR env overrides.

import std/[os, strutils, syncio]
import contracts/[events, geometry, style, widget_types]
import backends/render_tui
import widgets/widgets
import ./[runtime_state, wisp_tui_runtime]

type
  TuiState = ref object
    light: bool
    tab: int32
    state: nil AppState

proc themeFrom(state: TuiState): ThemeData =
  let envName = getEnv("WISP_THEME").strip()
  if envName.len > 0: return themeByName(envName, state.light)
  if state.light: defaultLightTheme() else: defaultDarkTheme()

proc colorModeLabel(m: TuiColorMode): string =
  case m
  of tcmTruecolor: "truecolor"
  of tcm256: "256-color"
  of tcm16: "16-color"
  of tcmMono: "monochrome"

proc buildTui(state: TuiState; rt: WispTuiRuntime): Widget =
  let th = themeFrom(state)
  var content: seq[Widget] = @[]
  if state.tab == 0'i32:
    content.add(uiSection("tuiHome", "Terminal UI",
      description = "Same kit widgets rendered to ANSI cells (no GPU).", children = @[
      uiHStack(@[
        uiStatCard("tuiStat1", "Sessions", "42", "active terminals", theme = th),
        uiStatCard("tuiStat2", "Latency", "18 ms", "p50", theme = th)
      ], theme = th),
      uiCard("tuiCard", title = "Controls", theme = th, children = @[
        uiTextField("Name", placeholder = "Type here", theme = th),
        uiSwitch("Dark mode", not state.light, theme = th,
                 onChange = proc (on: bool) {.closure.} = state.light = not on),
        uiHStack(@[
          uiButton("Next tab", id = "tuiNext", variant = bvPrimary, theme = th,
                   onPress = proc () {.closure.} =
                     state.tab = (state.tab + 1'i32) mod 3'i32
                     let st = state.state
                     if st != nil: st.stateSetInt("ui.tab", int64(state.tab))),
          uiButton(if state.light: "Dark" else: "Light", id = "tuiTheme", variant = bvGhost,
                   theme = th, onPress = proc () {.closure.} =
                     state.light = not state.light
                     let st = state.state
                     if st != nil: st.stateSetBool("theme.light", state.light)),
          uiButton("Quit", id = "tuiQuit", variant = bvDanger, theme = th,
                   onPress = proc () {.closure.} = rt.quit = true)
        ], theme = th)
      ])
    ], theme = th))
  elif state.tab == 1'i32:
    content.add(uiSection("tuiData", "Data & Charts", children = @[
      uiBarChart("tuiBars", @[3.0'f32, 7.0'f32, 4.0'f32, 9.0'f32, 5.0'f32], theme = th),
      uiSparkline("tuiSpark", @[2.0'f32, 4.0'f32, 3.0'f32, 7.0'f32, 6.0'f32], theme = th),
      uiTable("tuiTable",
        @[TableColSpec(title: "Name", width: 120.0'f32, align: taLeft, sortable: true),
          TableColSpec(title: "Role", width: 100.0'f32, align: taLeft, sortable: true)],
        @[@["Ada", "Admin"], @["Linus", "Editor"], @["Grace", "Viewer"]], theme = th)
    ], theme = th))
  else:
    content.add(uiSection("tuiForms", "Forms & Feedback", children = @[
      uiBanner("tuiBanner", "Form demo — Tab focuses, Enter activates", ktnPrimary, theme = th),
      uiCard("tuiForm", title = "Profile", theme = th, children = @[
        uiSelect("Role", @["Admin", "Editor", "Viewer"], 0'i32, theme = th),
        uiSlider("Density", 0.62'f32, theme = th),
        uiHStack(@[
          uiCheckbox("Strict mode", checked = true, theme = th),
          uiSwitch("Notifications", true, theme = th)
        ], theme = th),
        uiHStack(@[
          uiButton("Save", id = "tuiSave", variant = bvPrimary, theme = th,
                   onPress = proc () {.closure.} = state.tab = 0'i32),
          uiButton("Quit", id = "tuiQuit2", variant = bvDanger, theme = th,
                   onPress = proc () {.closure.} = rt.quit = true)
        ], theme = th)
      ])
    ], theme = th))
  uiPage(id = "tuiPage", title = "wisp tui", width = rt.width,
    content = uiVStack(content, gap = kspLg, theme = th),
    sidebar = uiNavList("tuiNav", @["Home", "Data", "Forms"], state.tab,
      onEvent = proc (ev: UiEvent) {.closure.} =
        if ev.kind == evClick and ev.targetId == "tuiNav:tab:1": state.tab = 1'i32
        elif ev.kind == evClick and ev.targetId == "tuiNav:tab:2": state.tab = 2'i32
        elif ev.kind == evClick and ev.targetId == "tuiNav:tab:0": state.tab = 0'i32,
      theme = th),
    footer = uiHStack(@[
      uiStatusDot("tuiDot", ktnSuccess, theme = th),
      uiText($rt.cols & "x" & $rt.rows & " · " & colorModeLabel(rt.colorMode) &
             " · " & "SGR mouse · diff frames" &
             " · Tab focus · Enter activate · Esc back · Ctrl+C quit", ktrCaption,
             th.textMuted, theme = th)
    ], theme = th),
    theme = th)

proc main() {.raises.} =
  let st = initAppState("wisp-tui-playground")
  let state = TuiState(tab: int32(st.stateGetInt("ui.tab", 0)),
                       light: st.stateGetBool("theme.light", false), state: st)
  runWispTuiApp(
    themeProvider = proc (): ThemeData {.closure.} = themeFrom(state),
    build = proc (rt: WispTuiRuntime; th: ThemeData): Widget {.closure.} =
      discard th
      buildTui(state, rt), appState = st)

when isMainModule:
  try:
    main()
  except ErrorCode:
    quit(1)
