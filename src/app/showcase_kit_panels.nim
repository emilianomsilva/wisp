## Comprehensive showcase panels: kit widgets, theme packs + live tweaks,
## TUI preview, and benchmark report. Layer 4 (app).

import std/[monotimes, strutils, tables, unicode]
import contracts/[draw_cmd, events, geometry, i18n_types, nodes, scene_types, style,
                  widget_types]
import core/[animator, draw_builder, overlay]
import backends/[font_stb, platform_tui, render_tui]
import widgets/widgets
import ./[showcase_bench, showcase_tui_preview]

type
  ShowcaseKitState* = ref object
    themeFamily*: string
    themeCycle*: int32
    compact*: bool
    radiusOverride*: float32
    spacingOverride*: float32
    borderOverride*: float32
    tuiTruecolor*: bool
    selectedColor*: int32
    selectedRow*: int32
    page*: int32
    codeReadOnly*: bool
    benchReport*: string
    liveStats*: string
    benchCopyNote*: string
    clipboard*: ClipboardOps
    edText*: string
    edPath*: string
    edMode*: int32
    edPreviewOpen*: bool
    edDirty*: bool
    edStatus*: string
    edStatusError*: bool
    edFind*: string
    edReplace*: string

proc initShowcaseKitState*(): ShowcaseKitState =
  ShowcaseKitState(themeFamily: "", themeCycle: 0'i32, compact: false,
    radiusOverride: -1.0'f32, spacingOverride: -1.0'f32, borderOverride: -1.0'f32,
    tuiTruecolor: true, selectedColor: 0'i32, selectedRow: -1'i32, page: 0'i32,
    codeReadOnly: true, benchReport: "", liveStats: "", benchCopyNote: "",
    clipboard: ClipboardOps(
      getText: proc (): string {.closure, gcsafe, raises: [].} = "",
      setText: proc (text: string) {.closure, gcsafe, raises: [].} = discard text),
    edText: "", edPath: "", edMode: 0'i32, edPreviewOpen: true, edDirty: false,
    edStatus: "Ready", edStatusError: false, edFind: "", edReplace: "")

proc showcaseTheme*(kit: ShowcaseKitState; base: ThemeData; useLight: bool): ThemeData =
  ## Applies selected theme pack + live tweaks (compact/radius/spacing/border).
  result = if kit != nil and kit.themeFamily.len > 0:
             themeByName(kit.themeFamily, useLight)
           else: base
  if kit == nil: return
  if kit.compact: result = withDensity(result, true)
  if kit.radiusOverride >= 0.0'f32:
    let r = kit.radiusOverride
    result.radiusMd = r
    result.radiusSm = max(0.0'f32, r * 0.6'f32)
    result.radiusLg = r * 1.6'f32
    result.radiusXl = r * 2.4'f32
  if kit.spacingOverride > 0.0'f32:
    let s = kit.spacingOverride
    result.spacingMd = s
    result.spacingXs = max(1.0'f32, s * 0.25'f32)
    result.spacingSm = max(2.0'f32, s * 0.5'f32)
    result.spacingLg = s * 1.5'f32
    result.spacingXl = s * 2.0'f32
  if kit.borderOverride >= 0.0'f32:
    result.borderWidth = kit.borderOverride
    result.borderWidthFocus = max(1.0'f32, kit.borderOverride * 2.0'f32)
    result.focusRingWidth = max(1.0'f32, kit.borderOverride * 2.0'f32)

proc statusDotProxy(th: ThemeData): Widget =
  uiStatusDot("kitStatusDot", ktnSuccess, theme = th)

proc buildKitWidgetsTab*(kit: ShowcaseKitState; th: ThemeData): seq[Widget] =
  let cols = @[TableColSpec(title: "Name", width: 180.0'f32, align: taLeft, sortable: true),
               TableColSpec(title: "Role", width: 140.0'f32, align: taLeft, sortable: true),
               TableColSpec(title: "Status", width: 120.0'f32, align: taLeft, sortable: true)]
  let rows = @[@["Ada Lovelace", "Admin", "Active"], @["Linus Torvalds", "Editor", "Away"],
               @["Grace Hopper", "Viewer", "Active"], @["Alan Turing", "Admin", "Active"],
               @["Barbara Liskov", "Editor", "Offline"]]
  @[
    uiSection("kitTypo", "Typography, buttons & icons",
      description = "Semantic text roles, icon names, loading states and pressed feedback.", children = @[
      uiCard("kitTypoCard", children = @[
        uiText("Display — semantic role", ktrDisplay),
        uiHStack(@[uiText("Headline", ktrHeadline), uiText("Title", ktrTitle),
                   uiText("Subtitle", ktrSubtitle), uiText("Body", ktrBody),
                   uiText("Label", ktrLabel), uiText("Caption", ktrCaption),
                   uiText("code()", ktrCode)]),
        uiHStack(@[
          uiButton("Primary", id = "kitBtnP", variant = bvPrimary, iconName = "check"),
          uiButton("Default", id = "kitBtnD", variant = bvDefault, iconName = "save"),
          uiButton("Ghost", id = "kitBtnG", variant = bvGhost),
          uiButton("Danger", id = "kitBtnX", variant = bvDanger, iconName = "trash"),
          uiButton("Loading", id = "kitBtnL", variant = bvPrimary, loading = true)
        ]),
        uiHStack(@[uiIconByName("settings", label = "Settings"),
                   uiIconByName("search", label = "Search"),
                   uiIconByName("star", label = "Star"),
                   uiIconByName("sun", label = "Theme")]),
        uiHStack(@[chip(id = "kitChip1", label = "selected", selected = true, theme = th),
                   badge(id = "kitBadge", label = "9+", theme = th),
                   avatar(id = "kitAvatar", initials = "WL", theme = th),
                   statusDotProxy(th)])
      ])
    ]),
    uiSection("kitForms", "Forms & controls",
      description = "Password, number, tags, combobox, autocomplete, color, date range and validation.", children = @[
      uiCard("kitFormsCard", children = @[
        uiHStack(@[
          expanded(child = uiTextField("Name", placeholder = "Ada Lovelace", helper = "Run-safe UTF-8")),
          expanded(child = uiPasswordField("Password", helper = "At least 8 characters"))
        ]),
        uiHStack(@[
          expanded(child = uiNumberField("kitNumber", "Seats", value = 3.0'f32)),
          expanded(child = uiSelect("Role", @["Admin", "Editor", "Viewer"], 0)),
          expanded(child = uiCombobox("kitCombo", "Filter role", @["Admin", "Editor", "Viewer"], 0, query = "e"))
        ]),
        uiHStack(@[
          expanded(child = uiAutocomplete("kitAuto", @["Ada", "Linus", "Grace"], query = "a")),
          expanded(child = uiTagInput("kitTags", @["nim", "native", "gui"]))
        ]),
        uiHStack(@[
          expanded(child = uiSwitch("Dark mode", true)),
          expanded(child = uiCheckbox("Notifications", true)),
          expanded(child = uiSlider("kitSlider", 62.0'f32))
        ]),
        uiForm("kitForm", @[uiTextField("Email", placeholder = "ada@example.com")],
               @["Email is required"]),
        uiDateRange("kitRange", 2026, 12, 1, 2026, 12, 31),
        uiColorPicker("kitColors", @[th.accent, th.success, th.warning, th.danger],
                      kit.selectedColor, showHex = true, showAlpha = true,
                      onSelect = proc (i: int32) {.closure.} = kit.selectedColor = i),
        uiColorField("kitColorField", th.accent, label = "Accent", showAlpha = true),
        uiDropZone("kitDrop", hint = "PNG, SVG, JSON · 12 MB max")
      ]),
      uiCommandPalette("kitPalette", @["Open file", "Save", "Toggle theme", "Quit"], query = "s")
    ]),
    uiSection("kitFeedback", "Feedback & loading", children = @[
      uiHStack(@[
        uiCard("kitSpinCard", title = "Spinner", children = @[uiSpinner("kitSpin")]),
        uiCard("kitSkelCard", title = "Skeletons", children = @[
          uiSkeletonAvatar("kitSkelAv"), uiSkeletonText("kitSkelTxt", lines = 3'i32)]),
        uiCard("kitBannerCard", title = "Banners", children = @[
          uiBanner("kitBan1", "Saved successfully", tone = ktnSuccess),
          uiBanner("kitBan2", "Check your input", tone = ktnWarning)])
      ]),
      uiToast("kitToast", "Theme file reload enabled via WISP_THEME_FILE", tone = ktnInfo),
      uiEmptyState("kitEmpty", "Nothing selected", "Choose an item to see details")
    ]),
    uiSection("kitData", "Data, code & content", children = @[
      uiCard("kitGridCard", title = "Data grid", subtitle = "Sortable headers, row selection, column resize", children = @[
        uiDataGrid("kitGrid", cols, rows, sortCol = 0'i32, pageSize = 3'i32,
                   selectedRow = kit.selectedRow)
      ]),
      uiHStack(@[
        expanded(child = uiCard("kitTreeCard", title = "Tree", children = @[
          uiTree("kitTree", @[
            KitTreeNode(id: "kt1", label: "src", expanded: true, children: @[
              KitTreeNode(id: "kt2", label: "widgets", children: @[
                KitTreeNode(id: "kt3", label: "kit.nim"), KitTreeNode(id: "kt4", label: "kit_forms.nim")]),
              KitTreeNode(id: "kt5", label: "app")])])])),
        expanded(child = uiCard("kitDiffCard", title = "Diff", children = @[
          uiDiffViewer("kitDiff", @[KitDiffLine(text: "  proc uiButton", kind: kdkSame),
            KitDiffLine(text: "+   loading: bool", kind: kdkAdded),
            KitDiffLine(text: "-   raw literal", kind: kdkRemoved)])])),
        expanded(child = uiCard("kitCodeCard", title = "Highlighted code", children = @[
          uiCodeView("kitCode", "proc main() =\n  echo \"hi\" # comment", theme = th)]))
      ]),
      uiHStack(@[
        expanded(child = uiCard("kitMdCard", title = "Markdown", children = @[
          uiMarkdown("kitMd", "# Heading\n- item **bold** and `code`\n- [x] task done\n> quote")])),
        expanded(child = uiCard("kitSortCard", title = "Sortable list", children = @[
          uiSortableList("kitSort", @["one", "two", "three"])]))
      ]),
      uiHStack(@[
        uiBreadcrumbs("kitCrumbs", @["Home", "Kit", "Data"]),
        uiAvatarGroup("kitAvatars", @["AD", "LI", "GH", "AT", "BJ"]),
        uiStatusDot("kitDot", ktnSuccess), uiPagination("kitPager", 0'i32, 4'i32)
      ])
    ]),
    uiSection("kitCharts", "Charts & gauges", children = @[
      uiHStack(@[
        expanded(child = uiCard("kitBarCard", title = "Bar chart", children = @[
          uiBarChart("kitBars", @[12.0'f32, 18.0'f32, 9.0'f32, 24.0'f32, 30.0'f32, 22.0'f32, 35.0'f32])])),
        expanded(child = uiCard("kitSparkCard", title = "Sparkline / line", children = @[
          uiLineChart("kitLine", @[1.0'f32, 3.0'f32, 2.0'f32, 5.0'f32, 4.0'f32, 7.0'f32], tone = ktnSuccess)])),
        expanded(child = uiCard("kitGaugeCard", title = "Gauge / donut", children = @[
          uiDonutChart("kitDonut", 0.72'f32, label = "72%")]))
      ])
    ]),
    uiSection("kitChrome", "Toolbar, menus & split pane", children = @[
      uiToolbar("kitToolbar", "Toolbar", @[uiButton("New", id = "kitTb1"),
        uiButton("Open", id = "kitTb2"), uiButton("Save", id = "kitTb3", variant = bvPrimary)]),
      uiMenuBar("kitMenu", @["File", "Edit", "View", "Help"], 0'i32),
      uiSplitPane("kitSplit", uiCard("kitSplitL", children = @[uiText("Left pane", ktrTitle)]),
                  uiCard("kitSplitR", children = @[uiText("Right pane", ktrTitle)]), 0.4'f32),
      uiResponsive(640.0'f32, uiBanner("kitRespN", "Narrow layout", ktnPrimary),
                   uiBanner("kitRespW", "Wide layout", ktnNeutral))
    ])
  ]

proc themeSwatch(id: string; c: Color; th: ThemeData): Widget =
  let w = 18.0'f32
  let h = 14.0'f32
  container(id = id, bg = c, border = th.border, borderWidth = 0.0'f32,
            radius = max(2.0'f32, th.radiusSm * 0.5'f32),
            fixedW = w, fixedH = h, theme = th, child = sizedBox(w = w, h = h))

proc themePackCard(kit: ShowcaseKitState; packId: string; th: ThemeData): Widget =
  ## One live mini-preview per theme pack (17 packs) with an Apply button.
  ## Separate proc frame so each closure captures its own pack id.
  let pid = packId
  let p = themeByName(pid)
  let info = themePackInfo(pid)
  let selected = kit.themeFamily.toLowerAscii() == pid.toLowerAscii()
  let title = if info.name.len > 0: info.name else: pid
  let appearance = if info.appearance.len > 0: info.appearance else: "dark"
  let swatches = uiHStack(@[
    themeSwatch("thSwBg_" & pid, p.bgApp, p),
    themeSwatch("thSwSurf_" & pid, p.bgSurface, p),
    themeSwatch("thSwAcc_" & pid, p.accent, p),
    themeSwatch("thSwTxt_" & pid, p.textMain, p),
    themeSwatch("thSwWarn_" & pid, p.warning, p)
  ], gap = kspXs, theme = p)
  let btn = uiButton(if selected: "Active" else: "Apply",
    id = kitId("thPack_", pid),
    variant = (if selected: bvPrimary else: bvDefault),
    theme = p,
    onPress = proc () {.closure.} = kit.themeFamily = pid)
  container(id = "thPackCard_" & pid, bg = p.bgApp,
            border = (if selected: p.accent else: p.border),
            borderWidth = (if selected: max(2.0'f32, th.borderWidthFocus) else: th.borderWidth),
            radius = th.radiusMd, padding = padAll(th.spacingSm),
            fixedW = 178.0'f32, theme = th,
            child = uiVStack(gap = kspXs, theme = p, children = @[
              swatches,
              uiText(title, ktrLabel, p.textMain, theme = p),
              uiText(pid & " · " & appearance, ktrCaption, p.textMuted, theme = p),
              btn
            ]))

proc buildThemeTab*(kit: ShowcaseKitState; th: ThemeData; useLight: bool): seq[Widget] =
  let ids = availableThemeIds()
  var packCards: seq[Widget] = @[]
  for id in ids:
    packCards.add(themePackCard(kit, id, th))
  var swatchSeq: seq[Color] = @[th.accent, th.success, th.warning, th.danger, th.info,
                                th.bgApp, th.bgSurface, th.bgElevated, th.border, th.textMain]
  var curThemeName = "Obsidian / Porcelain (default)"
  if kit.themeFamily.len > 0:
    let info = themePackInfo(kit.themeFamily)
    curThemeName = if info.name.len > 0: info.name & " (" & kit.themeFamily & ")" else: kit.themeFamily
  @[
    uiSection("thPacks", "Theme packs (17 FOSS-style palettes)",
      description = "Live preview cards for every pack: click Apply to switch instantly, all tokens remain strict-JSON driven.",
      children = @[
        uiCard("thPackCard", title = curThemeName,
          subtitle = "Current mode: " & (if useLight: "Light" else: "Dark") & " · " & $ids.len & " packs available",
          children = @[
            uiHStack(@[
              uiButton("Default (Obsidian / Porcelain)", id = "thPackDefault",
                variant = (if kit.themeFamily.len == 0: bvPrimary else: bvDefault),
                theme = th,
                onPress = proc () {.closure.} = kit.themeFamily = "")
            ], theme = th),
            wrap(id = "thPackWrap", gap = th.spacingSm, children = packCards)
          ])
      ]),
    uiSection("thTweaks", "Live token tweaks",
      description = "Tweak radius, spacing, stroke width and density without editing JSON.", children = @[
        uiCard("thTweakCard", children = @[
          uiHStack(@[
            uiSwitch("Compact density", kit.compact,
              onChange = proc (on: bool) {.closure.} = kit.compact = on),
            uiButton("Reset tweaks", id = "thReset", variant = bvGhost,
              onPress = proc () {.closure.} =
                kit.compact = false; kit.radiusOverride = -1.0'f32
                kit.spacingOverride = -1.0'f32; kit.borderOverride = -1.0'f32)
          ]),
          uiSlider("thRadius", (if kit.radiusOverride >= 0.0'f32: kit.radiusOverride else: th.radiusMd),
                   minValue = 0.0'f32, maxValue = 24.0'f32,
                   onChange = proc (ratio: float32) {.closure.} = kit.radiusOverride = ratio * 24.0'f32),
          uiSlider("thSpacing", (if kit.spacingOverride > 0.0'f32: kit.spacingOverride else: th.spacingMd),
                   minValue = 6.0'f32, maxValue = 32.0'f32,
                   onChange = proc (ratio: float32) {.closure.} = kit.spacingOverride = 6.0'f32 + ratio * 26.0'f32),
          uiSlider("thBorder", (if kit.borderOverride >= 0.0'f32: kit.borderOverride else: th.borderWidth),
                   minValue = 0.0'f32, maxValue = 4.0'f32,
                   onChange = proc (ratio: float32) {.closure.} = kit.borderOverride = ratio * 4.0'f32),
          uiHStack(@[uiText("radiusMd=" & $th.radiusMd & " spacingMd=" & $th.spacingMd &
                            " borderWidth=" & $th.borderWidth, ktrCaption, th.textMuted),
                     uiText("compact=" & $kit.compact, ktrCaption, th.textMuted)])
        ]),
        uiCard("thPaletteCard", title = "Current palette", children = @[
          uiColorPicker("thPalette", swatchSeq, 0, showHex = true, showAlpha = false)
        ])
      ])
  ]

proc tuiTitleDot(id: string; c: Color; th: ThemeData): Widget =
  container(id = id, bg = c, radius = 4.0'f32, fixedW = 8.0'f32, fixedH = 8.0'f32,
            theme = th, child = sizedBox(w = 8.0'f32, h = 8.0'f32))

proc buildTuiTab*(kit: ShowcaseKitState; th: ThemeData; measure: TextMeasurer): seq[Widget] {.raises.} =
  let prev = buildTuiPreview(kit.page, th, measure)
  var textRows: seq[Widget] = @[]
  for i, line in prev.lines:
    var w = uiText(line, ktrCode, th.textMain, id = "tuiLine" & $i, theme = th)
    w.styleNormal.fontSize = th.fontSizeXs
    w.styleNormal.lineHeight = max(th.fontSizeXs, th.fontSizeXs * th.lineHeightRatio)
    w.fixedW = -1.0'f32
    w.overflowPolicy = opClip
    textRows.add(w)
  let titleBar = uiHStack(@[
      tuiTitleDot("tuiDotR", th.danger, th), tuiTitleDot("tuiDotY", th.warning, th),
      tuiTitleDot("tuiDotG", th.success, th),
      uiText("tui — " & prev.title & " · " & $TuiPreviewCols & "×" & $TuiPreviewRows &
             " cells · " & describeTuiBackend(), ktrCaption, th.textMuted, theme = th)
    ], gap = kspXs, theme = th)
  let paletteRow = uiHStack(@[
      themeSwatch("tuiPalBg", th.bgApp, th),
      themeSwatch("tuiPalSurf", th.bgSurface, th),
      themeSwatch("tuiPalAcc", th.accent, th),
      themeSwatch("tuiPalWarn", th.warning, th),
      themeSwatch("tuiPalTxt", th.textMain, th),
      uiText("palette synced from active strict-JSON theme", ktrCaption, th.textMuted, theme = th)
    ], gap = kspXs, theme = th)
  @[
    uiSection("tuiPanel", "TUI panel",
      description = "Terminal-cell renderer with box-drawing junctions, Unicode width, SGR mouse, diff frames and truecolor/256/16 palettes.",
      children = @[
        uiHStack(@[
          uiButton("Prev screen", id = "tuiPrev", variant = bvDefault, iconName = "arrow-left",
            theme = th, onPress = proc () {.closure.} =
              kit.page = (kit.page + TuiPageCount - 1'i32) mod TuiPageCount),
          uiButton("Next screen", id = "tuiNext", variant = bvPrimary, iconName = "arrow-right",
            theme = th, onPress = proc () {.closure.} =
              kit.page = (kit.page + 1'i32) mod TuiPageCount),
          uiSwitch("Truecolor ANSI", kit.tuiTruecolor, theme = th,
            onChange = proc (on: bool) {.closure.} = kit.tuiTruecolor = on),
          uiText("WISP_TUI_COLOR=truecolor|256|16", ktrCaption, th.textMuted, theme = th)
        ], gap = kspSm, theme = th),
        uiHStack(@[uiText(prev.stats, ktrCaption, th.textMuted, theme = th)], theme = th),
        uiCard("tuiPreviewCard", title = "Live terminal-cell preview · " & prev.title,
          subtitle = "Run: nimony c -r src/app/tui_playground_main.nim  (Ctrl+C exits · WISP_THEME=...)",
          theme = th, children = @[
            paletteRow,
            container(id = "tuiScreen", bg = th.bgApp, border = th.border,
              borderWidth = th.borderWidth, radius = th.radiusMd, theme = th,
              padding = padAll(th.spacingSm),
              child = column(id = "tuiScreenCol", gap = 2.0'f32, children = @[
                titleBar,
                container(id = "tuiScreenBody", bg = th.bgApp, theme = th,
                  padding = padAll(th.spacingXs),
                  child = column(id = "tuiScreenLines", gap = 0.0'f32, children = textRows))
              ]))
          ])
      ])
  ]

proc benchmarkCopyText*(kit: ShowcaseKitState): string =
  ## Full benchmark text copied by the showcase Copy button: report + live stats.
  result = "=== wisp showcase benchmark report ===\n"
  if kit.benchReport.len > 0:
    result.add(kit.benchReport)
  else:
    result.add("(not run yet — press 'Run full benchmark')\n")
  result.add("\n=== wisp showcase live runtime stats ===\n")
  if kit.liveStats.len > 0:
    result.add(kit.liveStats)
  else:
    result.add("(no live stats yet)\n")

proc buildBenchmarkTab*(kit: ShowcaseKitState; th: ThemeData; measure: TextMeasurer;
                        font: FontEngine): seq[Widget] =
  var report = kit.benchReport
  var copyNote = kit.benchCopyNote
  if report.len == 0:
    report = "Press 'Run full benchmark' to measure layout, draw, TUI, CPU raster, 2D/3D and theme packs."
    copyNote = ""
  var lines: seq[Widget] = @[]
  var lnIdx = 0
  for ln in report.splitLines():
    lines.add(uiText(ln, ktrCode, th.textMain, id = "benchLine" & $lnIdx, theme = th))
    inc lnIdx
  @[
    uiSection("benchPanel", "Benchmark all features",
      description = "Headless timings for the showcase pipeline (also runnable with WISP_SHOWCASE_BENCH=1).",
      children = @[
        uiHStack(@[
          uiButton("Run full benchmark", id = "benchRun", variant = bvPrimary,
            iconName = "play", onPress = proc () {.closure.} =
              try:
                kit.benchReport = runShowcaseBenchmark(font, measure, th)
                kit.benchCopyNote = ""
              except ErrorCode:
                kit.benchReport = "benchmark failed"),
          uiButton("Copy benchmark text", id = "benchCopy", variant = bvDefault,
            onPress = proc () {.closure.} =
              let payload = benchmarkCopyText(kit)
              kit.clipboard.setText(payload)
              kit.benchCopyNote = "Copied " & $payload.len & " bytes (report + live stats) to clipboard"),
          uiButton("Clear", id = "benchClear", variant = bvGhost,
            onPress = proc () {.closure.} =
              kit.benchReport = ""
              kit.benchCopyNote = "")
        ]),
        uiText(copyNote, ktrCaption, th.success, id = "benchCopyNote", theme = th),
        uiCard("benchLiveCard", title = "Live runtime stats",
          children = @[uiText(kit.liveStats, ktrCode, th.textMuted, id = "benchLive", theme = th)]),
        uiCard("benchReportCard", title = "Benchmark report",
          children = @[column(id = "benchCol", gap = 2.0'f32, children = lines)])
      ])
  ]
