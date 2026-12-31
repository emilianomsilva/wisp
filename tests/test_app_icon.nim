## Default embedded wisp app icon data validation (PNG/ICO/RGBA frames).
import std/[assertions, syncio]
import backends/app_icon_data

proc main() {.raises.} =
  let png = wispIconPng()
  doAssert png.len > 200
  doAssert uint8(png[0]) == 0x89'u8 and uint8(png[1]) == 0x50'u8 and
           uint8(png[2]) == 0x4E'u8 and uint8(png[3]) == 0x47'u8,
           "Cocoa icon must be a PNG"
  let ico = wispIconIco()
  doAssert ico.len > 100
  doAssert uint8(ico[0]) == 0'u8 and uint8(ico[1]) == 0'u8 and
           uint8(ico[2]) == 1'u8 and uint8(ico[3]) == 0'u8, "ICO header"
  doAssert uint8(ico[2]) == 1'u8
  let iconCount = int(uint8(ico[4])) + (int(uint8(ico[5])) shl 8)
  doAssert iconCount >= 2, "ICO should carry multiple sizes"
  for i in 0 ..< iconCount:
    let off = 6 + i * 16
    let size = int(uint8(ico[off + 8])) + (int(uint8(ico[off + 9])) shl 8) +
               (int(uint8(ico[off + 10])) shl 16) + (int(uint8(ico[off + 11])) shl 24)
    let imgOff = int(uint8(ico[off + 12])) + (int(uint8(ico[off + 13])) shl 8) +
                 (int(uint8(ico[off + 14])) shl 16) + (int(uint8(ico[off + 15])) shl 24)
    doAssert size > 0 and imgOff >= 6 + iconCount * 16 and imgOff + size <= ico.len
  let r16 = wispIconRgba16()
  let r32 = wispIconRgba32()
  doAssert r16.len == 16 * 16 * 4 and r32.len == 32 * 32 * 4
  doAssert uint8(r16[3]) == 0'u8 and uint8(r32[3]) == 0'u8, "icon corners transparent"
  var opaque16 = 0
  for i in 0 ..< 16 * 16:
    if uint8(r16[i * 4 + 3]) > 0'u8: inc opaque16
  doAssert opaque16 > 40, "icon should have visible pixels"
  echo "test_app_icon passed (png=", png.len, "B ico=", ico.len, "B sizes=", iconCount, ")."

when isMainModule:
  try: main()
  except ErrorCode: quit(1)
