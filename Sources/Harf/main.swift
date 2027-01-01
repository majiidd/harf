import AppKit

if CommandLineTool.run(CommandLine.arguments) { exit(0) }

#if DEBUG
if Snapshots.run(CommandLine.arguments) { exit(0) }
#endif

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
