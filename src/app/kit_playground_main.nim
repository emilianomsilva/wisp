## Kit playground: compact demo of the high-level UI kit + reusable app runtime.
## Shows semantic text roles, tokens, forms, data widgets, charts, feedback,
## overlay dialog and live theme switching. Run with: nimony c -r src/app/kit_playground_main.nim

import std/[os, strutils, syncio]
import contracts/[events, geometry, style, widget_types]
import widgets/widgets
import ./[runtime_state, wisp_runtime]

const ThemesJson = slurp("../../assets/wisp_themes.json")

type
  PlaygroundState = ref object
    light: bool
    tab: int32
    state: nil AppState
    darkMode: bool
    name: string
    showConfirm: bool
    tags: seq[string]
    toastOn: bool

proc themeFrom(state: PlaygroundState): ThemeData =
  runtimeTheme(ThemesJson, state.light)

proc buildPlayground(state: PlaygroundState; width: float32): Widget =
  let th = themeFrom(state)
  let nav = uiNavList("pgNav", @["Overview", "Components", "Data"], state.tab,
    onEvent = proc (ev: UiEvent) {.closure.} =
      if ev.kind == evClick and ev.targetId.startsWith("pgNav:tab:"):
        let suffix = ev.targetId["pgNav:tab:".len .. ^1]
        if suffix.len == 1:
          state.tab = int32(ord(suffix[0]) - ord('0'))
          let st = state.state
          if st != nil: st.stateSetInt("ui.tab", int64(state.tab)))
  let headerActions = @[
    uiButton(if state.light: "Dark" else: "Light", id = "pgTheme", variant = bvGhost,
      iconName = if state.light: "moon" else: "sun",
      onPress = proc () {.closure.} =
        state.light = not state.light
        let st = state.state
        if st != nil: st.stateSetBool("theme.light", state.light)),
    uiButton("Quit", id = "pgQuit", variant = bvDanger,
      onPress = proc () {.closure.} = state.toastOn = true)
  ]
  var content: seq[Widget] = @[]
  if state.tab == 0'i32:
    content.add(uiSection("pgStats", "Overview", @[
      uiHStack(@[
        expanded(child = uiStatCard("pgStat1", "Active users", "12,480", "+4.2% this week")),
        expanded(child = uiStatCard("pgStat2", "Uptime", "99.98%", "30-day rolling")),
        expanded(child = uiStatCard("pgStat3", "Requests", "1.2M", "p95 42 ms"))
      ]),
      uiCard("pgChart", title = "Traffic", subtitle = "Last 12 periods", children = @[
        uiBarChart("pgBars", @[12.0'f32, 18.0'f32, 9.0'f32, 24.0'f32, 30.0'f32, 22.0'f32, 35.0'f32]),
        uiSparkline("pgSpark", @[1.0'f32, 3.0'f32, 2.0'f32, 5.0'f32, 4.0'f32, 7.0'f32], tone = ktnSuccess)
      ]),
      uiToast("pgToast", "Theme file reload: set WISP_THEME_FILE to preview live.", tone = ktnInfo)
    ]))
  elif state.tab == 1'i32:
    content.add(uiSection("pgForms", "Forms & controls",
      description = "Every control is tokenized; state is plain closure-driven Nim.", children = @[
      uiCard("pgFormCard", title = "Profile", subtitle = "Tokens drive all styling", children = @[
        uiTextField("Name", placeholder = "Ada Lovelace", helper = "Shown on your profile"),
        uiPasswordField("Password", helper = "At least 8 characters"),
        uiNumberField("pgNumber", "Seats", value = 3.0'f32),
        uiSelect("Role", @["Admin", "Editor", "Viewer"], 0),
        uiTagInput("pgTags", @["nim", "native", "gui"]),
        uiSwitch("Dark mode", true),
        uiCheckbox("Email notifications", true),
        uiSlider("pgVolume", 62.0'f32),
        uiHStack(@[
          uiButton("Save", id = "pgSave", variant = bvPrimary, iconName = "check"),
          uiButton("Cancel", id = "pgCancel", variant = bvGhost),
          uiButton("Saving...", id = "pgLoad", variant = bvPrimary, loading = true)
        ])
      ]),
      uiHStack(@[
        uiSpinner("pgSpin"), uiSkeleton("pgSkel", w = 140.0'f32, h = 16.0'f32),
        uiGauge("pgGauge", 0.72'f32, label = "72%")
      ]),
      uiBanner("pgWarn", "Remember to review before publishing.", tone = ktnWarning)
    ]))
  else:
    content.add(uiSection("pgData", "Data & content", children = @[
      uiCard("pgGridCard", title = "Data grid", subtitle = "Sorted + paginated helper", children = @[
        uiDataGrid("pgGrid",
          columns = @[TableColSpec(title: "Name", width: 200.0'f32, align: taLeft, sortable: true),
                      TableColSpec(title: "Role", width: 160.0'f32, align: taLeft, sortable: true)],
          rows = @[@["Ada", "Admin"], @["Linus", "Editor"], @["Grace", "Viewer"],
                   @["Alan", "Admin"], @["Barbara", "Editor"]],
          sortCol = 0'i32, pageSize = 3'i32)
      ]),
      uiHStack(@[
        expanded(child = uiCard("pgTreeCard", title = "Tree", children = @[
          uiTree("pgTree", @[
            KitTreeNode(id: "t1", label: "src", expanded: true, children: @[
              KitTreeNode(id: "t2", label: "widgets", children: @[
                KitTreeNode(id: "t3", label: "kit.nim"),
                KitTreeNode(id: "t4", label: "kit_forms.nim")
              ]),
              KitTreeNode(id: "t5", label: "app")
            ])
          ])
        ])),
        expanded(child = uiCard("pgDiffCard", title = "Diff", children = @[
          uiDiffViewer("pgDiff", @[
            KitDiffLine(text: "  proc uiButton", kind: kdkSame),
            KitDiffLine(text: "+   loading: bool", kind: kdkAdded),
            KitDiffLine(text: "-   raw literal", kind: kdkRemoved)
          ])
        ]))
      ]),
      uiCard("pgMdCard", title = "Markdown", children = @[
        uiMarkdown("pgMd", "# Heading\n- item one\n- item two\n> quoted note")
      ]),
      uiHStack(@[
        uiBreadcrumbs("pgCrumbs", @["Home", "Components", "Data"]),
        uiAvatarGroup("pgAvatars", @["AD", "LI", "GH", "AT", "BJ"]),
        uiStatusDot("pgDot", ktnSuccess)
      ])
    ]))
  let footer = uiHStack(@[
    uiStatusDot("pgFootDot", ktnSuccess),
    uiText("wisp kit playground · reusable runtime", ktrCaption, th.textMuted, theme = th),
    uiSpacer(kspSm)
  ], id = "pgFooter", theme = th)
  let page = uiPage(id = "pgPage", title = "wisp kit", content = uiVStack(content, gap = kspLg, theme = th),
                    sidebar = nav, footer = footer, topActions = headerActions,
                    breadcrumbs = @["Suite", "Kit playground"], width = width, theme = th)
  var root: seq[Widget] = @[page]
  if state.toastOn:
    root.add(align(1.0'f32, 1.0'f32, uiDialog("pgConfirm", title = "Quit playground",
      content = uiVStack(@[
        uiText("This is a demo confirmation dialog.", ktrBody, th.textMuted, theme = th),
        uiHStack(@[
          uiButton("Stay", id = "pgStay", variant = bvGhost,
            onPress = proc () {.closure.} = state.toastOn = false),
          uiButton("Close window", id = "pgClose", variant = bvDanger,
            onPress = proc () {.closure.} = state.toastOn = false)
        ])
      ], theme = th), theme = th, open = true), id = "pgOverlay"))
  stack(id = "pgRoot", alignX = 0.5'f32, alignY = 0.5'f32, children = root)

proc main() {.raises.} =
  let st = initAppState("wisp-kit-playground")
  let state = PlaygroundState(tab: int32(st.stateGetInt("ui.tab", 0)),
                              light: st.stateGetBool("theme.light", false),
                              state: st, darkMode: true, name: "Ada",
                              tags: @["nim", "native", "gui"])
  runWispApp(title = "wisp kit playground", width = 1180'i32, height = 780'i32,
             minW = 840'i32, minH = 560'i32,
             stateId = "wisp-kit-playground", appState = st,
             themeProvider = proc (): ThemeData {.closure.} = themeFrom(state),
             build = proc (rt: WispRuntime; th: ThemeData): Widget {.closure.} =
               discard th
               buildPlayground(state, rt.width))

when isMainModule:
  try:
    main()
  except ErrorCode:
    quit(1)
