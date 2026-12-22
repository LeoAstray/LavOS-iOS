import AppKit

// Solo capturas de la prueba de CI. La zona inferior del mando y el editor
// son oscuros incluso si la página en el escritorio usa fondo blanco.
let url = URL(fileURLWithPath: CommandLine.arguments[1])
guard let image = NSBitmapImageRep(data: try Data(contentsOf: url)) else { exit(1) }
var dark = 0
for y in 55..<86 {
    for x in 10..<90 {
        if let pixel = image.colorAt(x: x * image.pixelsWide / 100, y: y * image.pixelsHigh / 100)?.usingColorSpace(.deviceRGB), pixel.brightnessComponent < 0.28 {
            dark += 1
        }
    }
}
exit(dark > 1250 ? 0 : 1)
