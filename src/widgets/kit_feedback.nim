## Kit feedback components: spinner, skeleton, toast, loading overlay,
## confirmation dialog. Token-only construction on top of the kit core.
## Layer 2.5 (widgets): imports contracts/* and sibling widget modules ONLY.

import contracts/[events, geometry, style]
import ./[catalog, catalog_chrome, constraints, kit, navigator, theme, widget_types]

type
  ToastEntry* = object
    id*: string
    text*: string
    tone*: KitTone
    ttl*: float32
  ToastQueue* = object
    items*: seq[ToastEntry]

proc addToast*(q: var ToastQueue; id, text: string; tone = ktnNeutral; ttl = 3.0'f32) =
  q.items.add(ToastEntry(id: id, text: text, tone: tone, ttl: ttl))

proc stepToastQueue*(q: var ToastQueue; dt: float32): bool =
  ## Counts down TTLs and removes expired toasts; true when items expired.
  let oldLen = q.items.len
  var keep: seq[ToastEntry] = @[]
  for e in q.items:
    var item = e
    item.ttl -= dt
    if item.ttl > 0.0'f32: keep.add(item)
  q.items = keep
  result = keep.len != oldLen

proc uiSpinner*(id = "spinner"; size = 0.0'f32; theme = currentKitTheme()): Widget =
  let d = if size > 0.0'f32: size else: theme.iconSizeMd
  progressCircular(id = id, value = 0.0'f32, indeterminate = true, size = d, theme = theme)

proc uiSkeleton*(id = "skeleton"; w = -1.0'f32; h = -1.0'f32; radius = krdSm;
                 theme = currentKitTheme()): Widget =
  let rw = if w > 0.0'f32: w else: theme.spacingLg * 4.0'f32
  let rh = if h > 0.0'f32: h else: theme.fontSizeBase
  container(id = id, bg = theme.surfaceHigh, border = theme.border,
            borderWidth = 0.0'f32, radius = kitRadius(theme, radius),
            fixedW = rw, fixedH = rh, theme = theme)

proc uiSkeletonAvatar*(id = "skeletonAvatar"; size = 0.0'f32;
                       theme = currentKitTheme()): Widget =
  let d = if size > 0.0'f32: size else: theme.iconButtonSize * 0.5'f32
  container(id = id, bg = theme.surfaceHigh, border = theme.border,
            borderWidth = 0.0'f32, radius = d * 0.5'f32,
            fixedW = d, fixedH = d, theme = theme)

proc uiSkeletonText*(id = "skeletonText"; lines = 3'i32;
                     theme = currentKitTheme()): Widget =
  var ch: seq[Widget] = @[]
  for i in 0 ..< lines:
    let frac = if i == lines - 1: 0.6'f32 else: 1.0'f32
    ch.add(uiSkeleton(id = id & ":" & $i, w = theme.spacingLg * 10.0'f32 * frac,
                      h = theme.fontSizeSm, theme = theme))
  column(id = id, gap = kitSpace(theme, kspSm), children = ch)

proc uiToast*(id: string; text: string; tone = ktnNeutral;
              action: Widget = Widget(visible: false);
              theme = currentKitTheme()): Widget =
  let (bg, brd, fg) = kitToneColors(theme, tone)
  discard fg
  var rowCh: seq[Widget] = @[
    container(id = id & ":dot", bg = bg, border = brd, borderWidth = 0.0'f32,
              radius = theme.radiusSm, fixedW = theme.spacingSm,
              fixedH = theme.spacingSm, theme = theme),
    expanded(child = text(id = id & ":txt", text = text, theme = theme))
  ]
  if action.visible or action.id.len > 0: rowCh.add(action)
  var cw = container(id = id, bg = theme.bgElevated, border = brd,
    borderWidth = theme.borderWidth, radius = theme.radiusMd,
    padding = padXY(theme.spacingMd, theme.spacingSm), theme = theme,
    child = row(id = id & ":row", gap = kitSpace(theme, kspSm),
                crossAlign = caaCenter, children = rowCh))
  cw.styleNormal.shadow = shadowForElevation(theme, 2'i32)
  cw

proc uiToastStack*(id: string; toasts: seq[Widget]; theme = currentKitTheme()): Widget =
  column(id = id, gap = kitSpace(theme, kspSm), crossAlign = caaEnd, children = toasts)

proc uiLoadingOverlay*(id: string; child: Widget; loading = false; text = "";
                       theme = currentKitTheme()): Widget =
  if not loading:
    return child
  var ch: seq[Widget] = @[uiSpinner(id = id & ":spin", theme = theme)]
  if text.len > 0:
    ch.add(text(id = id & ":txt", text = text, color = theme.textMain, theme = theme))
  let overlay = container(id = id & ":overlay", bg = theme.overlayScrim,
    theme = theme,
    child = align(0.5'f32, 0.5'f32,
      column(id = id & ":col", gap = kitSpace(theme, kspSm), crossAlign = caaCenter,
             children = ch)))
  stack(id = id, children = @[child, overlay])

proc uiConfirmDialog*(id: string; title: string; message: string;
                      confirmLabel = "Confirm"; cancelLabel = "Cancel";
                      danger = false; onConfirm: nil proc () {.closure.} = nil;
                      onCancel: nil proc () {.closure.} = nil;
                      theme = currentKitTheme()): Widget =
  let variant = if danger: bvDanger else: bvPrimary
  let cancelBtn = uiButton(cancelLabel, id = id & ":cancel", variant = bvGhost,
                           onPress = onCancel, theme = theme)
  let confirmBtn = uiButton(confirmLabel, id = id & ":confirm", variant = variant,
                            onPress = onConfirm, theme = theme)
  let body = column(id = id & ":bodycol", gap = kitSpace(theme, kspLg),
    crossAlign = caaEnd, children = @[
      text(id = id & ":msg", text = message, color = theme.textMuted,
           wrapText = true, theme = theme),
      row(id = id & ":actions", gap = kitSpace(theme, kspSm),
          crossAlign = caaCenter, children = @[cancelBtn, confirmBtn])
    ])
  uiDialog(id = id, title = title, content = body, theme = theme)
