import AppKit

let size = 1024
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
NSColor(calibratedRed: 0.035, green: 0.19, blue: 0.22, alpha: 1).setFill()
NSBezierPath(rect: NSRect(x: 0, y: 0, width: size, height: size)).fill()
NSColor(calibratedRed: 0.25, green: 0.91, blue: 0.79, alpha: 1).setStroke()
let finder = NSBezierPath()
finder.lineWidth = 52; finder.lineCapStyle = .round; finder.lineJoinStyle = .round
for (x, y, dx, dy) in [(280.0, 280.0, 1.0, 1.0), (744, 280, -1, 1), (280, 744, 1, -1), (744, 744, -1, -1)] {
    finder.move(to: NSPoint(x: x, y: y + dy * 105))
    finder.line(to: NSPoint(x: x, y: y))
    finder.line(to: NSPoint(x: x + dx * 105, y: y))
}
finder.stroke()
NSColor.white.setFill()
let spark = NSBezierPath()
spark.move(to: NSPoint(x: 512, y: 675))
for point in [(550.0, 550.0), (675, 512), (550, 474), (512, 349), (474, 474), (349, 512), (474, 550)] {
    spark.line(to: NSPoint(x: point.0, y: point.1))
}
spark.close(); spark.fill()
image.unlockFocus()
guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
      let data = bitmap.representation(using: .png, properties: [:]) else { fatalError("Icon rendering failed") }
try data.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
