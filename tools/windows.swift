// Lists the windows of one running program, to check that test windows cannot be seen: swift tools/windows.swift <process number>
import CoreGraphics
import Foundation
let want = Int(CommandLine.arguments.dropFirst().first ?? "0") ?? 0
for w in CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as! [[String: Any]] where w["kCGWindowOwnerPID"] as? Int == want {
	let b = w["kCGWindowBounds"] as! [String: Any]
	print("on screen \(w["kCGWindowIsOnscreen"] ?? 0), see-through \(w["kCGWindowAlpha"] ?? "?"), at \(b["X"]!) \(b["Y"]!), size \(b["Width"]!) \(b["Height"]!)")
}
