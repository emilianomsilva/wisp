## Shared Layer-4 application bootstrap: font engine, embedded Inter + system
## fonts, icon font, HarfBuzz opt-in/kill-switch, text measurer/metrics, and
## live OS appearance wiring (dark/accent/reduced-motion/high-contrast).

import std/[os, syncio]
import contracts/[geometry, i18n_types, nodes, os_types]
import core/animator
import backends/[font_metrics, font_stb, font_system, icon_system, os_services]
import widgets/theme
import ./icon_setup

const
  EmbedExtraFonts = not defined(wispTiny) and not defined(wispMinimalFonts)
  BootstrapInterRegular = slurp("../vendor/fonts/Inter-Regular.ttf")
when EmbedExtraFonts:
  const BootstrapInterBold = slurp("../vendor/fonts/Inter-Bold.otf")

type
  AppBootstrap* = object
    font*: FontEngine
    measure*: TextMeasurer
    metrics*: TextMetricsMeasurer
    appearance*: OsAppearance

proc initAppBootstrap*(enableHb = true): AppBootstrap =
  ## Initializes the shared FontEngine (embedded Inter weights + system UI
  ## families + system icon font), enables HarfBuzz unless opted out via
  ## WISP_HARFBUZZ=0, and queries live OS appearance.
  when EmbedExtraFonts:
    let font = initFontEngine(BootstrapInterRegular, BootstrapInterBold)
    if getEnv("WISP_FULL_FONTS") == "1":
      discard registerEmbeddedInterWeights(font)
  else:
    let font = initFontEngine(BootstrapInterRegular)
  if getEnv("WISP_FULL_FONTS") == "1":
    discard registerSystemFonts(font, preferredUiFamilies())
  else:
    discard registerSystemFontsMinimal(font)
  if primaryFamilyName(font).len == 0: setPrimaryFamily(font, "Inter")
  discard registerSystemIconFont(font)
  if enableHb and getEnv("WISP_HARFBUZZ") != "0":
    discard enableHarfBuzz(font)
  let appearance = queryOsAppearance()
  result = AppBootstrap(
    font: font,
    measure: font.makeTextMeasurer(),
    metrics: font.makeTextMetricsMeasurer(),
    appearance: appearance
  )

proc applyOsAppearance*(theme: var ThemeData; animator: var AnimatorState;
                        app: OsAppearance) =
  ## Applies OS accent, high-contrast, and reduced-motion preferences.
  if app.hasAccent and app.accentColor.a > 0'u8:
    theme.accent = app.accentColor
  if app.highContrast:
    ## Pick a border that contrasts with the surface luminance: bright
    ## borders on dark themes, dark borders on light themes (WCAG 1.4.11).
    theme.border = if isLightColor(theme.bgApp):
                     Color(r: 90'u8, g: 100'u8, b: 120'u8, a: 255'u8)
                   else:
                     Color(r: 230'u8, g: 236'u8, b: 245'u8, a: 255'u8)
    theme.textMuted = theme.textMain
  if app.reducedMotion:
    animator.reducedMotion = true

proc registerAppIcons*(screen: var ScreenIR;
                       kinds: openArray[IconKind] = [ikSettings, ikHome, ikCheck, ikSearch, ikMail]) =
  ## Pre-registers standard resolved icon assets on a ScreenIR.
  for k in kinds:
    discard ensureIconAsset(screen, resolveIcon(k))
