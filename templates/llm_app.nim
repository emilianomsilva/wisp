## Minimal LLM-friendly wisp app template (copy, rename, build in minutes).
## Uses only the high-level kit + shared runtime: automatic window size,
## theme/draft persistence (runtime_state.nim), default app icon, compact
## window controls, zero idle CPU. Compile:
##   nimony c -r templates/llm_app.nim
## Verification loop:
##   nimony c -r tools/ui_lint.nim
##   nimony check --fullCheck templates/llm_app.nim
##   nimony c -r src/app/ui_snapshot_main.nim build/llm_snapshot.ppm

import std/[os, strutils, syncio]
import contracts/[events, geometry, style, widget_types]
import widgets/widgets
import app/[runtime_state, wisp_runtime]

const ThemesJson = slurp("../assets/wisp_themes.json")

type
  AppModel = ref object
    light: bool
    count: int32
    draft: string
    state: AppState

proc modelTheme(m: AppModel): ThemeData =
  runtimeTheme(ThemesJson, m.light)

proc buildApp(m: AppModel; th: ThemeData): Widget =
  useKitTheme(th)
  let status = if m.count == 1'i32: "1 click" else: $m.count & " clicks"
  let page = uiPage(
    id = "appPage",
    title = "My wisp app",
    sidebar = uiNavList("appNav", @["Home", "Settings"], 0),
    breadcrumbs = @["Home"],
    content = uiVStack(@[
      uiSection("homeSection", "Hello, wisp",
        description = "Every widget below is token-driven and keyboard accessible.",
        children = @[
          uiCard("counterCard", title = "Counter", children = @[
            uiHStack(@[
              uiStatCard("countStat", "Clicks", $m.count),
              uiButton("Increment", id = "incBtn", variant = bvPrimary,
                onPress = proc () {.closure.} = m.count += 1'i32),
              uiButton("Reset", id = "resetBtn", variant = bvGhost,
                onPress = proc () {.closure.} = m.count = 0'i32)
            ])
          ]),
          uiCard("formCard", title = "Form", children = @[
            uiTextField("Notes", placeholder = "Type a note...",
              onEvent = proc (ev: UiEvent) {.closure.} =
                if ev.kind == evChange: m.draft = ev.payload) ,
            uiHStack(@[
              uiButton("Save draft", id = "saveBtn", variant = bvPrimary,
                onPress = proc () {.closure.} =
                  m.state.stateSet("draft", m.draft)
                  m.state.stateSetInt("count", int64(m.count))),
              uiButton(if m.light: "Dark theme" else: "Light theme",
                id = "themeBtn", variant = bvGhost,
                onPress = proc () {.closure.} =
                  m.light = not m.light
                  m.state.stateSetBool("theme.light", m.light))
            ])
          ])
        ])
    ], gap = kspLg, theme = th),
    footer = uiHStack(@[
      uiStatusDot("appDot", ktnSuccess),
      uiText(status & " · draft " & (if m.draft.len > 0: "saved" else: "empty"),
             ktrCaption, th.textMuted, theme = th)
    ], theme = th),
    topActions = @[
      uiButton("Quit", id = "quitBtn", variant = bvDanger,
        onPress = proc () {.closure.} = discard)
    ],
    theme = th)
  page

proc main() {.raises.} =
  let st = initAppState("my-wisp-app")
  let model = AppModel(light: st.stateGetBool("theme.light", false),
                       count: int32(st.stateGetInt("count", 0)),
                       draft: st.stateGet("draft", ""),
                       state: st)
  runWispApp(title = "My wisp app", width = 1080'i32, height = 720'i32,
             minW = 760'i32, minH = 520'i32,
             stateId = "my-wisp-app", appState = st,
             themeProvider = proc (): ThemeData {.closure.} = modelTheme(model),
             build = proc (rt: WispRuntime; th: ThemeData): Widget {.closure.} =
               discard rt
               buildApp(model, th))

when isMainModule:
  try:
    main()
  except ErrorCode:
    quit(1)
