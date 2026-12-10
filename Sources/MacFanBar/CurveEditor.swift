import SwiftUI

/// Draggable piecewise-linear curve: external fan output against one input.
struct CurveEditor: View {
    @Binding var curve: FanCurve
    let kind: CurveKind
    /// Current input value, drawn as a marker; nil when the sensor is unavailable.
    let now: Double?
    @ViewState private var selected = 0

    private static let size = CGSize(width: 500, height: 246)
    private static let plot = CGRect(x: 52, y: 8, width: 426, height: 196)
    private static let floor = FanCurve.minimumOutput

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in draw(in: &context) }
                ForEach(Array(curve.points.enumerated()), id: \.offset) { index, point in
                    handle(index, point)
                }
            }
            .frame(width: Self.size.width, height: Self.size.height)
            .coordinateSpace(name: "chart")
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { location in add(at: location) }

            HStack {
                if let now {
                    Label("Now \(format(now)) → \(describe(curve.output(at: now)))", systemImage: "circle.fill")
                        .labelStyle(NowLabelStyle())
                } else {
                    Text("Now: input unavailable").foregroundStyle(.secondary)
                }
                Spacer()
                let point = curve.points[min(selected, curve.points.count - 1)]
                Text("Point \(min(selected, curve.points.count - 1) + 1): \(format(point.x)) → \(Int(point.y))%")
                    .foregroundStyle(.secondary).monospacedDigit()
            }

            HStack(spacing: 8) {
                Text("Presets").foregroundStyle(.secondary)
                ForEach(kind.presets, id: \.name) { preset in
                    Button(preset.name) { curve = preset.curve; selected = 0 }
                }
            }

            Text("Drag a point, or select it and use the arrow keys. Double-click to add a point (up to \(FanCurve.pointLimit.upperBound)); right-click a point to remove it. Below \(Int(Self.floor))% both fans are off: the firmware cannot run them slower.\(kind == .temperature ? " Temperature keeps 3 °C hysteresis." : "")")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func handle(_ index: Int, _ point: CurvePoint) -> some View {
        Circle()
            .fill(index == selected ? Color.white : Color.accentColor)
            .overlay(Circle().strokeBorder(Color.white, lineWidth: 2))
            .frame(width: 14, height: 14)
            .frame(width: 28, height: 28)
            .contentShape(Circle())
            .position(position(point))
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("chart")).onChanged { drag in
                selected = index
                move(index, to: value(at: drag.location))
            })
            .focusable()
            .onMoveCommand { direction in
                selected = index
                let step: (Double, Double)
                switch direction {
                case .left: step = (-1, 0)
                case .right: step = (1, 0)
                case .up: step = (0, 1)
                case .down: step = (0, -1)
                @unknown default: return
                }
                move(index, to: CurvePoint(point.x + step.0, point.y + step.1))
            }
            .contextMenu {
                Button("Remove point") { remove(index) }
                    .disabled(curve.points.count <= FanCurve.pointLimit.lowerBound)
            }
            .accessibilityElement()
            .accessibilityLabel("Point \(index + 1)")
            .accessibilityValue("\(format(point.x)) input, \(Int(point.y))% output")
            .accessibilityAdjustableAction { direction in
                move(index, to: CurvePoint(point.x, point.y + (direction == .increment ? 1 : -1)))
            }
    }

    private func draw(in context: inout GraphicsContext) {
        let plot = Self.plot
        let floorTop = y(Self.floor)
        context.fill(Path(CGRect(x: plot.minX, y: floorTop, width: plot.width, height: plot.maxY - floorTop)),
                     with: .color(.orange.opacity(0.10)))
        context.draw(Text("Off below \(Int(Self.floor))%").font(.caption2).foregroundColor(.orange),
                     at: CGPoint(x: plot.maxX - 6, y: plot.maxY - 6), anchor: .bottomTrailing)
        var grid = Path()
        for tick in kind.ticks { grid.move(to: CGPoint(x: x(tick), y: plot.minY)); grid.addLine(to: CGPoint(x: x(tick), y: plot.maxY)) }
        for level in Self.levels { grid.move(to: CGPoint(x: plot.minX, y: y(level))); grid.addLine(to: CGPoint(x: plot.maxX, y: y(level))) }
        context.stroke(grid, with: .color(.primary.opacity(0.12)), lineWidth: 1)
        for tick in kind.ticks {
            context.draw(Text(kind == .fans ? "\(Int(tick))%" : "\(Int(tick))°").font(.caption2).foregroundColor(.secondary),
                         at: CGPoint(x: x(tick), y: plot.maxY + 4), anchor: .top)
        }
        for level in Self.levels {
            context.draw(Text("\(Int(level))%").font(.caption2).foregroundColor(.secondary),
                         at: CGPoint(x: plot.minX - 6, y: y(level)), anchor: .trailing)
        }

        context.draw(Text(kind.axisTitle).font(.caption).foregroundColor(.secondary),
                     at: CGPoint(x: plot.midX, y: Self.size.height), anchor: .bottom)
        var vertical = context
        vertical.translateBy(x: 8, y: plot.midY)
        vertical.rotate(by: .degrees(-90))
        vertical.draw(Text("External fan output").font(.caption).foregroundColor(.secondary), at: .zero, anchor: .center)

        let vertices = [CGPoint(x: plot.minX, y: y(curve.points[0].y))] + curve.points.map(position)
            + [CGPoint(x: plot.maxX, y: y(curve.points[curve.points.count - 1].y))]
        var line = Path(); line.addLines(vertices)
        var area = line
        area.addLine(to: CGPoint(x: plot.maxX, y: plot.maxY)); area.addLine(to: CGPoint(x: plot.minX, y: plot.maxY)); area.closeSubpath()
        context.fill(area, with: .color(.accentColor.opacity(0.18)))
        context.stroke(line, with: .color(.accentColor), style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))

        if let now, kind.domain.contains(now) {
            var marker = Path()
            marker.move(to: CGPoint(x: x(now), y: plot.minY)); marker.addLine(to: CGPoint(x: x(now), y: plot.maxY))
            context.stroke(marker, with: .color(.orange), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            let dot = CGPoint(x: x(now), y: y(curve.value(at: now)))
            context.fill(Path(ellipseIn: CGRect(x: dot.x - 5, y: dot.y - 5, width: 10, height: 10)), with: .color(.orange))
        }
    }

    private func move(_ index: Int, to target: CurvePoint) {
        var points = curve.points
        let lower = index == 0 ? kind.domain.lowerBound : points[index - 1].x + 1
        let upper = index == points.count - 1 ? kind.domain.upperBound : points[index + 1].x - 1
        points[index] = CurvePoint(min(upper, max(lower, target.x)).rounded(), min(100, max(0, target.y)).rounded())
        curve.points = points
    }
    private func add(at location: CGPoint) {
        let point = value(at: location)
        guard curve.points.count < FanCurve.pointLimit.upperBound,
              Self.plot.insetBy(dx: -4, dy: -4).contains(location),
              !curve.points.contains(where: { abs($0.x - point.x.rounded()) < 1 }) else { return }
        var points = curve.points + [CurvePoint(point.x.rounded(), point.y.rounded())]
        points.sort { $0.x < $1.x }
        curve.points = points
        selected = points.firstIndex { $0.x == point.x.rounded() } ?? 0
    }
    private func remove(_ index: Int) {
        guard curve.points.count > FanCurve.pointLimit.lowerBound else { return }
        curve.points.remove(at: index)
        selected = max(0, index - 1)
    }

    private func x(_ input: Double) -> CGFloat {
        Self.plot.minX + (input - kind.domain.lowerBound) / (kind.domain.upperBound - kind.domain.lowerBound) * Self.plot.width
    }
    private static let levels = [0.0, 30, 50, 75, 100]
    private func y(_ output: Double) -> CGFloat { Self.plot.maxY - output / 100 * Self.plot.height }
    private func position(_ point: CurvePoint) -> CGPoint { CGPoint(x: x(point.x), y: y(point.y)) }
    private func value(at location: CGPoint) -> CurvePoint {
        let span = kind.domain.upperBound - kind.domain.lowerBound
        return CurvePoint(kind.domain.lowerBound + (location.x - Self.plot.minX) / Self.plot.width * span,
                          (Self.plot.maxY - location.y) / Self.plot.height * 100)
    }
    private func format(_ input: Double) -> String { kind == .fans ? "\(Int(input.rounded()))%" : "\(Int(input.rounded())) °C" }
    private func describe(_ output: Double) -> String { output > 0 ? "\(Int(output.rounded()))%" : "Off" }
}

private struct NowLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 8)).foregroundStyle(.orange)
            configuration.title.monospacedDigit()
        }
    }
}

extension CurveKind {
    var title: String { self == .fans ? "Internal fans" : "Temperature" }
    var axisTitle: String { self == .fans ? "macOS fan speed (% of its min–max range)" : "Hotter of CPU and GPU (°C)" }
    var ticks: [Double] { self == .fans ? [0, 25, 50, 75, 100] : [30, 50, 70, 90, 110] }
    var presets: [(name: String, curve: FanCurve)] {
        let points: [(String, [(Double, Double)])] = self == .fans
            ? [("Quiet", [(0, 0), (20, 30), (45, 55), (60, 80)]),
               ("Balanced", [(0, 0), (1, 30), (35, 65), (60, 100)]),
               ("Cool", [(0, 40), (15, 60), (35, 85), (50, 100)])]
            : [("Quiet", [(50, 0), (55, 30), (80, 60), (95, 100)]),
               ("Balanced", [(40, 0), (45, 35), (72, 65), (88, 100)]),
               ("Cool", [(40, 40), (50, 55), (65, 85), (80, 100)])]
        return points.map { ($0.0, FanCurve($0.1.map { CurvePoint($0.0, $0.1) })) }
    }
}
