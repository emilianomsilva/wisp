## Icon widget constructors (ADR-013): wkIcon / wkButton (iconButton + icon slot).
## Layer 2.5 (widgets): imports contracts/*, core/icon_fallback, and sibling
## ./[catalog, theme, widget_types] ONLY.

import contracts/[events, geometry, nodes, style]
import core/icon_fallback
import ./[catalog, theme, widget_types]

proc resolvedIconSpec*(w: Widget; textColor: Color): IconSpec =
  ## Icon spec with currentColor paths baked to `textColor` (vector only;
  ## glyph/image specs pass through unchanged). Used by the reconciler so
  ## nkIcon nodes carry resolved colors at emission time.
  var s = w.iconSpec
  if s.source == iksVector and s.useCurrentColor:
    for i in 0 ..< s.paths.len:
      if s.paths[i].fillColor.a > 0'u8:
        s.paths[i].fillColor = textColor
      if s.paths[i].strokeColor.a > 0'u8:
        s.paths[i].strokeColor = textColor
  s

proc icon*(id: string; spec: IconSpec; size = 0.0'f32; semanticLabel = "";
           theme = defaultDarkTheme()): Widget =
  ## Standalone icon leaf (wkIcon). size 0 = iconSizeMd token default.
  let sz = if size > 0.0'f32: size else: theme.iconSizeMd
  let sty = baseVisualStyle(theme, Color(), Color(), theme.textMain, theme.fontWeightRegular,
                            0.0'f32, 0.0'f32, 0.0'f32)
  Widget(id: id, kind: wkIcon, fixedW: -1.0'f32, fixedH: -1.0'f32,
         iconSpec: spec, iconSize: sz,
         semLabel: semanticLabel, styleNormal: sty, hasExplicitStyle: true,
         cursor: ckDefault, visible: true)

proc fallbackIcon*(id: string; kind: IconKind; size = 0.0'f32;
                   semanticLabel = ""; theme = defaultDarkTheme()): Widget =
  ## Standalone icon using the embedded-vector fallback for `kind`.
  icon(id, fallbackIconSpec(kind), size, semanticLabel, theme)

proc iconButton*(id: string; spec: IconSpec; semanticLabel: string;
                 tooltip = ""; onPress: nil proc () {.closure.} = nil;
                 onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
                 disabled = false; iconSize = 0.0'f32;
                 theme = defaultDarkTheme()): Widget =
  ## Icon-only button (wkButton + iconOnly): intrinsic size max(iconButtonSize, iconSize).
  ## Vector specs also fill iconPaths (recolored) so the ADR-014 button
  ## icon-box rule draws them centered inside the button.
  requireWidgetId(id, "iconButton")
  if semanticLabel.len == 0: discard
    "iconButton requires semanticLabel (icon-only buttons need an accessible name)"
  let effIcon = if iconSize > 0.0'f32: iconSize else: theme.iconSizeMd
  let pad0 = padAll(0.0'f32)
  let med = theme.fontWeightMedium
  let sn = baseVisualStyle(theme, Color(), Color(), theme.textMain, med,
                           0.0'f32, 0.0'f32, theme.radiusMd, pad0)
  let hovBg = stateLayer(theme.bgApp, theme.textMain, theme.stateHoverAlpha)
  let actBg = stateLayer(theme.bgApp, theme.textMain, theme.stateActiveAlpha)
  let sh = baseVisualStyle(theme, hovBg, Color(), theme.textMain,
                           med, 0.0'f32, 0.0'f32, theme.radiusMd, pad0)
  var sa = baseVisualStyle(theme, actBg, theme.accent, theme.textMain,
                           med, 0.0'f32, theme.borderWidth, theme.radiusMd, pad0)
  applyPressFeedback(sa)
  var sf = sh
  ## ADR-015 exterior focus outline (non-layout-shifting :focus-visible ring).
  applyFocusRing(sf, theme)
  result = Widget(id: id, kind: wkButton, fixedW: -1.0'f32, fixedH: -1.0'f32,
    iconSpec: spec, iconSize: effIcon, iconOnly: true,
    styleNormal: sn, styleHover: sh, styleActive: sa, styleFocus: sf,
    hasExplicitStyle: true, cursor: ckPointer, disabled: disabled,
    semLabel: semanticLabel, semHint: tooltip,
    onPress: onPress, onEvent: onEvent, visible: true)
  if spec.source == iksVector:
    result.iconPaths = resolvedIconSpec(result, theme.textMain).paths

proc fallbackIconButton*(id: string; kind: IconKind; semanticLabel: string;
                         tooltip = ""; onPress: nil proc () {.closure.} = nil;
                         onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
                         disabled = false; iconSize = 0.0'f32;
                         theme = defaultDarkTheme()): Widget =
  ## Icon-only button with the embedded-vector fallback for `kind`.
  iconButton(id, fallbackIconSpec(kind), semanticLabel, tooltip = tooltip,
             onPress = onPress, onEvent = onEvent, disabled = disabled,
             iconSize = iconSize, theme = theme)

proc buttonWithIcon*(id: string; spec: IconSpec; text = ""; i18nKey = "";
                     variant = bvDefault; disabled = false;
                     onPress: nil proc () {.closure.} = nil;
                     onEvent: nil proc (ev: UiEvent) {.closure.} = nil;
                     theme = defaultDarkTheme()): Widget =
  ## catalog.button with a leading icon. Vector specs fill the ADR-014
  ## icon slot, recolored to the variant's foreground (AUDIT #12: primary/
  ## danger icons use onAccent/onDanger, not theme.textMain at 2.66:1).
  ## Glyph/image specs leave iconPaths empty: the button() icon slot is
  ## vector-only, so use row[icon(...), text(...)] for glyph/image icons.
  result = button(id = id, text = text, i18nKey = i18nKey, variant = variant,
                  disabled = disabled, onPress = onPress, onEvent = onEvent,
                  theme = theme)
  if spec.source == iksVector:
    result.iconSpec = spec
    let fg = case variant
             of bvPrimary: theme.onAccent
             of bvDanger: theme.onDanger
             of bvDefault, bvNav, bvGhost: theme.textMain
    result.iconPaths = resolvedIconSpec(result, fg).paths
