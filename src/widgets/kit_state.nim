## Lightweight reducer/state helper layer for kit apps (complements closures).
## Layer 2.5 (widgets): imports contracts/*, std/tables and sibling modules ONLY.

import std/tables
import contracts/events
import ./[kit, kit_feedback, theme, widget_types]

type
  KitState* = ref object
    ## Ready-made app state: theme choice, tab, selection, form values and
    ## flags, toast queue and a dirty/rebuild flag. Apps may extend/replace it
    ## with their own ref object; this covers common medium-LLM screens.
    light*: bool
    tab*: int32
    selectedRow*: int32
    values*: Table[string, string]
    flags*: Table[string, bool]
    toasts*: ToastQueue
    needsRebuild*: bool
  KitReducer* = proc (st: KitState; ev: UiEvent): bool {.closure.}

proc initKitState*(light = false): KitState =
  KitState(light: light, tab: 0'i32, selectedRow: -1'i32,
           values: initTable[string, string](),
           flags: initTable[string, bool](),
           toasts: ToastQueue(), needsRebuild: false)

proc kitValue*(st: KitState; id: string; fallback = ""): string =
  if st != nil: st.values.getOrDefault(id, fallback) else: fallback

proc kitSetValue*(st: KitState; id, value: string) {.raises.} =
  if st == nil: return
  st.values[id] = value
  st.needsRebuild = true

proc kitFlag*(st: KitState; id: string; fallback = false): bool =
  if st != nil: st.flags.getOrDefault(id, fallback) else: fallback

proc kitSetFlag*(st: KitState; id: string; on: bool) {.raises.} =
  if st == nil: return
  st.flags[id] = on
  st.needsRebuild = true

proc kitToggleFlag*(st: KitState; id: string; fallback = false) {.raises.} =
  if st != nil: kitSetFlag(st, id, not kitFlag(st, id, fallback))

proc kitToast*(st: KitState; id, text: string; tone = ktnNeutral; ttl = 3.0'f32) =
  if st == nil: return
  addToast(st.toasts, id, text, tone, ttl)
  st.needsRebuild = true

proc stepKitState*(st: KitState; dt: float32): bool =
  ## Advances timeout-based state (toasts); true when something expired.
  if st == nil: return false
  result = stepToastQueue(st.toasts, dt)
  if result: st.needsRebuild = true

proc reduceKitEvent*(st: KitState; ev: UiEvent): bool {.raises.} =
  ## Generic reducer for common kit events: evChange stores form values,
  ## evListSelect stores selectedRow, evClick on explicit ids can be handled by
  ## custom reducers chained after this one.
  result = false
  if st == nil: return false
  case ev.kind
  of evChange:
    st.values[ev.targetId] = ev.payload
    st.needsRebuild = true
    result = true
  of evListSelect:
    st.selectedRow = ev.rowIndex
    st.needsRebuild = true
    result = true
  of evClick:
    if ev.targetId.len > 0:
      st.flags["click:" & ev.targetId] = true
    result = true
  else: discard

proc applyKitReducer*(st: KitState; ev: UiEvent; custom: nil KitReducer = nil): bool {.raises.} =
  ## Chains the built-in reducer with an optional app reducer.
  result = reduceKitEvent(st, ev)
  if custom != nil and custom(st, ev):
    result = true
    st.needsRebuild = true

proc consumeRebuild*(st: KitState): bool =
  if st == nil: return false
  result = st.needsRebuild
  st.needsRebuild = false
