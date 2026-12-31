## Friendly string icon-name -> IconKind mapping for kit/LLM APIs.
## Layer 2.5 (widgets): imports contracts/nodes and std/strutils ONLY.

import std/strutils
import contracts/nodes

proc kitIconKindByName*(name: string): IconKind =
  ## Friendly string icon names -> IconKind (validated by type system).
  case name.toLowerAscii().replace("-", "").replace("_", "")
  of "", "none": ikNone
  of "settings", "gear": ikSettings
  of "search", "find": ikSearch
  of "home": ikHome
  of "arrowleft", "back": ikArrowLeft
  of "arrowright", "forward": ikArrowRight
  of "arrowup", "up": ikArrowUp
  of "arrowdown", "down": ikArrowDown
  of "chevronleft": ikChevronLeft
  of "chevronright": ikChevronRight
  of "chevrondown": ikChevronDown
  of "chevronup": ikChevronUp
  of "check", "done", "ok": ikCheck
  of "close", "x": ikClose
  of "add", "plus": ikAdd
  of "remove", "minus": ikRemove
  of "delete", "trash": ikDelete
  of "edit", "pencil": ikEdit
  of "menu", "hamburger": ikMenu
  of "star": ikStar
  of "person", "user", "account": ikPerson
  of "warning", "alert": ikWarning
  of "info": ikInfo
  of "error", "danger": ikError
  of "favorite", "heart": ikFavorite
  of "lock": ikLock
  of "unlock": ikUnlock
  of "visibility", "eye": ikVisibility
  of "visibilityoff", "eyeoff": ikVisibilityOff
  of "refresh", "reload": ikRefresh
  of "download": ikDownload
  of "upload": ikUpload
  of "folder": ikFolder
  of "folderopen": ikFolderOpen
  of "file", "document": ikFile
  of "image", "photo": ikImage
  of "camera": ikCamera
  of "mic", "microphone": ikMic
  of "volumeon", "volume": ikVolumeOn
  of "volumeoff", "mute": ikVolumeOff
  of "play": ikPlay
  of "pause": ikPause
  of "stop": ikStop
  of "morevertical", "kebab": ikMoreVertical
  of "morehorizontal", "ellipsis": ikMoreHorizontal
  of "sort": ikSort
  of "filter": ikFilter
  of "calendar": ikCalendar
  of "clock", "time": ikClock
  of "mail", "email": ikMail
  of "phone": ikPhone
  else: ikNone
