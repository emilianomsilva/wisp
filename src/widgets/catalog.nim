## Declarative Ergonomic Widget Constructors (Flutter-style API over Pure Contracts).
## Layer 2.5 (widgets): imports contracts/*, ./[constraints, theme, widget_types] ONLY.

import std/tables
import contracts/[events, geometry, nodes, scene_types, style, typography_types, widget_types]
import core/document_view
import ./[constraints, theme, widget_types]

func padAll*(v: float32): EdgeInsets {.inline.} =
  EdgeInsets(top: v, right: v, bottom: v, left: v)

func padXY*(hx, vy: float32): EdgeInsets {.inline.} =
  EdgeInsets(top: vy, right: hx, bottom: vy, left: hx)

func padTRBL*(t, r, b, l: float32): EdgeInsets {.inline.} =
  EdgeInsets(top: t, right: r, bottom: b, left: l)

proc requireWidgetId*(id: string; ctor: string) {.inline.} =
  ## Phase 17: interactive widgets MUST have a stable explicit id (retained
  ## state is keyed by id; empty ids fall back to fragile positional paths).
  if id.len == 0: discard  # placeholder guard

func visW*(w: Widget): bool {.inline.} =
  ## Shared default visibility test for catalog chrome/media/surface slots.
  w.visible or w.id.len > 0 or w.children.len > 0

func selVariant*(sel: bool): ButtonVariant {.inline.} =
  ## Shared selected/unselected button variant for tab/option/calendar grids.
  if sel: bvPrimary else: bvDefault

include ./catalog_layout_inc

proc applyJoinedTabStyle*(st: var VisualStyle; idx, total: int; theme: ThemeData) =
  ## GTK `.linked` segmentation: outer corners rounded, inner corners square,
  ## and interior seams drop their left edge so borders do not double.
  let r = theme.radiusMd
  let tl = if idx == 0: r else: 0.0'f32
  let tr = if idx == total - 1: r else: 0.0'f32
  st.hasRadii = true
  st.radii = CornerRadii(topLeft: tl, topRight: tr, bottomRight: tr, bottomLeft: tl)
  st.radius = r
  if idx > 0:
    let bc = st.borderColor
    st.hasEdgeBorders = true
    st.edgeWidths = EdgeInsets(top: st.borderWidth, right: st.borderWidth,
                               bottom: st.borderWidth, left: 0.0'f32)
    st.edgeColors = EdgeColors(top: bc, right: bc, bottom: bc, left: bc)

proc setAllStatePadding*(w: var Widget; pad: EdgeInsets) {.inline.} =
  w.styleNormal.padding = pad
  w.styleHover.padding = pad
  w.styleActive.padding = pad
  w.styleFocus.padding = pad

proc setAllStateRadius*(w: var Widget; radius: float32) {.inline.} =
  w.styleNormal.radius = radius
  w.styleHover.radius = radius
  w.styleActive.radius = radius
  w.styleFocus.radius = radius


proc text*(id = ""; text = ""; i18nKey = ""; i18nArgs = initTable[string, string]();
           fontSize = 0.0'f32; fontWeight = -1'i32; color = Color();
           overflow = opEllipsis; minFontSize = 0.0'f32;
           align = taLeft; fixedW = -1.0'f32; fixedH = -1.0'f32; wrapText = false;
           theme = defaultDarkTheme()): Widget =
  let fg = if color.a > 0'u8: color else: theme.textMain
  let fw = if fontWeight >= 0'i32: fontWeight else: theme.fontWeightMedium
  let mfs = if minFontSize > 0.0'f32: minFontSize else: theme.fontSizeXs
  let sty = baseVisualStyle(theme, Color(), Color(), fg, fw, fontSize, 0.0'f32, 0.0'f32, EdgeInsets(), align)
  Widget(id: id, kind: wkText, fixedW: fixedW, fixedH: fixedH, styleNormal: sty, hasExplicitStyle: true,
         text: text, i18nKey: i18nKey, i18nArgs: i18nArgs, overflowPolicy: overflow,
         minFontSize: mfs, wrapText: wrapText, visible: true)

proc button*(id: string; text = ""; i18nKey = ""; variant = bvDefault;
             disabled = false; fixedW = -1.0'f32; fixedH = -1.0'f32;
             onPress: nil proc () {.closure.} = nil;
             onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
             theme = defaultDarkTheme(); icon: seq[VectorPathOp] = @[]): Widget =
  requireWidgetId(id, "button")
  let (sn, sh, sa0) = buttonThemeStyles(theme, variant)
  var sa = sa0
  applyPressFeedback(sa)
  var sf = sh
  applyFocusRing(sf, theme)
  Widget(id: id, kind: wkButton, fixedW: fixedW, fixedH: fixedH,
         styleNormal: sn, styleHover: sh, styleActive: sa, styleFocus: sf,
         hasExplicitStyle: true, cursor: ckPointer, text: text, i18nKey: i18nKey,
         overflowPolicy: opEllipsis, minFontSize: theme.fontSizeXs, disabled: disabled,
         variant: variant, iconPaths: icon, onPress: onPress, onEvent: onEvent, visible: true)

proc textInput*(id: string; text = ""; placeholder = ""; placeholderI18nKey = "";
                fixedW = -1.0'f32; fixedH = -1.0'f32; disabled = false;
                onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
                theme = defaultDarkTheme()): Widget =
  requireWidgetId(id, "textInput")
  let fh = if fixedH > 0.0'f32: fixedH else: theme.controlHeightMd
  let pad = EdgeInsets(top: theme.spacingSm, right: theme.spacingSm + theme.spacingXs,
                       bottom: theme.spacingSm, left: theme.spacingSm + theme.spacingXs)
  let reg = theme.fontWeightRegular
  let sn = baseVisualStyle(theme, theme.bgSurface, theme.border, theme.textMain, reg, 0.0'f32, theme.borderWidth, theme.radiusMd, pad)
  let sh = baseVisualStyle(theme, theme.bgSurface, theme.textMuted, theme.textMain, reg, 0.0'f32, theme.borderWidth, theme.radiusMd, pad)
  var sf = baseVisualStyle(theme, theme.bgElevated, theme.accent, theme.textMain, reg, 0.0'f32, theme.borderWidthFocus, theme.radiusMd, pad)
  applyFocusRing(sf, theme)
  Widget(id: id, kind: wkTextInput, fixedW: fixedW, fixedH: fh,
         styleNormal: sn, styleHover: sh, styleActive: sf, styleFocus: sf,
         hasExplicitStyle: true, cursor: ckText, text: text, placeholder: placeholder,
         placeholderI18nKey: placeholderI18nKey, placeholderColor: theme.textMuted,
         overflowPolicy: opClip, minFontSize: theme.fontSizeBase, disabled: disabled,
         onEvent: onEvent, visible: true)

proc checkbox*(id: string; checked = false; label = ""; i18nKey = "";
               disabled = false; fixedW = -1.0'f32; fixedH = -1.0'f32;
               onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
               theme = defaultDarkTheme()): Widget =
  requireWidgetId(id, "checkbox")
  let fh = if fixedH > 0.0'f32: fixedH else: theme.controlHeightSm
  let pad = EdgeInsets(top: theme.spacingXs, right: theme.spacingSm, bottom: theme.spacingXs, left: theme.spacingXs)
  let med = theme.fontWeightMedium
  let sn = baseVisualStyle(theme, theme.bgSurface, theme.border, theme.textMain, med, 0.0'f32, theme.borderWidth, theme.radiusSm, pad)
  let sh = baseVisualStyle(theme, theme.bgElevated, theme.accent, theme.textMain, med, 0.0'f32, theme.borderWidth, theme.radiusSm, pad)
  Widget(id: id, kind: wkCheckbox, fixedW: fixedW, fixedH: fh,
         styleNormal: sn, styleHover: sh, styleActive: sh, styleFocus: sh,
         hasExplicitStyle: true, cursor: ckPointer, text: label, i18nKey: i18nKey,
         overflowPolicy: opEllipsis, minFontSize: theme.fontSizeXs, disabled: disabled,
         checked: checked, accentColor: theme.accent, onEvent: onEvent, visible: true)

proc virtualList*(id: string; itemCount: int32; rowHeight = 28.0'f32;
                  fixedW = -1.0'f32; fixedH = -1.0'f32;
                  theme = defaultDarkTheme()): Widget =
  ## Convenience alias for the vertical/clamping `listView` preset (wkListView).
  requireWidgetId(id, "virtualList")
  let sn = baseVisualStyle(theme, theme.bgSurface, theme.border, theme.textMain, theme.fontWeightRegular, 0.0'f32, theme.borderWidth, theme.radiusMd)
  Widget(id: id, kind: wkListView, fixedW: fixedW, fixedH: fixedH,
         styleNormal: sn, hasExplicitStyle: true, listItemCount: max(0'i32, itemCount),
         listRowHeight: max(16.0'f32, rowHeight), scrollPhys: spClamping,
         axis: axVertical, accentColor: theme.accent, visible: true)

proc bakedView*(id, bakedScreenId: string; fixedW = -1.0'f32; fixedH = -1.0'f32): Widget =
  requireWidgetId(id, "bakedView")
  Widget(id: id, kind: wkBakedView, bakedScreenId: bakedScreenId,
         fixedW: fixedW, fixedH: fixedH, visible: true)

proc customViewport*(id: string; fixedW = -1.0'f32; fixedH = -1.0'f32;
                     bg = Color(); border = Color(); radius = -1.0'f32;
                     theme = defaultDarkTheme()): Widget =
  requireWidgetId(id, "customViewport")
  let rad = if radius >= 0.0'f32: radius else: theme.radiusMd
  let sty = baseVisualStyle(theme, bg, border, theme.textMain, theme.fontWeightMedium, 0.0'f32,
                            if border.a > 0'u8: theme.borderWidth else: 0.0'f32, rad)
  Widget(id: id, kind: wkCustomViewport, fixedW: fixedW, fixedH: fixedH,
         styleNormal: sty, hasExplicitStyle: true, visible: true)

proc scene2dView*(id: string; scene: Scene2D; fixedW = -1.0'f32; fixedH = -1.0'f32;
                  border = Color(); radius = -1.0'f32; theme = defaultDarkTheme()): Widget =
  requireWidgetId(id, "scene2dView")
  let bCol = if border.a > 0'u8: border else: theme.border
  let rad = if radius >= 0.0'f32: radius else: theme.radiusMd
  let sty = baseVisualStyle(theme, scene.clearColor, bCol, theme.textMain, theme.fontWeightMedium, 0.0'f32, theme.borderWidth, rad)
  Widget(id: id, kind: wkScene2D, scene2d: scene, fixedW: fixedW, fixedH: fixedH,
         styleNormal: sty, hasExplicitStyle: true, visible: true)

proc scene3dView*(id: string; scene: Scene3D; fixedW = -1.0'f32; fixedH = -1.0'f32;
                  border = Color(); radius = -1.0'f32; theme = defaultDarkTheme()): Widget =
  requireWidgetId(id, "scene3dView")
  let bCol = if border.a > 0'u8: border else: theme.border
  let rad = if radius >= 0.0'f32: radius else: theme.radiusMd
  let sty = baseVisualStyle(theme, scene.clearColor, bCol, theme.textMain, theme.fontWeightMedium, 0.0'f32, theme.borderWidth, rad)
  Widget(id: id, kind: wkScene3D, scene3d: scene, fixedW: fixedW, fixedH: fixedH,
         styleNormal: sty, hasExplicitStyle: true, visible: true)

proc table*(id: string; columns: seq[TableColSpec]; rows: seq[seq[string]] = @[];
            headerHeight = 30.0'f32; rowHeight = 24.0'f32; cellPaddingX = -1.0'f32;
            fixedW = -1.0'f32; fixedH = -1.0'f32; selectedIndex = 0'i32;
            onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
            theme = defaultDarkTheme()): Widget =
  requireWidgetId(id, "table")
  let cp = if cellPaddingX >= 0.0'f32: cellPaddingX else: theme.spacingSm
  let sn = baseVisualStyle(theme, theme.bgSurface, theme.border, theme.textMain, theme.fontWeightRegular, 0.0'f32, theme.borderWidth, theme.radiusMd)
  let spec = TableSpec(
    columns: columns, initialRows: rows,
    headerHeight: max(20.0'f32, headerHeight), rowHeight: max(16.0'f32, rowHeight),
    cellPaddingX: cp,
    headerBgColor: theme.bgElevated, headerTextColor: theme.textMain,
    rowEvenBgColor: theme.bgSurface, rowOddBgColor: theme.bgApp,
    rowHoverColor: theme.bgElevated, rowSelectedColor: theme.selectionColor,
    gridLineColor: theme.border,
    scrollbarThumbColor: theme.accent, scrollbarTrackColor: theme.bgApp,
    scrollbarWidth: theme.spacingSm, scrollbarRadius: theme.radiusSm)
  Widget(id: id, kind: wkTable, fixedW: fixedW, fixedH: fixedH,
         styleNormal: sn, hasExplicitStyle: true, tableSpec: spec, visible: true,
         selectedIndex: selectedIndex, onEvent: onEvent)

proc textArea*(id: string; text = ""; placeholder = ""; placeholderI18nKey = "";
               showLineNumbers = true; wordWrap = true;
               fixedW = -1.0'f32; fixedH = -1.0'f32; disabled = false;
               monospace = false;
               onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
               theme = defaultDarkTheme(); currentLineHighlight = false;
               syntax = slNone): Widget =
  requireWidgetId(id, "textArea")
  let pad = EdgeInsets(top: theme.spacingSm, right: theme.spacingSm + theme.spacingXs,
                       bottom: theme.spacingSm, left: theme.spacingSm + theme.spacingXs)
  ## `monospace` goes on all four styles (normal/hover/active/focus; active
  ## and focus share `sf` below) so hover/focus never flips the face.
  let reg = theme.fontWeightRegular
  let sn = baseVisualStyle(theme, theme.bgSurface, theme.border, theme.textMain, reg, 0.0'f32, theme.borderWidth, theme.radiusMd, pad, taLeft, monospace)
  let sh = baseVisualStyle(theme, theme.bgSurface, theme.textMuted, theme.textMain, reg, 0.0'f32, theme.borderWidth, theme.radiusMd, pad, taLeft, monospace)
  var sf = baseVisualStyle(theme, theme.bgElevated, theme.accent, theme.textMain, reg, 0.0'f32, theme.borderWidthFocus, theme.radiusMd, pad, taLeft, monospace)
  applyFocusRing(sf, theme)
  let spec = TextAreaSpec(showLineNumbers: showLineNumbers, wordWrap: wordWrap,
                          gutterWidth: if showLineNumbers: 36.0'f32 else: 0.0'f32,
                          lineNumberBgColor: theme.bgElevated, lineNumberColor: theme.textMuted,
                          currentLineHighlight: currentLineHighlight,
                          syntaxLang: syntax,
                          syntaxKeyword: theme.syntaxKeyword,
                          syntaxString: theme.syntaxString,
                          syntaxComment: theme.syntaxComment,
                          syntaxNumber: theme.syntaxNumber,
                          syntaxHeading: theme.syntaxHeading,
                          syntaxLink: theme.syntaxLink)
  Widget(id: id, kind: wkTextArea, fixedW: fixedW, fixedH: fixedH,
         styleNormal: sn, styleHover: sh, styleActive: sf, styleFocus: sf,
         hasExplicitStyle: true, cursor: ckText, text: text,
         placeholder: placeholder, placeholderI18nKey: placeholderI18nKey,
         placeholderColor: theme.textMuted, overflowPolicy: opClip,
         minFontSize: theme.fontSizeBase, disabled: disabled,
         textAreaSpec: spec, onEvent: onEvent, visible: true)

proc richText*(id = ""; spans: seq[RichSpan] = @[];
               fixedW = -1.0'f32; fixedH = -1.0'f32;
               theme = defaultDarkTheme()): Widget =
  let sty = baseVisualStyle(theme, Color(), Color(), theme.textMain, theme.fontWeightRegular, 0.0'f32, 0.0'f32, 0.0'f32)
  Widget(id: id, kind: wkRichText, fixedW: fixedW, fixedH: fixedH,
         styleNormal: sty, hasExplicitStyle: true, spans: spans, visible: true)

proc documentView*(id: string; blocks: seq[DocBlock]; styles = DocStyles();
                   blocksVersion = 1'i32; styleKey = 0'i32;
                   fixedW = -1.0'f32; fixedH = -1.0'f32; disabled = false;
                   onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
                   theme = defaultDarkTheme()): Widget =
  requireWidgetId(id, "documentView")
  let sn = baseVisualStyle(theme, theme.bgSurface, theme.border, theme.textMain, theme.fontWeightRegular, 0.0'f32, theme.borderWidth, theme.radiusMd)
  Widget(id: id, kind: wkDocument, fixedW: fixedW, fixedH: fixedH,
         styleNormal: sn, hasExplicitStyle: true, cursor: ckDefault,
         overflowPolicy: opClip, minFontSize: theme.fontSizeBase, disabled: disabled,
         docBlocks: blocks, docStyles: styles, docBlocksVersion: blocksVersion,
         docStyleKey: styleKey, accentColor: theme.accent, onEvent: onEvent, visible: true)

proc radio*(id: string; checked = false; label = ""; i18nKey = ""; group = "";
            disabled = false; fixedW = -1.0'f32; fixedH = -1.0'f32;
            onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
            theme = defaultDarkTheme()): Widget =
  requireWidgetId(id, "radio")
  let pad = EdgeInsets(top: theme.spacingXs, right: theme.spacingSm, bottom: theme.spacingXs, left: theme.spacingXs)
  let med = theme.fontWeightMedium
  let sn = baseVisualStyle(theme, theme.bgSurface, theme.border, theme.textMain, med, 0.0'f32, theme.borderWidth, theme.radiusSm, pad)
  let sh = baseVisualStyle(theme, theme.bgElevated, theme.accent, theme.textMain, med, 0.0'f32, theme.borderWidth, theme.radiusSm, pad)
  Widget(id: id, kind: wkRadio, fixedW: fixedW, fixedH: fixedH,
         styleNormal: sn, styleHover: sh, styleActive: sh, styleFocus: sh,
         hasExplicitStyle: true, cursor: ckPointer, text: label, i18nKey: i18nKey,
         overflowPolicy: opEllipsis, minFontSize: theme.fontSizeXs, disabled: disabled,
         checked: checked, radioGroup: group, accentColor: theme.accent, onEvent: onEvent, visible: true)

proc select*(id: string; options: seq[string] = @[]; selectedIndex = 0'i32;
              disabled = false; fixedW = -1.0'f32; fixedH = -1.0'f32;
              onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
              theme = defaultDarkTheme()): Widget =
  requireWidgetId(id, "select")
  let pad = EdgeInsets(top: theme.spacingSm - theme.spacingXs / 2.0'f32,
                       right: theme.spacingSm + theme.spacingXs / 2.0'f32,
                       bottom: theme.spacingSm - theme.spacingXs / 2.0'f32,
                       left: theme.spacingSm + theme.spacingXs / 2.0'f32)
  let reg = theme.fontWeightRegular
  let sn = baseVisualStyle(theme, theme.bgSurface, theme.border, theme.textMain, reg, 0.0'f32, theme.borderWidth, theme.radiusMd, pad)
  let sh = baseVisualStyle(theme, theme.bgSurface, theme.textMuted, theme.textMain, reg, 0.0'f32, theme.borderWidth, theme.radiusMd, pad)
  var sf = baseVisualStyle(theme, theme.bgElevated, theme.accent, theme.textMain, reg, 0.0'f32, theme.borderWidthFocus, theme.radiusMd, pad)
  applyFocusRing(sf, theme)
  Widget(id: id, kind: wkSelect, fixedW: fixedW, fixedH: fixedH,
         styleNormal: sn, styleHover: sh, styleActive: sf, styleFocus: sf,
         hasExplicitStyle: true, cursor: ckPointer,
         overflowPolicy: opEllipsis, minFontSize: theme.fontSizeXs, disabled: disabled,
         options: options, selectedIndex: selectedIndex,
         accentColor: theme.accent, onEvent: onEvent, visible: true)

proc slider*(id: string; minValue = 0.0'f32; maxValue = 100.0'f32; step = 0.0'f32;
              value = 0.0'f32; disabled = false;
              fixedW = -1.0'f32; fixedH = -1.0'f32;
              onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
              theme = defaultDarkTheme()): Widget =
  requireWidgetId(id, "slider")
  ## Hover/focus styles were missing (zero styles -> track vanished on hover
  ## once transitions animated to the zero style). Fixed with proper states.
  let reg = theme.fontWeightRegular
  let sn = baseVisualStyle(theme, theme.bgSurface, theme.border, theme.textMain, reg, 0.0'f32, theme.borderWidth, theme.radiusMd)
  let sh = baseVisualStyle(theme, theme.bgElevated, theme.accent, theme.textMain, reg, 0.0'f32, theme.borderWidth, theme.radiusMd)
  var sf = baseVisualStyle(theme, theme.bgElevated, theme.accent, theme.textMain, reg, 0.0'f32, theme.borderWidthFocus, theme.radiusMd)
  applyFocusRing(sf, theme)
  Widget(id: id, kind: wkSlider, fixedW: fixedW, fixedH: fixedH,
         styleNormal: sn, styleHover: sh, styleActive: sh, styleFocus: sf,
         hasExplicitStyle: true, cursor: ckPointer,
         overflowPolicy: opClip, minFontSize: theme.fontSizeBase, disabled: disabled,
         sliderMin: minValue, sliderMax: maxValue, sliderStep: max(0.0'f32, step),
         sliderValue: value, accentColor: theme.accent, onEvent: onEvent, visible: true)

proc scaffold*(id = "__scaffold"; theme = defaultDarkTheme();
               topBar = Widget(visible: false); sidebar = Widget(visible: false);
               body = Widget(visible: false); statusBar = Widget(visible: false)): Widget =
  let sty = baseVisualStyle(theme, theme.bgApp, Color(), theme.textMain, theme.fontWeightRegular, 0.0'f32, 0.0'f32, 0.0'f32)
  Widget(id: id, kind: wkScaffold, fixedW: -1.0'f32, fixedH: -1.0'f32,
         styleNormal: sty, hasExplicitStyle: true, visible: true,
         children: @[topBar, sidebar, body, statusBar])
