{.feature: "lenientAliasing".}
import std/[math, strutils, tables, unicode]
import contracts/[animation_types, geometry, nodes, style]
import core/[virtual_list, widgets_table]
import ./[animation, flex_leaf, theme, widget_types]
proc initRetainedStore*(): RetainedStateStore =
  result = initTable[string, RetainedWidgetState]()
func hasActiveRetainedAnimations*(retained: RetainedStateStore): bool =
  result = false
  for _, v in retained.pairs:
    if v.animActive:
      result = true
      return
func emptyIconSpec*(): IconSpec {.inline.} =
  IconSpec(kind: ikNone, source: iksVector, codepoint: 0'i32, fontRole: 0'i32,
           paths: @[], viewBoxW: 1.0'f32, viewBoxH: 1.0'f32, imageId: "",
           useCurrentColor: false, mirrorRtl: false)
proc scaleVisualForFit(st: var VisualStyle; sc: float32) =
  st.fontSize = max(9.0'f32, st.fontSize * sc)
  st.lineHeight = max(11.0'f32, st.lineHeight * sc)
  st.padding.top *= sc; st.padding.right *= sc; st.padding.bottom *= sc; st.padding.left *= sc
  st.radius *= sc
proc clampVirtualListState(n: var InteractiveNode; hostH: float32) =
  let rh = max(16.0'f32, n.viewport.rowHeight)
  let m = computeVirtualListMetrics(Rect(w: n.rect.w, h: hostH), rh, n.list.itemCount, n.list.scrollY,
                                    if n.viewport.scrollbarWidth > 0.0'f32: n.viewport.scrollbarWidth else: ScrollbarWidth)
  n.list.scrollY = clampScrollOffset(n.list.scrollY, m.maxScroll, n.list.physics)
  if n.list.selectedIndex >= n.list.itemCount: n.list.selectedIndex = NoRow
  if n.list.hoveredIndex >= n.list.itemCount: n.list.hoveredIndex = NoRow
include ./reconciler_state_props_inc
proc offsetBakedNodes*(bs: var ScreenIR; hostId: string; hostRect: Rect; effW, effH: float32;
                      ownerScope: string; retained: var RetainedStateStore; outNodes: var seq[InteractiveNode]) {.raises.} =
  let fitS = if hostRect.w < effW or hostRect.h < effH:
               min(hostRect.w / max(1.0'f32, effW), hostRect.h / max(1.0'f32, effH))
             else: 1.0'f32
  for i in 0 .. bs.nodes.high:
    var n = bs.nodes[i]
    let rawPropText = n.text
    n.id = hostId & "__" & n.id
    n.parentClipId = if n.parentClipId.len > 0: hostId & "__" & n.parentClipId else: hostId
    n.parentId = if n.parentId.len > 0: hostId & "__" & n.parentId else: hostId
    n.rect.x = hostRect.x + n.rect.x * fitS
    n.rect.y = hostRect.y + n.rect.y * fitS
    n.rect.w *= fitS; n.rect.h *= fitS
    if fitS < 0.999'f32:
      scaleVisualForFit(n.styleNormal, fitS); scaleVisualForFit(n.styleHover, fitS)
      scaleVisualForFit(n.styleActive, fitS); scaleVisualForFit(n.styleFocus, fitS)
      n.viewport.rowHeight *= fitS
      n.table.headerHeight *= fitS; n.table.rowHeight *= fitS; n.table.cellPaddingX *= fitS
    n.baseRect = n.rect
    n.zOrder = int32(outNodes.len)
    if n.kind in {nkButton, nkTextInput, nkTextArea, nkViewport, nkTable, nkCheckbox, nkRadio, nkSelect, nkSlider, nkSwitch}:
      reconcileTextAndCheckProps(n, n.id, rawPropText, n.form.checked, n.tableState.rows, ownerScope, retained)
    outNodes.add(n)
proc syncRetainedState*(nodes: openArray[InteractiveNode]; retained: var RetainedStateStore;
                        hoveredId = ""; dt = 0.016'f32) {.raises.} =
  for _, stA in retained.mpairs:
    if stA.animActive or (stA.hasCtrlInit and stA.ctrlPlaying):
      stepAnimState(stA, dt)
      stepRetainedController(stA, dt)
  for n in nodes:
    if n.kind in {nkButton, nkTextInput, nkTextArea, nkViewport, nkTable, nkCheckbox, nkRadio, nkSelect, nkSlider, nkSwitch, nkDocument} and
       n.id in retained:
      if n.id in retained:
        var st = retained.getOrDefault(n.id, RetainedWidgetState())
        st.textValue = n.text; st.hasTextInit = n.kind in {nkTextInput, nkTextArea}
        st.caretRuneIdx = n.caretRuneIdx; st.selectionAnchor = n.selectionAnchor
        st.scrollOffsetX = n.scrollOffsetX
        st.scrollY = n.list.scrollY; st.selectedRow = n.list.selectedIndex; st.hoveredRow = n.list.hoveredIndex
        if n.kind in {nkCheckbox, nkRadio, nkSwitch}: st.checked = n.form.checked; st.hasCheckedInit = true
        elif n.kind in {nkSelect, nkSlider}:
          st.selectedIndex = n.form.selectedIndex; st.sliderValue = n.form.sliderValue; st.hasFormInit = true
          st.selectOpen = n.form.open
          st.rangeLo = n.form.rangeMin; st.rangeHi = n.form.rangeMax
          st.rangeLowActive = n.rangeLowActive
          st.draggingSlider = n.form.draggingSlider ## AUDIT IMP-06
        if n.kind == nkViewport:
          st.draggingListScrollbar = n.list.draggingScrollbar
          st.listGrabOffsetY = n.list.dragGrabOffsetY
          st.listScrollTargetY = n.list.scrollTargetY
          st.listScrollTargetX = n.list.scrollTargetX
          st.listHasScrollTarget = n.list.hasScrollTarget
          st.scrollX = n.list.scrollX
          if n.list.isPageView:
            st.pageIdx = n.list.pageIndex
            st.hasPageCtrlInit = true
        if n.kind == nkTable:
          st.tableRows = n.tableState.rows
          st.hasTableInit = true
          st.scrollY = n.tableState.scrollY
          st.selectedRow = n.tableState.selectedRow
          st.hoveredRow = n.tableState.hoveredRow
          st.sortCol = n.tableState.sortCol
          st.sortDescending = n.tableState.sortDescending
          st.draggingTableScrollbar = n.tableState.draggingScrollbar ## AUDIT IMP-06
          st.tableGrabOffsetY = n.tableState.scrollbarGrabOffsetY
        if n.kind in {nkTextArea, nkTextInput}:
          st.taUndo = n.taState.undoStack
          st.taRedo = n.taState.redoStack
        if n.kind == nkTextArea:
          st.scrollY = n.taState.scrollY
          st.scrollOffsetX = n.taState.scrollX
          st.taRevision = n.taState.textRevision
          let textPtr = 0'u64
          let cacheOk = n.taState.wrapCacheValid and
            n.taState.wrapCacheTextBytes == int32(n.text.len) and
            n.taState.wrapCacheTextPtr == textPtr and
            n.taState.wrapCacheTextRevision == n.taState.textRevision
          st.taWrapValid = cacheOk
          if cacheOk:
            st.taWrapLines = n.taState.wrapCacheLines
            st.taWrapTextRevision = n.taState.wrapCacheTextRevision
            st.taWrapWidth = n.taState.wrapCacheWidth
            st.taWrapFontSize = n.taState.wrapCacheFontSize
            st.taWrapFontWeight = n.taState.wrapCacheFontWeight
            st.taWrapMono = n.taState.wrapCacheMono
            st.taWrapWordWrap = n.taState.wrapCacheWordWrap
          else:
            st.taWrapLines = @[]
        if n.kind == nkDocument:
          let dh = cast[DocViewHost](st.docHost)
          st.scrollY = dh.scrollY
        let targetHov = if hoveredId == n.id and not n.disabled: 1.0'f32 else: 0.0'f32
        let step = clamp(dt * 8.0'f32, 0.0'f32, 1.0'f32)
        st.hoverT = st.hoverT + (targetHov - st.hoverT) * step
        retained[n.id] = st
proc defaultWidgetTransitions*(durationSec = 0.16'f32): seq[TransitionSpec] =
  ## State transitions driven by ThemeData.motionNormal (reducer hook) so
  ## hover/pressed/focus changes animate with the tokenized duration.
  let ease = CubicBezier(x1: 0.0'f32, y1: 0.0'f32, x2: 0.58'f32, y2: 1.0'f32)
  var s: seq[TransitionSpec] = @[]
  let dur = max(0.0'f32, durationSec)
  for p in [tpBackgroundColor, tpBorderColor, tpColor, tpOpacity,
            tpBorderRadius, tpBoxShadow, tpTransform]:
    s.add(TransitionSpec(property: p, durationSec: dur,
                         delaySec: 0.0'f32, timing: ease))
  s
proc markTreeRetainedSeen*(w: Widget; path: string; ownerScope: string;
                           retained: var RetainedStateStore) =
  let aid = if w.id.len > 0: w.id else: path
  if aid in retained:
    var st = retained.getOrDefault(aid, RetainedWidgetState())
    if st.ownerScope == ownerScope: st.seenInFrame = true
    retained[aid] = st
  if w.kind == wkBakedView:
    let prefix = aid & "__"
    var bakedKeys: seq[string] = @[]
    for k in retained.keys:
      if k.startsWith(prefix): bakedKeys.add(k)
    for k in bakedKeys:
      if k in retained:
        var bakedState = retained.getOrDefault(k, RetainedWidgetState())
        if bakedState.ownerScope == ownerScope: bakedState.seenInFrame = true
        retained[k] = bakedState
  if w.kind == wkScaffold:
    const SlotPaths = ["_top", "_side", "_body", "_status"]
    for i, ch in w.children:
      if i < SlotPaths.len:
        markTreeRetainedSeen(ch, path & SlotPaths[i], ownerScope, retained)
    return
  for i, ch in w.children:
    markTreeRetainedSeen(ch, path & "_" & $i, ownerScope, retained)
proc shiftSubtreeY*(ln: var LaidOutNode; dy: float32) =
  ln.rect.y += dy
  for i in 0 .. ln.children.high:
    shiftSubtreeY(ln.children[i], dy)
proc shiftSubtreeX*(ln: var LaidOutNode; dx: float32) =
  ln.rect.x += dx
  for i in 0 .. ln.children.high:
    shiftSubtreeX(ln.children[i], dx)
proc laidContentBottom*(ln: LaidOutNode): float32 =
  result = ln.rect.y + ln.rect.h
  for ci in 0 ..< ln.children.len:
    let ch = ln.children[ci]
    result = max(result, laidContentBottom(ch))
proc laidContentRight*(ln: LaidOutNode): float32 =
  result = ln.rect.x + ln.rect.w
  for ci in 0 ..< ln.children.len:
    let ch = ln.children[ci]
    result = max(result, laidContentRight(ch))
proc emitPostChildChrome*(w: Widget; ln: LaidOutNode; theme: ThemeData;
                            ownerScope, nextClip: string;
                            retained: var RetainedStateStore;
                            outNodes: var seq[InteractiveNode]): seq[InteractiveNode] {.raises.} =
  result = @[]
  let baseCount = outNodes.len
  if w.kind == wkExpansionTile and ln.children.len > 0:
    let hdr = ln.children[0]
    let expandedNow = w.expandedInit and ln.children.len > 1
    let chevRect = Rect(x: ln.rect.x + ln.rect.w - 28.0'f32, y: hdr.rect.y,
                        w: 24.0'f32, h: min(24.0'f32, hdr.rect.h))
    var chev = InteractiveNode(
      id: ln.autoId & ":chevron", kind: nkButton, zOrder: int32(baseCount),
      parentClipId: nextClip, parentId: ln.autoId, baseRect: chevRect, rect: chevRect,
      visible: true, baseVisible: true, text: (if expandedNow: "▾" else: "▸"),
      displayText: (if expandedNow: "▾" else: "▸"), textVAlign: tvCenter,
      cursor: ckPointer, excludeSemantics: true,
      styleNormal: baseVisualStyle(theme, Color(), Color(), theme.textMain, 400'i32,
                                   14.0'f32, 0.0'f32, 0.0'f32, EdgeInsets(), taCenter))
    chev.icon = emptyIconSpec()
    result.add(chev)
    var stE = if ln.autoId in retained: retained[ln.autoId]
              else: RetainedWidgetState(ownerScope: ownerScope)
    stE.ownerScope = ownerScope
    stE.expanded = expandedNow; stE.hasExpandedInitR = true; stE.seenInFrame = true
    retained[ln.autoId] = stE
  if w.kind == wkTabBar and w.tabStyle == tgTabs:
    var selIdx = if w.hasTabSel: w.tabSel else: 0'i32
    if ln.autoId in retained:
      selIdx = retained[ln.autoId].tabIndex
    if selIdx >= 0'i32:
      let selId = ln.autoId & ":tab:" & $selIdx
      for nn in outNodes:
        if nn.id == selId:
          let indRect = Rect(x: nn.rect.x, y: nn.rect.y + nn.rect.h - 3.0'f32,
                             w: nn.rect.w, h: 3.0'f32)
          var ind = InteractiveNode(
            id: ln.autoId & ":tabind", kind: nkPanel, zOrder: int32(baseCount),
            parentClipId: nextClip, parentId: ln.autoId, baseRect: indRect, rect: indRect,
            visible: true, baseVisible: true,
            styleNormal: baseVisualStyle(theme, theme.accent, Color(), theme.onAccent,
                                         400'i32, 0.0'f32, 0.0'f32, 0.0'f32))
          ind.icon = emptyIconSpec()
          {.cast(assumeSync).}:
            result.add(ind)
          break
  if w.kind == wkBottomSheet:
    let hRect = Rect(x: ln.rect.x + max(0.0'f32, (ln.rect.w - 40.0'f32) * 0.5'f32),
                     y: ln.rect.y + 6.0'f32, w: 40.0'f32, h: 4.0'f32)
    var handle = InteractiveNode(
      id: ln.autoId & ":handle", kind: nkPanel, zOrder: int32(baseCount),
      parentClipId: nextClip, parentId: ln.autoId, baseRect: hRect, rect: hRect,
      visible: true, baseVisible: true,
      styleNormal: baseVisualStyle(theme, theme.border, Color(), theme.textMain,
                                   400'i32, 0.0'f32, 0.0'f32, 2.0'f32))
    handle.icon = emptyIconSpec()
    result.add(handle)
  if w.kind == wkTooltip and w.text.len > 0:
    let tipRect = Rect(x: ln.rect.x, y: ln.rect.y + ln.rect.h + 4.0'f32,
                       w: ln.rect.w, h: 22.0'f32)
    let trigId =
      if w.triggerId.len > 0: w.triggerId
      elif ln.children.len > 0: ln.children[0].autoId
      else: ""
    var tip = InteractiveNode(
      id: ln.autoId & ":label", kind: nkPanel, zOrder: int32(baseCount),
      parentClipId: nextClip, parentId: ln.autoId, baseRect: tipRect, rect: tipRect,
      visible: true, baseVisible: true, text: w.text, displayText: w.text,
      textVAlign: tvCenter,
      overlay: OverlaySpec(kind: okTooltip, triggerId: trigId,
                           closeOnClickOutside: false, closeOnEsc: false,
                           trapFocus: false, backdropColor: Color(r: 0'u8, g: 0'u8, b: 0'u8, a: 0'u8),
                           openTransform: Transform2D(translateX: 0.0'f32, translateY: 0.0'f32,
                                                      scaleX: 1.0'f32, scaleY: 1.0'f32,
                                                      rotationRad: 0.0'f32, originX: 0.0'f32, originY: 0.0'f32),
                           closedTransform: Transform2D(translateX: 0.0'f32, translateY: 4.0'f32,
                                                        scaleX: 0.95'f32, scaleY: 0.95'f32,
                                                        rotationRad: 0.0'f32, originX: 0.0'f32, originY: 0.0'f32)),
      overlayInitialOpen: (if ln.autoId in retained and retained[ln.autoId].hasOverlayInit:
                             retained[ln.autoId].overlayOpenR
                           elif w.hasOverlayOpen: w.overlayOpen
                           else: false),
      styleNormal: baseVisualStyle(theme, theme.bgElevated, theme.border, theme.textMain,
                                   500'i32, 12.0'f32, 0.0'f32, theme.radiusSm,
                                   EdgeInsets(top: 2.0'f32, right: 8.0'f32, bottom: 2.0'f32, left: 8.0'f32),
                                   taCenter))
    tip.icon = emptyIconSpec()
    result.add(tip)
