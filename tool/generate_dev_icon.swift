import AppKit
let image = NSImage(size: NSSize(width: 1024, height: 1024))
image.lockFocus()
NSColor(calibratedRed: 0.12, green: 0.22, blue: 0.32, alpha: 1).setFill()
NSRect(x: 0, y: 0, width: 1024, height: 1024).fill()
let paragraph = NSMutableParagraphStyle()
paragraph.alignment = .center
("A" as NSString).draw(in: NSRect(x: 0, y: 270, width: 1024, height: 640), withAttributes: [.font: NSFont.systemFont(ofSize: 560, weight: .light), .foregroundColor: NSColor.white, .paragraphStyle: paragraph])
NSColor(calibratedRed: 0.95, green: 0.69, blue: 0.25, alpha: 1).setFill()
NSRect(x: 0, y: 0, width: 1024, height: 260).fill()
("DEV" as NSString).draw(in: NSRect(x: 0, y: 25, width: 1024, height: 215), withAttributes: [.font: NSFont.systemFont(ofSize: 170, weight: .bold), .foregroundColor: NSColor.black, .paragraphStyle: paragraph])
image.unlockFocus()
let bitmap = NSBitmapImageRep(data: image.tiffRepresentation!)!
try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
