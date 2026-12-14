import AppKit

// A regular app with windows the integration tests know about. Quits by itself so a crashed
// test run cannot leave it behind.
let app = NSApplication.shared
app.setActivationPolicy(.regular)

let windows = (1...3).map { index -> NSWindow in
    let window = NSWindow(
        contentRect: NSRect(x: 200 + index * 60, y: 200 + index * 60, width: 420, height: 260),
        styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false
    )
    window.title = "Fixture \(index)"
    window.isReleasedWhenClosed = false
    window.orderFront(nil)
    return window
}
// Must never be listed.
let panel = NSPanel(
    contentRect: NSRect(x: 100, y: 100, width: 200, height: 150),
    styleMask: [.titled, .utilityWindow], backing: .buffered, defer: false
)
panel.title = "Fixture Palette"
panel.isFloatingPanel = true
panel.hidesOnDeactivate = false
panel.orderFront(nil)

// SIGUSR1 closes the third window while the test is watching.
signal(SIGUSR1, SIG_IGN)
let closeSignal = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
closeSignal.setEventHandler { windows[2].close() }
closeSignal.resume()

DispatchQueue.main.asyncAfter(deadline: .now() + 60) { exit(0) }
app.run()
