import AppKit

@main struct DragMotionTests {
    static func main() {
        var failures: [String] = []
        var checks = 0
        func check(_ condition: Bool, _ name: String) {
            checks += 1
            if !condition { failures.append(name) }
        }
        var drag = DragSession()
        check(drag.move(to: .zero) == nil, "movement before press is ignored")
        drag.begin(at: NSPoint(x: 50, y: 70), windowOrigin: NSPoint(x: 400, y: 200))
        check(drag.move(to: NSPoint(x: 52, y: 71)) == nil, "click jitter does not begin a drag")
        check(!drag.end(), "click stays a click")
        drag.begin(at: NSPoint(x: 50, y: 70), windowOrigin: NSPoint(x: 400, y: 200))
        let first = drag.move(to: NSPoint(x: 60, y: 75))!
        check(first.began && first.runningRow == 1, "drag right starts right-facing animation")
        check(first.origin == NSPoint(x: 410, y: 205), "grab offset is preserved without jumping")
        let second = drag.move(to: NSPoint(x: 80, y: 75))!
        check(!second.began && second.runningRow == 1, "same-direction movement does not restart animation")
        let reverse = drag.move(to: NSPoint(x: 65, y: 75))!
        check(reverse.runningRow == 2, "reverse faces left even while right of original press")
        check(drag.move(to: NSPoint(x: 65.5, y: 75))!.runningRow == 2, "subpixel jitter does not flip facing")
        check(drag.move(to: NSPoint(x: 65, y: 130))!.runningRow == 2, "vertical drag keeps facing")
        check(drag.end() && !drag.isDragging && drag.start == nil, "release clears the drag")
        check(drag.move(to: .zero) == nil, "no movement after release")
        drag.begin(at: NSPoint(x: 500, y: 500), windowOrigin: .zero)
        check(drag.move(to: NSPoint(x: 500, y: 510))!.runningRow == 2, "vertical-only new drag retains prior facing")
        drag.end()
        for row in [1, 2] {
            var playback = Playback(); playback.play(row, now: 100)
            let duration = playback.duration()
            for cycles in [0.0, 1.0, 5.0, 100.0] {
                check(playback.pose(at: 100 + duration * cycles + 0.30, looping: true) == Pose(row: row, column: 2), "run loop progresses after \(cycles) cycles, row \(row)")
            }
            check(playback.pose(at: 100 + duration * 5) == Pose(row: row, column: 7), "manual one-shot previews remain one-shot")
        }
        var run = Playback()
        run.run(1, began: true, now: 1)
        run.run(2, began: false, now: 1.30)
        check(run.pose(at: 1.30, looping: true) == Pose(row: 2, column: 2), "reversal keeps stride")
        run.run(1, began: true, now: 2)
        check(run.started == 2, "new drag resets stride")
        do { try checkSprites(check) } catch { check(false, "sprite loading failed") }
        checkEdges(check)
        checkCuriosity(check)
        checkExplorer(check)
        checkZoom(check)
        do { try checkLife(check) } catch { check(false, "life tests failed") }
        if let path = ProcessInfo.processInfo.environment["MAODU_ZOOM"] { try! zoomDemo(path) }
        if let path = ProcessInfo.processInfo.environment["MAODU_WALK"] { try! explorerDemo(path) }
        if let path = ProcessInfo.processInfo.environment["MAODU_DEMO"] { try! curiosityDemo(path) }
        if let index = CommandLine.arguments.firstIndex(of: "--resources"), index + 1 < CommandLine.arguments.count,
           let destination = CommandLine.arguments.firstIndex(of: "--render-dir"), destination + 1 < CommandLine.arguments.count {
            do { try renderEdgeChecks(resources: URL(fileURLWithPath: CommandLine.arguments[index + 1]), output: URL(fileURLWithPath: CommandLine.arguments[destination + 1])) }
            catch { check(false, "native rendering: \(error)") }
        }
        let result: [String: Any] = ["passed": failures.isEmpty, "checks": checks, "failures": failures, "version": "1.6.0"]
        let data = try! JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
        print(String(data: data, encoding: .utf8)!)
        if !failures.isEmpty { exit(1) }
    }
}
