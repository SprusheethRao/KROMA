import SwiftUI
import ImageIO
import PhotosUI
import Photos
import AVFoundation
import UIKit

@main struct KromaApp: App {
    var body: some Scene {
        WindowGroup {
            Finder()
                .preferredColorScheme(.dark)
                .tint(.signal)
        }
    }
}

private extension Color {
    static let signal   = Color(red: 1.0, green: 0.72, blue: 0.18)    // #FFB82E Signal Amber
    static let ivory    = Color(red: 0.957, green: 0.949, blue: 0.925) // #F4F2EC Technical Ivory
    static let obsidian = Color(red: 0.043, green: 0.051, blue: 0.067) // #0B0D11 Monitor Deck
    static let recRed   = Color(red: 0.898, green: 0.224, blue: 0.208) // #E53935 Cinema Rec
}

// Look 2: Cinema Monitor surface — matte obsidian with crisp 0.5pt hairlines.
private struct MonitorCell: ViewModifier {
    var active: Bool = false
    var radius: CGFloat = 6

    func body(content: Content) -> some View {
        content
            .background(active ? Color.signal.opacity(0.16) : Color.obsidian.opacity(0.92),
                        in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(active ? Color.signal.opacity(0.88) : Color.white.opacity(0.16),
                                  lineWidth: active ? 1.0 : 0.5)
                    .allowsHitTesting(false)
            )
    }
}

private extension View {
    func monitorCell(_ active: Bool = false, radius: CGFloat = 6) -> some View {
        modifier(MonitorCell(active: active, radius: radius))
    }
}

final class LensView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    var focus: ((CGPoint) -> Void)?

    private var coordinator: AVCaptureDevice.RotationCoordinator?
    private var observation: NSKeyValueObservation?
    private var configuredID: String?

    func attach(_ device: AVCaptureDevice?) {
        guard device?.uniqueID != configuredID else { rotate(); return }
        configuredID = device?.uniqueID
        observation = nil
        coordinator = nil
        guard let device else { return }
        let rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: preview)
        coordinator = rotation
        observation = rotation.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.rotate() }
        }
    }

    private func rotate() {
        guard let angle = coordinator?.videoRotationAngleForHorizonLevelPreview,
              let connection = preview.connection,
              connection.videoRotationAngle != angle,
              connection.isVideoRotationAngleSupported(angle) else { return }
        connection.videoRotationAngle = angle
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        rotate()
    }

    @objc func tapped(_ gesture: UITapGestureRecognizer) {
        let p = gesture.location(in: self)
        let interest = preview.captureDevicePointConverted(fromLayerPoint: p)
        guard (0...1).contains(interest.x), (0...1).contains(interest.y) else { return }
        focus?(interest)
        let box = UIView(frame: CGRect(x: p.x-30, y: p.y-30, width: 60, height: 60))
        box.layer.borderColor = UIColor(Color.signal).cgColor
        box.layer.borderWidth = 1.25
        box.layer.cornerRadius = 3
        box.isUserInteractionEnabled = false
        addSubview(box)
        UIView.animate(withDuration: 0.3, delay: 0.65, options: [], animations: {
            box.alpha = 0
        }, completion: { _ in box.removeFromSuperview() })
    }
}

struct Preview: UIViewRepresentable {
    let camera: Camera
    let fill: Bool
    let device: AVCaptureDevice?
    let onFocus: (CGPoint) -> Void

    func makeUIView(context: Context) -> LensView {
        let v = LensView()
        v.preview.session = camera.session
        v.preview.videoGravity = fill ? .resizeAspectFill : .resizeAspect
        v.focus = onFocus
        v.addGestureRecognizer(UITapGestureRecognizer(target: v, action: #selector(LensView.tapped(_:))))
        return v
    }

    func updateUIView(_ view: LensView, context: Context) {
        let gravity: AVLayerVideoGravity = fill ? .resizeAspectFill : .resizeAspect
        if view.preview.videoGravity != gravity { view.preview.videoGravity = gravity }
        view.focus = onFocus
        view.attach(device)
    }
}

private struct CompositionGuides: View {
    let grid: Bool
    let macro: Bool
    let sensorBorder: Bool

    var body: some View {
        Canvas { context, size in
            if sensorBorder {
                let frameRect = CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5)
                context.stroke(Path(frameRect), with: .color(.white.opacity(0.20)), lineWidth: 0.5)
                var ticks = Path()
                let t: CGFloat = 12
                for (x, dx) in [(frameRect.minX, CGFloat(1)), (frameRect.maxX, CGFloat(-1))] {
                    for (y, dy) in [(frameRect.minY, CGFloat(1)), (frameRect.maxY, CGFloat(-1))] {
                        ticks.move(to: CGPoint(x: x + dx * t, y: y))
                        ticks.addLine(to: CGPoint(x: x, y: y))
                        ticks.addLine(to: CGPoint(x: x, y: y + dy * t))
                    }
                }
                context.stroke(ticks, with: .color(.ivory.opacity(0.55)), lineWidth: 1.0)
            }
            if grid {
                var p = Path()
                for fraction: CGFloat in [1.0/3.0, 2.0/3.0] {
                    p.move(to: CGPoint(x: size.width * fraction, y: 0))
                    p.addLine(to: CGPoint(x: size.width * fraction, y: size.height))
                    p.move(to: CGPoint(x: 0, y: size.height * fraction))
                    p.addLine(to: CGPoint(x: size.width, y: size.height * fraction))
                }
                context.stroke(p, with: .color(.white.opacity(0.32)), lineWidth: 0.5)
            }
            if macro {
                let half = min(size.width, size.height) * 0.145
                var target = Path()
                for dx: CGFloat in [-1, 1] {
                    for dy: CGFloat in [-1, 1] {
                        let x = size.width / 2 + dx * half
                        let y = size.height / 2 + dy * half
                        target.move(to: CGPoint(x: x - dx * 16, y: y))
                        target.addLine(to: CGPoint(x: x, y: y))
                        target.addLine(to: CGPoint(x: x, y: y - dy * 16))
                    }
                }
                context.stroke(target, with: .color(.black.opacity(0.55)), lineWidth: 2.8)
                context.stroke(target, with: .color(.signal), lineWidth: 1.4)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private enum GateGuide: String, CaseIterable {
    case native = "4:3", square = "1:1", printFrame = "3:2", portrait = "5:4", wide = "16:9", cinema = "2.39:1"
    var ratio: CGFloat {
        switch self {
        case .native: return 4/3
        case .square: return 1
        case .printFrame: return 1.5
        case .portrait: return 1.25
        case .wide: return 16/9
        case .cinema: return 2.39
        }
    }
    var next: GateGuide {
        let all = Self.allCases
        let idx = all.firstIndex(of: self) ?? 0
        return all[(idx + 1) % all.count]
    }
}

private struct GateOverlay: View {
    let guide: GateGuide
    let grid: Bool
    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let aspect = size.width > size.height ? guide.ratio : 1 / guide.ratio
            let w = min(size.width, size.height * aspect)
            let h = w / aspect
            ZStack {
                Path { p in
                    p.addRect(CGRect(origin:.zero,size:size))
                    p.addRect(CGRect(x:(size.width-w)/2,y:(size.height-h)/2,width:w,height:h))
                }.fill(.black.opacity(0.58),style:FillStyle(eoFill:true))
                CompositionGuides(grid:grid,macro:false,sensorBorder:false)
                    .frame(width:w,height:h)
                    .overlay { Rectangle().strokeBorder(Color.signal.opacity(0.75),lineWidth:0.8) }
            }.frame(width:size.width,height:size.height)
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct FinderBounds: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

// Used only inside Settings Form (never inside UIContextMenu/Menu).
private struct PhotoSizes: View {
    @ObservedObject var camera:Camera
    var body: some View {
        let tiers = ["12 MP","24 MP","48 MP"].filter { camera.sizes[$0] != nil }
        Picker("Photo resolution",selection:$camera.resolution) {
            Text("Maximum").tag("Maximum")
            ForEach(tiers,id:\.self) { tier in
                Text(camera.sizes[tier] ?? tier).tag(tier)
            }
            Text("Auto by light").tag("Auto")
            Text("Balanced").tag("Balanced")
        }
    }
}

private struct ExposureScale: View {
    let offset:Double
    var body:some View {
        Canvas { context,size in
            let width = max(0,size.width - 10)
            for i in 0...24 {
                let x = 5 + width * CGFloat(i)/24
                let length:CGFloat = i == 12 ? 9 : (i.isMultiple(of:4) ? 6 : 3)
                context.fill(Path(CGRect(x:x,y:9-length,width:1,height:length)),
                             with:.color(.white.opacity(i == 12 ? 0.92 : 0.36)))
            }
            if offset.isFinite {
                let x = 5 + width * CGFloat(min(3,max(-3,offset)) + 3)/6
                context.fill(Path(CGRect(x:x-1.5,y:0,width:3,height:9)),with:.color(.signal))
            }
        }.frame(height:9).accessibilityLabel("Exposure target offset")
            .accessibilityValue(String(format:"%+.1f EV",offset))
    }
}

struct Finder: View {
    @AppStorage("photeryn.cropPreview15") private var fillFinder = false
    private var immersive: Bool { fillFinder && !gate }
    @State private var gate = false
    @AppStorage("photeryn.instruments") private var showControls = true
    @State private var loupe = false
    @State private var showTray = false
    @AppStorage("photeryn.history") private var showHistory = true
    @AppStorage("photeryn.look") private var look = RenderLook.natural.rawValue
    @AppStorage("photeryn.guide") private var guide = GateGuide.native
    @AppStorage("photeryn.losslessPNG") private var losslessPNG = false
    @StateObject private var cam = Camera()
    @Environment(\.scenePhase) private var scenePhase
    @State private var macro = false
    @State private var studio = false
    @State private var stack = false
    private var stacking: Bool { (macro && stack) || studio }
    @AppStorage("photeryn.keepAnchor") private var keepAnchor = true
    @State private var key = ""
    @State private var adjusted = Set<String>()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selection
    @State private var format = "HEIF"
    @State private var flash = "Off"
    @AppStorage("photeryn.grid") private var grid = false
    @AppStorage("photeryn.level") private var level = false
    @State private var lab = false
    @State private var page = 0
    @AppStorage("photeryn.detail") private var detail = true
    @AppStorage("photeryn.singleDetail15") private var singleDetail = true
    @State private var previousSize = ""

    private func openTools(_ index:Int) {
        showTray = false
        if cam.torchLevel > 0 { cam.light(0) }
        previousSize = cam.resolution
        page = index
        lab = true
    }

    @State private var delay = 0
    @State private var remaining = 0
    @State private var timer: Task<Void, Never>?
    @State private var started: Date?

    private var frozen: Bool { !cam.ready || cam.recoveryPreview || cam.busy || cam.recording || remaining > 0 }
    private var selected: AVCaptureDevice? { cam.lenses.first { $0.uniqueID == cam.selected } }
    private var mainLens: AVCaptureDevice? {
        cam.lenses.first { $0.position == .back && $0.deviceType == .builtInWideAngleCamera }
    }
    private var ultra: AVCaptureDevice? {
        cam.lenses.first { $0.position == .back && $0.deviceType == .builtInUltraWideCamera }
    }
    private var needsSettings: Bool {
        AVCaptureDevice.authorizationStatus(for: .video) == .denied ||
        PHPhotoLibrary.authorizationStatus(for: .addOnly) == .denied
    }

    private func change(_ device: AVCaptureDevice, video: Bool = false, autoMacro: Bool = false, studio: Bool = false, openGate: Bool = false) {
        showTray = false
        loupe = false
        gate = openGate
        macro = autoMacro
        self.studio = studio
        flash = "Off"
        key = ""
        adjusted.removeAll()
        stack = false
        if video { delay = 0 }
        cam.configure(device, video, studio, closeUp: autoMacro)
    }

    private func label(_ device: AVCaptureDevice) -> String {
        if device.position == .front { return "FRT" }
        switch device.deviceType {
        case .builtInUltraWideCamera: return "0.5×"
        case .builtInTelephotoCamera: return "TELE"
        default: return "1×"
        }
    }

    private var raw: Bool { format.contains("RAW") }
    private var opposite: AVCaptureDevice? {
        if selected?.position == .front { return mainLens ?? ultra }
        return cam.lenses.first { $0.position == .front && $0.deviceType == .builtInUltraWideCamera }
            ?? cam.lenses.first { $0.position == .front }
    }
    private var animation: Animation? { reduceMotion ? nil : .snappy(duration: 0.22) }

    private var exportTag: String { losslessPNG ? "PNG" : "HEIF" }

    private var captureInfo: String {
        if gate && !cam.video { return guide.rawValue + " · " + (raw ? "RAW" : (cam.manualExposure ? "M" : (cam.resolution == "Maximum" ? "MAX" : cam.resolution))) }
        if studio { return "AVG · " + exportTag }
        if macro && stack { return "STACK · " + exportTag }
        if cam.video { return cam.maximum.replacingOccurrences(of:"4:3 ",with:"") }
        if raw { return format }
        return "\(format) · \(cam.manualExposure ? "M" : (cam.resolution == "Maximum" ? "MAX" : cam.resolution.uppercased()))"
    }

    private func cycleTorch() {
        let levels = [0, 25, 50, 100]
        let next = levels.first(where: { $0 > cam.torchLevel }) ?? 0
        if next > 0 { flash = "Off" }
        cam.light(next)
    }

    private func cyclePlanes() {
        let options = [5, 9, 15]
        let idx = options.firstIndex(of: planes) ?? 1
        planes = options[(idx + 1) % options.count]
    }

    // Top Cinema Monitor telemetry bar — pure Buttons, zero UIContextMenu/Menu.
    private var bar: some View {
        HStack(spacing: 5) {
            Button { openTools(2) } label: {
                HStack(spacing: 6) {
                    Image("BrandMark").resizable().scaledToFit().frame(width: 20, height: 20)
                    ViewThatFits(in: .horizontal) {
                        Text("KROMA")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .tracking(2.0)
                            .foregroundStyle(Color.ivory)
                            .fixedSize()
                        Color.clear.frame(width: 0, height: 0)
                    }
                }
                .padding(.horizontal, 8)
                .frame(minWidth: 38, minHeight: 38)
                .monitorCell(false, radius: 6)
            }
            .accessibilityLabel("KROMA settings")

            if selected?.hasTorch == true {
                Button(action: cycleTorch) {
                    HStack(spacing: 3) {
                        Image(systemName: cam.torchLevel > 0 ? "flashlight.on.fill" : "flashlight.off.fill")
                            .font(.system(size: 13, weight: .semibold))
                        if cam.torchLevel > 0 {
                            Text("\(cam.torchLevel)%").font(.system(size: 10, weight: .bold, design: .monospaced))
                        }
                    }
                    .foregroundStyle(cam.torchLevel > 0 ? Color.signal : Color.ivory.opacity(0.85))
                    .padding(.horizontal, 8)
                    .frame(minWidth: 38, minHeight: 38)
                    .monitorCell(cam.torchLevel > 0, radius: 6)
                }
                .accessibilityLabel("Continuous light, \(cam.torchLevel) percent")
            }

            if !stacking {
                Button {
                    withAnimation(animation) {
                        showControls.toggle()
                        if !showControls { key = "" }
                    }
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(showControls || !adjusted.isEmpty ? Color.signal : Color.ivory.opacity(0.85))
                        .frame(width: 38, height: 38)
                        .monitorCell(showControls, radius: 6)
                }
                .accessibilityLabel(showControls ? "Hide manual controls" : "Show manual controls")
            }

            Spacer(minLength: 0)

            Button {
                withAnimation(animation) { showTray.toggle() }
            } label: {
                HStack(spacing: 5) {
                    Text(captureInfo)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(showTray ? Color.signal : Color.ivory)
                    Image(systemName: showTray ? "chevron.up" : "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Color.signal)
                }
                .padding(.horizontal, 9)
                .frame(minHeight: 38)
                .monitorCell(showTray, radius: 6)
            }
            .accessibilityLabel("Capture settings, \(captureInfo)")

            TimelineView(.periodic(from: .now, by: 2.0)) { _ in
                let mb = cam.availableMemoryMiB
                let ramText = mb >= 1024 ? String(format: "%.1fG", Double(mb) / 1024.0) : "\(mb)M"
                let ramColor: Color = mb < 500 ? .recRed : (mb < 900 ? .signal : .ivory.opacity(0.75))
                Button { openTools(2) } label: {
                    VStack(spacing: 1) {
                        Text("RAM").font(.system(size: 7, weight: .bold, design: .monospaced)).tracking(0.8)
                            .foregroundStyle(.white.opacity(0.5))
                        Text(ramText).font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(ramColor)
                    }
                    .padding(.horizontal, 7)
                    .frame(minHeight: 38)
                    .monitorCell(mb < 900, radius: 6)
                }
                .accessibilityLabel("Available memory \(mb) megabytes. Open System Health.")
            }

            Button { openTools(2) } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(delay > 0 || (flash != "Off" && !raw && !cam.manualExposure) ? Color.signal : Color.ivory)
                    .frame(width: 38, height: 38)
                    .monitorCell(false, radius: 6)
            }
            .accessibilityLabel("Settings")
        }
        .foregroundStyle(Color.ivory)
        .disabled(frozen)
        .minimumScaleFactor(0.7)
        .lineLimit(1)
    }

    private func trayChip(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(active ? Color.black : Color.ivory.opacity(0.92))
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(active ? Color.signal : Color.white.opacity(0.08),
                            in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(active ? Color.signal : Color.white.opacity(0.14), lineWidth: 0.5)
                )
        }
    }

    private func trayRow<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(0.8)
                .foregroundStyle(.white.opacity(0.55))
                .frame(width: 54, alignment: .leading)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) { content() }
            }
        }
    }

    // Inline Cinema Monitor control tray — completely replaces iOS UIContextMenu/Menu.
    private var controlTray: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("MONITOR CONTROLS · \(mode.uppercased())")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(1.1)
                    .foregroundStyle(Color.signal)
                Spacer()
                if !cam.video && (stacking || !raw) {
                    Text((stacking ? detail : (singleDetail && cam.resolution != "24 MP")) ? look.uppercased() : "ORIGINAL")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color.ivory.opacity(0.7))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
                }
                Button {
                    withAnimation(animation) { showTray = false }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.ivory)
                        .frame(width: 28, height: 28)
                        .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 5))
                }
                .accessibilityLabel("Close control tray")
            }

            if cam.video {
                if !cam.profiles.isEmpty {
                    trayRow("PROFILE") {
                        ForEach(cam.profiles, id: \.self) { profile in
                            trayChip(profile.name, active: cam.profile == profile) {
                                guard let selected, !frozen, profile != cam.profile else { return }
                                key = ""
                                adjusted.removeAll()
                                cam.configure(selected, true, movieProfile: profile)
                            }
                        }
                    }
                }
                if !cam.codecs.isEmpty {
                    trayRow("CODEC") {
                        ForEach(cam.codecs, id: \.self) { name in
                            trayChip(name, active: cam.codec == name) { cam.codec = name }
                        }
                    }
                }
                if let profile = cam.profile, !profile.hdr && !profile.pro {
                    trayRow("RATE") {
                        ForEach([0, 25, 50, 100, 150, 200], id: \.self) { rate in
                            trayChip(rate == 0 ? "AUTO" : "\(rate)M", active: cam.bitrate == rate) {
                                cam.chooseRate(rate)
                                adjusted.removeAll()
                                key = ""
                            }
                        }
                    }
                }
            } else {
                if !stacking {
                    trayRow("FORMAT") {
                        ForEach(cam.formats, id: \.self) { item in
                            trayChip(item, active: format == item) { format = item }
                        }
                    }
                    if !raw && !cam.manualExposure {
                        let tiers = ["48 MP", "24 MP", "12 MP"].filter { cam.sizes[$0] != nil }
                        trayRow("SIZE") {
                            trayChip("MAX", active: cam.resolution == "Maximum") { cam.resolution = "Maximum" }
                            ForEach(tiers, id: \.self) { tier in
                                trayChip(tier, active: cam.resolution == tier) { cam.resolution = tier }
                            }
                            trayChip("AUTO", active: cam.resolution == "Auto") { cam.resolution = "Auto" }
                            trayChip("BAL", active: cam.resolution == "Balanced") { cam.resolution = "Balanced" }
                        }
                        if cam.resolution == "24 MP" {
                            Text("24 MP uses Apple deferred delivery · completes in Photos")
                                .font(.system(size: 10, design: .monospaced)).foregroundStyle(Color.signal.opacity(0.85))
                        }
                    } else {
                        Text(raw ? "RAW dimensions depend on active sensor." : "Manual ISO/Speed locks .speed priority to preserve exact exposure.")
                            .font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(0.62))
                    }
                }
                if gate {
                    trayRow("GUIDE") {
                        ForEach(GateGuide.allCases, id: \.self) { g in
                            trayChip(g.rawValue, active: guide == g) { guide = g }
                        }
                    }
                }
                if !stacking && !raw && !cam.manualExposure && cam.torchLevel == 0 && cam.flashes.count > 1 {
                    trayRow("FLASH") {
                        ForEach(cam.flashes, id: \.self) { item in
                            trayChip(item.uppercased(), active: flash == item) { flash = item }
                        }
                    }
                }
                trayRow("TIMER") {
                    ForEach([0, 3, 10], id: \.self) { sec in
                        trayChip(sec == 0 ? "OFF" : "\(sec)s", active: delay == sec) { delay = sec }
                    }
                }
            }

            trayRow("HUD") {
                trayChip("GRID", active: grid) { grid.toggle() }
                trayChip("LEVEL", active: level) { level.toggle() }
                if !cam.video {
                    trayChip("3× LOUPE", active: loupe) { loupe.toggle() }
                }
                if !gate {
                    trayChip("FILL", active: fillFinder) { fillFinder.toggle() }
                }
                if stacking {
                    trayChip("KEEP ORIG", active: keepAnchor) { keepAnchor.toggle() }
                }
                trayChip("MERGE", active: false) { openTools(1) }
                if !stacking {
                    trayChip("RESET", active: false) { resetControls() }
                }
            }

            if !cam.lastDimensions.isEmpty || !cam.lastCapture.isEmpty {
                HStack(spacing: 6) {
                    Text("LAST").font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundStyle(.white.opacity(0.5))
                    Text(cam.lastDimensions.isEmpty ? cam.lastCapture : "\(cam.lastDimensions) · \(cam.lastDuration)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(Color.ivory.opacity(0.8))
                        .lineLimit(1)
                }
            }
        }
        .padding(11)
        .background(Color.obsidian.opacity(0.96), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.white.opacity(0.20), lineWidth: 0.6)
                .allowsHitTesting(false)
        )
        .shadow(color: .black.opacity(0.65), radius: 14, y: 6)
        .padding(.horizontal, 10)
        .padding(.top, 4)
    }

    private func resetControls() {
        cam.automatic("All")
        adjusted.removeAll()
        key = ""
        flash = "Off"
    }

    private func releaseControl(_ setting:String) {
        if setting == "Zoom" {
            cam.adjust("Zoom",1)
        } else { cam.automatic(setting) }
        if ["Time","ISO","EV"].contains(setting) { adjusted.subtract(["Time","ISO","EV"]) }
        else { adjusted.remove(setting) }
        key = ""
    }

    private var optics: some View {
        HStack(spacing: 2) {
            ForEach(cam.lenses.filter { $0.position == .back }, id: \.uniqueID) { lens in
                let active = lens.uniqueID == cam.selected
                Button { change(lens, video: cam.video, openGate:gate) } label: {
                    Text(label(lens))
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(active ? Color.black : Color.ivory)
                        .frame(width: 46, height: 32)
                        .background(active ? Color.signal : .clear, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .frame(height: 38).contentShape(Rectangle())
                }
                .accessibilityLabel(lens.localizedName)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(.horizontal, 3)
        .monitorCell(false, radius: 7)
        .disabled(frozen)
    }

    private var mode: String {
        if studio { return "Studio" }
        if macro { return "Macro" }
        return cam.video ? "Video" : (gate ? "Open Gate" : "Photo")
    }

    private func modes(vertical: Bool) -> some View {
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            ForEach(["Macro", "Photo", "Open Gate", "Studio", "Video"], id: \.self) { item in
                let active = mode == item
                Button {
                    guard !active else { return }
                    if item == "Macro" {
                        if let ultra { change(ultra, autoMacro: true) }
                    } else if item == "Open Gate" {
                        if let lens = selected?.position == .back ? selected : mainLens { change(lens,openGate:true) }
                    } else if item == "Studio" {
                        if let mainLens { change(mainLens, studio: true) }
                    } else if let lens = (macro ? (mainLens ?? selected) : selected) {
                        change(lens, video: item == "Video")
                    }
                } label: {
                    VStack(spacing: 3) {
                        Text(item.uppercased())
                            .font(.system(size: 10.5, weight: active ? .bold : .medium, design: .monospaced))
                            .tracking(0.5)
                            .foregroundStyle(active ? Color.signal : Color.ivory.opacity(0.75))
                            .lineLimit(1).minimumScaleFactor(0.65)
                        ZStack {
                            Color.clear.frame(height: 2)
                            if active {
                                Rectangle()
                                    .fill(Color.signal)
                                    .frame(width: 22, height: 2)
                                    .matchedGeometryEffect(id: "modeBar", in: selection)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(item)
                .accessibilityAddTraits(active ? .isSelected : [])
                .disabled((item == "Macro" && ultra?.isFocusModeSupported(.continuousAutoFocus) != true) || (item == "Studio" && mainLens == nil) || frozen)
            }
        }
        .padding(.horizontal, 4)
        .monitorCell(false, radius: 8)
        .frame(maxWidth: vertical ? 78 : 480)
        .animation(animation, value: mode)
    }

    private func value(_ x: Double, for setting: String) -> String {
        guard x.isFinite else { return "AUTO" }
        switch setting {
        case "WB": return "\(Int(x.rounded()))K"
        case "ISO": return "\(Int(x.rounded()))"
        case "Time": return x < 0 ? "1/\(Int(pow(2,-x).rounded()))" : String(format: "%.2fs", pow(2,x))
        case "Zoom": return String(format: "%.1f×",x)
        case "EV": return String(format: "%+.1f",x)
        default: return String(format: "%.2f",x)
        }
    }

    private func name(_ setting: String) -> String {
        switch setting {
        case "Time": return "Shutter speed"
        case "EV": return "Exposure compensation"
        case "WB": return "White balance"
        default: return setting
        }
    }

    private func measured(_ setting:String) -> Double? {
        guard let lens = selected, cam.ready, !cam.busy else { return nil }
        switch setting {
        case "ISO": return lens.iso > 0 ? Double(lens.iso) : nil
        case "Time":
            let t = lens.exposureDuration.seconds
            return t.isFinite && t > 0 ? log2(t) : nil
        case "WB":
            let kelvin = ReadKelvin(lens)
            return kelvin.isFinite && kelvin > 0 ? Double(kelvin) : nil
        case "Focus": return Double(lens.lensPosition)
        case "Zoom": return Double(lens.videoZoomFactor)
        default: return Double(lens.exposureTargetBias)
        }
    }

    private func instrumentButton(_ setting:String) -> some View {
        let active = key == setting
        let manual = ["ISO","Time"].contains(setting) ? cam.manualExposure || cam.exposureHeld : adjusted.contains(setting)
        let live = measured(setting)
        let reading = (live ?? cam.values[setting]).map { value($0,for:setting) } ?? "–"
        let label = setting == "Time" ? "SHUTTER" : setting.uppercased()
        return Button {
            withAnimation(animation) {
                showTray = false
                key = active ? "" : setting
            }
        } label: {
            VStack(spacing: 3) {
                HStack(spacing: 3) {
                    if manual { Circle().fill(Color.signal).frame(width: 4, height: 4) }
                    Text(label).tracking(0.6).font(.system(size: 8.5, weight: .bold, design: .monospaced))
                }.foregroundStyle(active ? Color.signal : .white.opacity(0.55))
                Text(reading).font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(active || manual ? Color.signal : Color.ivory)
            }
            .lineLimit(1).minimumScaleFactor(0.58)
            .frame(maxWidth: .infinity, minHeight: 42)
            .background(active ? Color.signal.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 5))
            .contentShape(Rectangle())
        }
        .accessibilityLabel(name(setting)).accessibilityValue((manual ? "Manual " : "Live ") + reading)
        .accessibilityHint(active ? "Hide adjustment" : "Adjust " + name(setting))
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func controls(at date:Date) -> some View {
        let offset = Double(selected?.exposureTargetOffset ?? 0)
        let items = ["EV","ISO","Time","WB","Focus","Zoom"].filter { k in
            !(gate && k == "Zoom") && (cam.ranges[k].map { $0.lowerBound < $0.upperBound } ?? false)
        }
        return VStack(spacing: 2) {
            HStack(spacing: 0) {
                ForEach(items.indices, id: \.self) { idx in
                    let k = items[idx]
                    if idx > 0 {
                        Rectangle().fill(Color.white.opacity(0.12)).frame(width: 0.5, height: 24)
                    }
                    instrumentButton(k)
                }
            }
            ExposureScale(offset: offset)
        }
        .padding(.horizontal, 4).padding(.vertical, 3)
        .disabled(!cam.ready || cam.busy || remaining > 0)
    }

    private func adjust(_ setting: String, to x: Double) {
        if setting == "EV" { adjusted.subtract(["ISO", "Time"]) }
        if setting == "ISO" || setting == "Time" { adjusted.remove("EV") }
        adjusted.insert(setting)
        cam.adjust(setting, x)
    }

    @ViewBuilder private var adjustment: some View {
        if let range = cam.ranges[key], range.lowerBound < range.upperBound {
            let setting = key
            let sensor = measured(setting)
            let automatic = !adjusted.contains(setting) && !(cam.manualExposure && ["ISO","Time"].contains(setting))
            let initial = automatic ? sensor ?? cam.values[setting] : cam.values[setting]
            let current = min(range.upperBound,max(range.lowerBound,initial ?? range.lowerBound))
            HStack(spacing: 6) {
                Button(setting == "Zoom" ? "1×" : (["ISO","Time"].contains(setting) ? "AUTO AE" : "AUTO")) { releaseControl(setting) }
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color.signal)
                    .frame(minWidth: 48, minHeight: 40)
                    .accessibilityLabel(["ISO","Time"].contains(setting) ? "Auto exposure" : "Reset " + name(setting)).disabled(frozen)
                Slider(value: Binding(get: { current }, set: { adjust(setting, to: $0) }), in: range)
                    .tint(.signal)
                    .accessibilityLabel(name(setting))
                    .accessibilityValue(value(current, for: setting))
                Text(value(current, for: setting))
                    .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.ivory)
                    .lineLimit(1).minimumScaleFactor(0.72).frame(width: 68)
                Button { withAnimation(animation) { key = "" } } label: {
                    Image(systemName: "checkmark").font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color.signal)
                        .frame(width: 38, height: 40)
                }.accessibilityLabel("Close slider")
            }
            .padding(.horizontal, 8)
            .monitorCell(true, radius: 7)
            .disabled(!cam.ready || cam.busy || remaining > 0)
        }
    }

    @AppStorage("photeryn.planes") private var planes = 9

    private func markButton(_ first: Bool) -> some View {
        let position = first ? cam.markA : cam.markB
        let title = first ? "A" : "B"
        return Button { cam.markFocus(first:first) } label: {
            VStack(spacing: 3) {
                Text("MARK " + title).font(.system(size: 9, weight: .bold, design: .monospaced)).tracking(0.6)
                Text(position.map { String(format:"%.3f",Double($0)) } ?? "—")
                    .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
            }
            .frame(maxWidth: .infinity, minHeight: 42).contentShape(Rectangle())
            .foregroundStyle(position == nil ? Color.ivory : Color.signal)
        }.accessibilityHint("Tap a detail and let focus settle before marking it.")
    }

    // Zero Menu: tap PLANES directly to cycle 5 → 9 → 15.
    private var focusRange: some View {
        HStack(spacing: 0) {
            Button {
                cam.clearMarks()
                cam.status = ""
                cam.automatic("Focus")
            } label: {
                Text("AUTO").font(.system(size: 11, weight: .bold, design: .monospaced)).tracking(0.8)
                    .frame(maxWidth: .infinity, minHeight: 42).contentShape(Rectangle())
            }.foregroundStyle(cam.markA == nil && cam.markB == nil ? Color.signal : Color.ivory)
            Rectangle().fill(Color.white.opacity(0.12)).frame(width: 0.5, height: 24)
            markButton(true)
            Rectangle().fill(Color.white.opacity(0.12)).frame(width: 0.5, height: 24)
            markButton(false)
            Rectangle().fill(Color.white.opacity(0.12)).frame(width: 0.5, height: 24)
            Button(action: cyclePlanes) {
                VStack(spacing: 3) {
                    Text("PLANES").font(.system(size: 9, weight: .bold, design: .monospaced)).tracking(0.6)
                        .foregroundStyle(.white.opacity(0.55))
                    Text("\(planes)").font(.system(size: 12.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color.signal)
                }.frame(maxWidth: .infinity, minHeight: 42).contentShape(Rectangle())
            }
            .accessibilityLabel("Marked focus planes, \(planes). Tap to cycle 5, 9 or 15.")
        }.lineLimit(1).minimumScaleFactor(0.72).disabled(frozen)
    }

    private var macroPanel: some View {
        VStack(spacing: 4) {
            if cam.busy {
                if cam.macroTotal > 0 {
                    HStack(spacing: 4) {
                        ForEach(0..<cam.macroTotal, id: \.self) { index in
                            Rectangle().fill(index < cam.macroStep || cam.macroBlending ? Color.signal : Color.white.opacity(0.20))
                                .frame(height: 3)
                        }
                    }.padding(.horizontal, 16).accessibilityHidden(true)
                }
                HStack(spacing: 8) {
                    if cam.macroStep == 0 || cam.macroBlending {
                        ProgressView().controlSize(.small).tint(.signal).accessibilityHidden(true)
                    }
                    Text(cam.status).font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .multilineTextAlignment(.center)
                }
                if cam.macroTotal > 0 && cam.macroMegapixels > 0 {
                    Text("\(cam.macroTotal) \(studio ? "FRAMES" : "PLANES") · \(cam.macroMegapixels) MP · \(exportTag)")
                        .font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(0.6))
                }
            } else if studio {
                HStack(spacing: 10) {
                    Image(systemName: "square.stack.3d.up").foregroundStyle(Color.signal)
                    Text("STUDIO AVERAGING").font(.system(size: 11, weight: .bold, design: .monospaced)).tracking(0.8)
                    Spacer()
                    Text("HOLD STEADY · \(exportTag)").font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(0.6))
                }.padding(.horizontal, 12).frame(minHeight: 42)
            } else {
                focusRange
            }
        }
        .accessibilityElement(children: .contain)
        .frame(maxWidth: .infinity)
    }

    private var status: some View {
        VStack(spacing: 4) {
            Text(cam.status)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12).padding(.vertical, 8)
            if let percent = cam.exportPercent, cam.busy {
                ProgressView(value:Double(percent),total:100)
                    .frame(width:210).tint(.signal)
                Text("\(exportTag) · \(percent)%").font(.system(size: 10, design: .monospaced)).padding(.bottom,6)
            }
            if cam.needsRestart {
                Button("START RECOVERY PREVIEW") {
                    key = ""; adjusted.removeAll(); studio = false; macro = false; stack = false; gate = false
                    cam.start(recover:true)
                }.font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(Color.signal).frame(minHeight:40)
                Button("VIEW DIAGNOSTICS") { openTools(2) }
                    .font(.system(size: 11, weight: .semibold, design: .monospaced)).frame(minHeight:36)
            } else if cam.recoveryPreview, let mainLens {
                Button("RESTORE FULL CAMERA") { change(mainLens) }
                    .font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(Color.signal).frame(minHeight:40)
            } else if needsSettings {
                Button("OPEN SETTINGS") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }.font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(Color.signal).frame(minHeight: 40)
            } else if !cam.ready, let mainLens, cam.status.hasSuffix("unavailable.") {
                Button("RETRY MAIN CAMERA") { change(mainLens) }
                    .font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(Color.signal).frame(minHeight: 40)
            }
        }
        .monitorCell(false, radius: 8)
        .padding(8)
    }

    private func focus(_ point: CGPoint) {
        if showTray { withAnimation(animation) { showTray = false } }
        adjusted.remove("Focus")
        cam.tap(point)
    }

    // One preview layer stays connected as controls expand and the phone rotates.
    // Only the preview gravity changes. Capture dimensions and lens zoom stay untouched.
    private func liveImage(_ proxy: GeometryProxy, _ anchor: Anchor<CGRect>?) -> some View {
        let screen = CGRect(origin:.zero,size:proxy.size)
        let rect = gate ? (anchor.map { proxy[$0] } ?? screen) : screen
        let ratio: CGFloat = cam.video ? (cam.profile?.aspect ?? 16.0/9.0) : 4.0/3.0
        let aspect = screen.width > screen.height ? ratio : 1 / ratio
        let width = immersive ? rect.width : min(rect.width,rect.height * aspect)
        let height = immersive ? rect.height : width / aspect
        return Preview(camera:cam,fill:immersive,device:cam.ready ? selected : nil,onFocus:focus)
            .frame(width:rect.width,height:rect.height)
            .scaleEffect(loupe ? 3 : 1)
            .clipped()
            .contentShape(Rectangle())
            .allowsHitTesting(!frozen)
            .accessibilityLabel(immersive ? "Full screen preview, edges cropped" : "Full frame preview")
            .overlay {
                ZStack {
                    if !loupe {
                        if gate && !cam.video { GateOverlay(guide:guide,grid:grid) }
                        else { CompositionGuides(grid:grid,macro:macro,sensorBorder:!immersive) }
                    }
                    if level && cam.ready { HorizonGuide() }
                }.frame(width:width,height:height).allowsHitTesting(false)
            }
            .overlay {
                if !gate {
                    LinearGradient(stops:[
                        .init(color:.black.opacity(0.55),location:0),
                        .init(color:.clear,location:0.18),
                        .init(color:.clear,location:0.74),
                        .init(color:.black.opacity(0.65),location:1)
                    ], startPoint:.top,endPoint:.bottom).allowsHitTesting(false)
                }
            }
            .position(x:rect.midX,y:rect.midY)
    }

    private func viewfinder(wide: Bool) -> some View {
        ZStack {
            Color.clear.allowsHitTesting(false)
                .anchorPreference(key:FinderBounds.self,value:.bounds) { $0 }
                .padding(.top,wide ? 44 : 0)
                .padding(.bottom,(!stacking || macro) ? 48 : 0)
            Group {
                if remaining > 0 {
                    Text("\(remaining)").font(.system(size: 84, weight: .ultraLight, design: .monospaced))
                        .foregroundStyle(Color.signal)
                        .shadow(color: .black, radius: 10)
                } else if (!cam.status.isEmpty || cam.recoveryPreview || cam.needsRestart) && !(stacking && cam.busy) {
                    status.frame(maxHeight: .infinity, alignment: cam.ready ? .top : .center)
                } else if let started, cam.recording {
                    HStack(spacing: 6) {
                        Circle().fill(Color.recRed).frame(width: 8, height: 8)
                        Text(started, style: .timer).font(.system(size: 13, weight: .bold, design: .monospaced))
                    }
                    .fixedSize().padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Color.obsidian.opacity(0.92), in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.recRed, lineWidth: 0.8))
                    .padding(.top, 8)
                    .frame(maxHeight: .infinity, alignment: .top)
                } else if !stacking && !cam.video && (delay > 0 || (flash != "Off" && !raw && !cam.manualExposure)) {
                    HStack(spacing: 8) {
                        if delay > 0 { Label("\(delay)s", systemImage: "timer") }
                        if flash != "Off" && !raw && !cam.manualExposure { Label(flash.uppercased(), systemImage: "bolt.fill") }
                    }
                    .font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(Color.signal)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .monitorCell(true, radius: 5)
                    .padding(.top, 8).frame(maxHeight: .infinity, alignment: .top)
                }
            }.padding(.top,wide ? 44 : 0)

            if loupe || (cam.values["Zoom"] ?? 1) > cam.upscaleAt {
                VStack {
                    if loupe {
                        Button("3× LOUPE · EXIT ×") { loupe = false }
                            .padding(.horizontal, 12).frame(height: 34).monitorCell(true, radius: 6)
                    } else {
                        Text("DIGITAL UPSCALE WARNING")
                            .padding(.horizontal, 10).padding(.vertical, 6).monitorCell(true, radius: 5)
                    }
                    Spacer()
                }.font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(Color.signal).padding(.top,wide ? 88 : 48)
            }

            if showTray && !frozen {
                VStack {
                    controlTray
                    Spacer(minLength: 0)
                }
                .padding(.top, wide ? 44 : 0)
                .transition(.opacity)
            }

            if (!stacking || macro) && cam.ready && !cam.busy && remaining == 0 {
                VStack {
                    Spacer(minLength: 0)
                    if key.isEmpty {
                        if macro { macroChoice }
                        else {
                            HStack(spacing: 8) {
                                if selected?.position == .back { optics }
                                if showControls && !cam.manualExposure && selected?.isExposureModeSupported(.locked) == true {
                                    Button { cam.holdExposure() } label: {
                                        Label(cam.exposureHeld ? "AE LOCK" : "AE", systemImage: cam.exposureHeld ? "lock.fill" : "lock.open")
                                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                            .foregroundStyle(cam.exposureHeld ? Color.signal : Color.ivory)
                                            .padding(.horizontal, 10).frame(height: 38)
                                            .monitorCell(cam.exposureHeld, radius: 7)
                                    }.disabled(frozen)
                                }
                            }
                        }
                    } else {
                        adjustment.frame(maxWidth: 420).transition(.opacity)
                    }
                }
                .padding(.horizontal, 10).padding(.bottom, 8)
            }
        }.clipped()
    }

    private var macroChoice: some View {
        HStack(spacing: 2) {
            ForEach([false,true],id: \.self) { useStack in
                Button {
                    guard useStack != stack, let ultra else { return }
                    stack = useStack
                    flash = "Off"
                    adjusted.removeAll()
                    cam.configure(ultra,false,useStack,closeUp:true)
                } label: {
                    Text(useStack ? "FOCUS STACK" : "SINGLE")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(stack == useStack ? Color.black : Color.ivory)
                        .padding(.horizontal, 14).frame(height: 32)
                        .background(stack == useStack ? Color.signal : Color.clear, in: RoundedRectangle(cornerRadius: 5))
                        .frame(height: 38).contentShape(Rectangle())
                }
                .disabled(frozen || (useStack && !cam.canStack))
                .accessibilityAddTraits(stack == useStack ? .isSelected : [])
            }
        }.padding(.horizontal, 3).monitorCell(false, radius: 7)
    }

    private func expose() {
        if stacking { cam.automaticMacro(studio: studio) }
        else { cam.shoot(format,flash,macro:macro,gate:gate ? guide.rawValue : nil) }
    }

    private func cancelTimer() {
        timer?.cancel()
        timer = nil
        remaining = 0
    }

    private func trigger() {
        showTray = false
        loupe = false
        if cam.canCancelMacro { cam.cancelMacro(); return }
        if remaining > 0 { cancelTimer(); return }
        guard cam.ready && !cam.busy else { return }
        guard !cam.video && delay > 0 else { expose(); return }
        remaining = delay
        timer = Task { @MainActor in
            while remaining > 0 {
                do { try await Task.sleep(for: .seconds(1)) }
                catch { return }
                guard !Task.isCancelled else { return }
                remaining -= 1
            }
            guard scenePhase == .active else { return }
            expose()
            timer = nil
        }
    }

    private var shutterLabel: String {
        if cam.canCancelMacro { return "Cancel \(mode) capture" }
        if remaining > 0 { return "Cancel timer" }
        if cam.recording { return "Stop recording" }
        if cam.video { return "Start recording" }
        if studio { return "Capture averaged studio photo" }
        return stack ? "Capture automatic focus stack" : (macro ? "Take single macro photo" : "Take photo")
    }

    private var shutter: some View {
        let cancel = cam.canCancelMacro || remaining > 0
        return Button(action: trigger) {
            ZStack {
                Circle().fill(Color.obsidian)
                Circle().strokeBorder(Color.ivory.opacity(cam.busy ? 0.35 : 0.92), lineWidth: 2.5)
                if cam.macroTotal > 0 && !cam.macroBlending {
                    Circle().trim(from:0,to:min(1,CGFloat(cam.macroStep)/CGFloat(cam.macroTotal)))
                        .stroke(Color.signal,style:StrokeStyle(lineWidth:3,lineCap:.butt))
                        .padding(1.25).rotationEffect(.degrees(-90))
                        .animation(animation,value:cam.macroStep)
                }
                if cancel {
                    Image(systemName: "xmark").font(.title2.weight(.semibold)).foregroundStyle(Color.signal)
                } else if cam.busy && !cam.recording {
                    ProgressView().tint(.signal)
                } else {
                    RoundedRectangle(cornerRadius: cam.recording ? 6 : 30)
                        .fill(cam.video ? Color.recRed : Color.ivory)
                        .frame(width: cam.recording ? 30 : 58, height: cam.recording ? 30 : 58)
                }
            }
            .frame(width: 74, height: 74)
            .shadow(color:.black.opacity(0.45),radius:6,y:2)
            .contentShape(Circle())
            .animation(animation, value: cam.recording)
        }
        .disabled(!cancel && (!cam.ready || cam.busy || cam.recoveryPreview))
        .accessibilityLabel(shutterLabel)
    }

    private func captureRail(vertical: Bool) -> some View {
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
        return ZStack {
            layout {
                Button { openTools(0) } label: {
                    VStack(spacing: 3) {
                        if cam.hasRecovery {
                            Image(systemName:"exclamationmark.icloud").foregroundStyle(Color.signal)
                            Text("RETRY").font(.system(size: 8.5, weight: .bold, design: .monospaced)).foregroundStyle(Color.signal)
                        } else if showHistory, let url = cam.lastPreview {
                            HistoryPreview(url:url,side:128).id(cam.lastCapture)
                                .frame(width:44,height:44).clipShape(RoundedRectangle(cornerRadius: 6))
                        } else {
                            Image(systemName: "photo.on.rectangle").font(.system(size: 17))
                            Text("ROLL").font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        }
                    }
                    .frame(width: 52, height: 52)
                    .monitorCell(cam.hasRecovery, radius: 8)
                }
                .accessibilityLabel(cam.hasRecovery ? "Gallery, pending save" : "Gallery, Merge and Settings")
                .disabled(cam.busy || cam.recording || remaining > 0)

                Spacer(minLength: 80)

                if cam.canCancelMacro || remaining > 0 {
                    Button("ABORT", action: trigger)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color.signal)
                        .frame(width: 52, height: 52)
                        .monitorCell(true, radius: 8)
                } else if gate {
                    // Direct tap-to-cycle framing guide (zero Menu).
                    Button { guide = guide.next } label: {
                        VStack(spacing: 2) {
                            Image(systemName: "aspectratio").font(.system(size: 16))
                            Text(guide.rawValue).font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(Color.signal)
                        }
                        .frame(width: 52, height: 52)
                        .monitorCell(false, radius: 8)
                    }
                    .disabled(frozen)
                    .accessibilityLabel("Framing guide, \(guide.rawValue). Tap to cycle.")
                } else if !stacking && !macro, let opposite {
                    Button { change(opposite, video: cam.video) } label: {
                        Image(systemName: "arrow.triangle.2.circlepath.camera")
                            .font(.system(size: 19)).frame(width: 52, height: 52)
                            .monitorCell(false, radius: 8)
                    }.disabled(frozen).accessibilityLabel("Switch front and rear camera")
                } else {
                    Button { openTools(2) } label: {
                        Image(systemName:"gearshape").font(.system(size: 18, weight: .medium))
                            .frame(width: 52, height: 52)
                            .monitorCell(false, radius: 8)
                    }.disabled(cam.busy || cam.recording).accessibilityLabel("Settings")
                }
            }
            shutter
        }
    }

    @ViewBuilder private var meters: some View {
        if stacking { macroPanel }
        else if cam.ready && !cam.recoveryPreview {
            TimelineView(.periodic(from:.now,by:0.35)) { context in
                controls(at:context.date)
            }
        }
    }

    private var deck: some View {
        meters
            .padding(.horizontal, 4)
            .frame(maxWidth: 480, minHeight: 50)
            .monitorCell(false, radius: 8)
    }

    private var portraitFinder: some View {
        VStack(spacing: 5) {
            bar.padding(.horizontal, 10)
            viewfinder(wide: false).frame(maxWidth: .infinity, maxHeight: .infinity)
            if stacking || showControls { deck.padding(.horizontal, 10) }
            modes(vertical: false).padding(.horizontal, 10)
            captureRail(vertical: false).padding(.horizontal, 28).padding(.vertical, 6)
        }
    }

    // Float the top bar in landscape so the full 4:3 / 16:9 frame gets maximum height.
    private var landscapeFinder: some View {
        HStack(spacing: 6) {
            modes(vertical: true)
            VStack(spacing: 4) {
                viewfinder(wide: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .top) { bar.padding(.horizontal, 4) }
                if stacking || showControls { deck }
            }
            captureRail(vertical: true).padding(.vertical, 12)
        }
    }

    var body: some View {
        GeometryReader { geo in
            Group {
                if geo.size.width > geo.size.height { landscapeFinder }
                else { portraitFinder }
            }
            .frame(width:geo.size.width,height:geo.size.height)
        }
        .backgroundPreferenceValue(FinderBounds.self) { anchor in
            GeometryReader { proxy in liveImage(proxy,anchor) }
                .ignoresSafeArea(.container,edges:.all)
        }
        .statusBarHidden(true)
        .foregroundStyle(Color.ivory)
        .buttonStyle(.plain)
        .background(Color.black.ignoresSafeArea())
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .sensoryFeedback(.selection, trigger: mode)
        .sensoryFeedback(.selection, trigger: key)
        .sensoryFeedback(.selection, trigger: showTray)
        .sheet(isPresented:$lab,onDismiss:{
            if previousSize != cam.resolution, !cam.video, !stacking, let selected {
                key = ""
                adjusted.removeAll()
                cam.configure(selected,false,false,closeUp:macro)
            }
        }) {
            TabView(selection:$page) {
                Gallery(camera:cam).tabItem { Label("Gallery",systemImage:"photo.on.rectangle") }.tag(0)
                Lab().tabItem { Label("Merge",systemImage:"square.stack.3d.up") }.tag(1)
                CameraSettings(camera:cam).tabItem { Label("Settings",systemImage:"gearshape") }.tag(2)
            }.tint(.signal)
        }
        .onAppear { if cam.lenses.isEmpty { cam.start() } }
        .onChange(of:cam.resolution) { _,_ in
            if !lab, cam.ready, !cam.video, !stacking, let selected {
                key = ""
                adjusted.removeAll()
                cam.configure(selected,false,false,closeUp:macro)
            }
        }
        .onChange(of: cam.ready) { _, ready in
            if ready && !cam.video && !stacking && !cam.formats.contains(format) {
                format = cam.formats.first ?? "JPEG"
            }
        }
        .onChange(of: cam.recording) { _, recording in started = recording ? Date() : nil }
        .task(id:cam.status) {
            let message = cam.status
            guard message.contains("saved to Photos"), !message.contains("only"),
                  !message.contains("unavailable"), !message.contains("pending"),
                  !message.contains("failed"), !message.contains("incomplete"),
                  !message.contains("developing"), !message.contains("first frame") else { return }
            do { try await Task.sleep(for:.seconds(2.5)) } catch { return }
            if !cam.busy && cam.status == message { cam.status = "" }
        }
        .onChange(of: cam.status) { _, message in
            if !message.isEmpty && !cam.busy {
                UIAccessibility.post(notification: .announcement, argument: message)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { cancelTimer(); showTray = false }
            if phase == .background || phase == .active { cam.setBackground(phase == .background) }
            if phase == .background { cam.light(0) }
            if phase == .background && cam.canCancelMacro { cam.cancelMacro() }
            if phase == .active && cam.lenses.isEmpty && cam.status.contains("Settings") &&
                AVCaptureDevice.authorizationStatus(for: .video) == .authorized && !cam.ready {
                cam.start()
            }
        }
    }
}

private struct HistoryPreview: View {
    let url: URL
    let side: Int
    @State private var photo: UIImage?
    var body: some View {
        Group {
            if let photo { Image(uiImage:photo).resizable().scaledToFit() }
            else { Image(systemName:"photo").foregroundStyle(.secondary).accessibilityLabel("Preview unavailable") }
        }
        .task(id:url) {
            let file = url, length = side
            let bitmap = await Task.detached(priority:.userInitiated) { () -> CGImage? in
                guard let source = CGImageSourceCreateWithURL(file as CFURL,nil) else { return nil }
                return CGImageSourceCreateThumbnailAtIndex(source,0,[
                    kCGImageSourceCreateThumbnailFromImageAlways:true,
                    kCGImageSourceThumbnailMaxPixelSize:length] as CFDictionary)
            }.value
            guard !Task.isCancelled else { return }
            photo = bitmap.map { UIImage(cgImage:$0) }
        }
    }
}

private struct Review: View {
    let item: CaptureEntry
    @State private var original = false
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                if FileManager.default.fileExists(atPath:item.path(".jpg").path) {
                    HistoryPreview(url:item.path(original ? "-original.jpg" : ".jpg"),side:1600)
                        .frame(maxWidth:.infinity)
                    if FileManager.default.fileExists(atPath:item.path("-original.jpg").path) {
                        Picker("Compare",selection:$original) {
                            Text("Original").tag(true)
                            Text("Result").tag(false)
                        }.pickerStyle(.segmented)
                    }
                } else if FileManager.default.fileExists(atPath:item.path("-original.jpg").path) {
                    HistoryPreview(url:item.path("-original.jpg"),side:1600).frame(maxWidth:.infinity)
                    Text("Original preview · open Photos for the result").font(.footnote)
                } else { Label("View the saved file in Photos",systemImage:"photo.on.rectangle") }
                VStack(alignment:.leading,spacing:12) {
                    Text("CAPTURE REPORT").font(.caption.bold()).tracking(1.4).foregroundStyle(Color.signal)
                    Text(item.note).font(.body).fixedSize(horizontal:false,vertical:true)
                    Divider()
                    if !item.size.isEmpty { LabeledContent("Output",value:item.size).monospacedDigit() }
                    LabeledContent("Saved",value:item.date.formatted())
                    LabeledContent("KROMA",value:item.version)
                    Text(item.stem).font(.caption.monospaced()).foregroundStyle(.secondary)
                }
                .font(.subheadline).textSelection(.enabled).padding(16)
                .frame(maxWidth:.infinity,alignment:.leading)
                .monitorCell(false, radius: 12)

                Text("Gallery shows local previews. Inspect the full files in Photos for sharpness, colour and HDR.")
                    .font(.footnote).foregroundStyle(.secondary)
            }.padding()
        }.navigationTitle(item.mode).navigationBarTitleDisplayMode(.inline)
    }
}

private struct Gallery: View {
    @ObservedObject var camera: Camera
    @Environment(\.dismiss) private var dismiss
    @State private var items: [CaptureEntry] = []
    @State private var message = ""
    @AppStorage("photeryn.history") private var history = true
    var body: some View {
        NavigationStack {
            List {
                if camera.hasRecovery || camera.busy {
                    Section("Pending capture") {
                        if camera.busy { ProgressView() }
                        else { Button("Retry pending save to Photos") { camera.retrySave() } }
                        if !camera.status.isEmpty { Text(camera.status).font(.footnote) }
                    }
                }
                if items.isEmpty {
                    ContentUnavailableView("No captures yet",systemImage:"photo.on.rectangle",
                        description:Text(history ? "New photos and recordings appear here after saving to Photos." : "Turn on Gallery history in Settings to record new captures."))
                } else {
                    Section {
                        ForEach(items) { item in
                            NavigationLink { Review(item:item) } label: {
                                HStack(spacing:14) {
                                    HistoryPreview(url:item.path(".jpg"),side:180)
                                        .frame(width:68,height:68).background(.black,in:RoundedRectangle(cornerRadius:6))
                                    VStack(alignment:.leading,spacing:4) {
                                        Text(item.mode).font(.headline)
                                        Text(item.date.formatted()).font(.caption).foregroundStyle(.secondary)
                                        Text(item.size.isEmpty ? item.note : item.size).font(.caption.monospaced())
                                        if item.mode == "Macro Stack" || item.mode == "Studio" {
                                            Text(item.note).font(.caption).foregroundStyle(Color.signal).lineLimit(3)
                                        }
                                    }
                                }
                            }
                        }.onDelete { offsets in
                            do { for i in offsets { try items[i].remove() } }
                            catch { message = "Some previews could not be removed." }
                            items = CaptureEntry.list()
                        }
                    } footer: {
                        Text("Swipe to remove local history. Your files in Photos stay untouched.")
                    }
                }
                if !message.isEmpty { Text(message) }
            }.navigationTitle("Gallery")
            .toolbar { Button("Done") { dismiss() } }
            .task(id:camera.busy) {
                let updated = await Task.detached { CaptureEntry.list() }.value
                if !Task.isCancelled { items = updated }
            }
        }
    }
}

private struct CameraSettings: View {
    @AppStorage("photeryn.cropPreview15") private var fillFinder = false
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var camera: Camera
    @AppStorage("photeryn.captureLog") private var captureLog = ""
    @AppStorage("photeryn.look") private var look = RenderLook.natural.rawValue
    @AppStorage("photeryn.wideSweep") private var wideSweep = false
    @AppStorage("photeryn.fullFrame") private var fullFrame = true
    @AppStorage("photeryn.metal") private var metal = false
    @AppStorage("photeryn.studioCount") private var studioCount = 4
    @AppStorage("photeryn.handheld") private var handheld = false
    @AppStorage("photeryn.detail") private var detail = true
    @AppStorage("photeryn.singleDetail15") private var singleDetail = true
    @AppStorage("photeryn.losslessPNG") private var losslessPNG = false
    @AppStorage("photeryn.history") private var history = true
    @AppStorage("photeryn.planes") private var planes = 9
    @AppStorage("photeryn.keepAnchor") private var keep = true
    @AppStorage("photeryn.grid") private var grid = false
    @AppStorage("photeryn.level") private var level = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing:12) {
                        Image("BrandMark").resizable().scaledToFit().frame(width:38,height:38)
                        VStack(alignment:.leading,spacing:4) {
                            Text("KROMA").font(.headline.monospaced()).tracking(2.5)
                            Text("Version " + CaptureEntry.buildLabel).font(.footnote.monospaced())
                                .foregroundStyle(.secondary).textSelection(.enabled)
                            if let step = CaptureCheckpoint.interruptedSetup ?? CaptureCheckpoint.previous {
                                Text("Last interrupted step\n" + step)
                                    .font(.footnote).foregroundStyle(Color.signal).textSelection(.enabled)
                            }
                        }
                    }.padding(.vertical,4)
                }
                Section("System Health") {
                    LabeledContent("Camera", value: camera.ready ? "Running" : (camera.recoveryPreview ? "Recovery" : "Stopped"))
                    LabeledContent("Active lens", value: camera.activeLensName)
                    LabeledContent("Resolution policy", value: camera.resolution)
                    LabeledContent("Last delivered", value: camera.lastDimensions.isEmpty ? "—" : camera.lastDimensions)
                        .monospacedDigit()
                    if !camera.lastDuration.isEmpty {
                        LabeledContent("Last capture", value: camera.lastDuration).monospacedDigit()
                    }
                    LabeledContent("Available RAM", value: "\(camera.availableMemoryMiB) MiB").monospacedDigit()
                    LabeledContent("Thermal state", value: camera.thermalLabel)
                    LabeledContent("Export engine", value: camera.outputFormatLabel)
                    NavigationLink("Capture log") {
                        ScrollView {
                            Text(captureLog.isEmpty ? (CaptureCheckpoint.interruptedSetup ?? "No events recorded yet.") : captureLog)
                                .font(.caption.monospaced()).textSelection(.enabled).padding()
                        }.navigationTitle("Capture log").toolbar {
                            ShareLink(item: camera.diagnosticsReport()) { Image(systemName:"square.and.arrow.up") }
                        }
                    }
                    ShareLink(item: camera.diagnosticsReport()) {
                        Label("Export Diagnostics", systemImage: "square.and.arrow.up")
                    }
                }
                Section {
                    if !camera.video && !camera.sizes.isEmpty { PhotoSizes(camera:camera) }
                    Toggle("Detail processing · single shots",isOn:$singleDetail)
                    Toggle("Develop stacks",isOn:$detail)
                    Toggle("Lossless 16-bit PNG export",isOn:$losslessPNG)
                    if detail || singleDetail {
                        Picker("Colour",selection:$look) {
                            ForEach(RenderLook.allCases,id:\.rawValue) { Text($0.rawValue).tag($0.rawValue) }
                        }
                    }
                } header: { Text("Image quality") } footer: {
                    Text("Single shots save the untouched original first. Developed copies default to 10-bit Display P3 HEIF for fast, reliable Photos saving. Turn on Lossless 16-bit PNG for archival exports. 24 MP uses deferred processing in Photos.")
                }
                Section {
                    Toggle("Keep full frame",isOn:$fullFrame)
                    Toggle("Wider Auto focus sweep",isOn:$wideSweep)
                    Text("Studio exposures")
                    Picker("Studio exposures",selection:$studioCount) {
                        ForEach([4,8,12],id:\.self) { Text("\($0)").tag($0) }
                    }.pickerStyle(.segmented)
                    Toggle("Metal fusion · Disk-streamed",isOn:$metal)
                } header: { Label("Studio & Macro Stack",systemImage:"square.stack.3d.up") } footer: {
                    Text("Wider sweep extends 5 and 7 frame Auto stacks. Keep full frame restores edges from the first photo. Studio takes 4, 8 or 12 exposures, reduced to 3 in Low Power Mode or serious heat. Metal streams one band at a time and falls back to CPU if unavailable.")
                }
                Section {
                    Toggle("Handheld Macro",isOn:$handheld)
                    Picker("Marked focus range",selection:$planes) {
                        ForEach([5,9,15],id:\.self) { count in Text("\(count) planes").tag(count) }
                    }
                } header: { Text("Macro Focus Stack") } footer: {
                    Text("Handheld Macro requests Balanced capture for a faster stack. Leave it off for Quality. Auto selects the range and frame count. To set the range, tap a detail, wait for focus and choose Mark A. Repeat at a second depth for Mark B.")
                }
                Section {
                    Toggle("Save first JPEG too",isOn:$keep)
                    Toggle("Gallery history",isOn:$history)
                    LabeledContent("Auto-save",value:"Photos")
                } header: { Text("Files") } footer: {
                    Text("Stacks save the first exposure in its own Photos transaction before importing the composite so the original is protected. Gallery keeps local previews until removed.")
                }
                Section {
                    Toggle("Crop preview to fill screen",isOn:$fillFinder)
                    Toggle("Grid",isOn:$grid)
                    Toggle("Horizon level",isOn:$level)
                } header: { Text("Viewfinder") } footer: {
                    Text("The complete sensor frame is visible by default with hairline edge markers. Cropping fills the display without changing the saved image.")
                }
                Section {
                    if let url = URL(string:UIApplication.openSettingsURLString) {
                        Link("Camera and Photos permissions",destination:url)
                    }
                }
            }.navigationTitle("Settings")
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}

struct Lab:View {
    @Environment(\.dismiss) var dismiss
    @State private var picks:[PhotosPickerItem] = []
    @State private var columns = 2
    @State private var stack = true
    @State private var busy = false
    @State private var status = ""
    @State private var result:URL?
    @State private var preview:UIImage?
    func clear() {
        if let result { try? FileManager.default.removeItem(at:result) }
        result = nil; preview = nil; status = ""
    }
    var body:some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Mode",selection:$stack) {
                        Text("Mosaic").tag(false); Text("Focus Stack").tag(true)
                    }.pickerStyle(.segmented)
                    if !stack { Stepper(columns == 1 ? "1 column" : "\(columns) columns",value:$columns,in:1...max(2,picks.count)) }
                    Text(stack ? "Keep the camera fixed. Choose shots of the same scene with focus moving from near to far." : "Overlap each shot by 25-40%. Select left to right, starting each new row at the left. For a vertical strip use one column.")
                        .font(.callout).foregroundStyle(.secondary)
                    PhotosPicker(selection:$picks,maxSelectionCount:nil,selectionBehavior:.ordered,matching:.images,preferredItemEncoding:.current) {
                        Label(picks.isEmpty ? "Choose frames" : "\(picks.count) frames selected",systemImage:"photo.on.rectangle")
                    }
                    Button("Merge frames") { process() }
                        .disabled(picks.count < 2 || (!stack && picks.count % columns != 0))
                } footer: { Text("Use matching dimensions and complete rows. Large merges need free storage and can take several minutes.") }
                .disabled(busy)
                if busy { ProgressView(status) }
                else if !status.isEmpty { Text(status) }
                if let result,let preview {
                    Section("Output · Display P3 PNG") {
                        Image(uiImage:preview).resizable().scaledToFit()
                        Text(result.lastPathComponent).font(.caption.monospaced())
                        ShareLink(item:result) { Label("Export PNG",systemImage:"square.and.arrow.up") }
                    }
                }
            }
            .navigationTitle("Merge Lab")
            .navigationBarTitleDisplayMode(.inline)
            .tint(.signal)
            .toolbar { Button("Done"){ dismiss() }.disabled(busy) }
            .interactiveDismissDisabled(busy)
            .onChange(of:picks) { _,items in columns = min(columns,max(2,items.count)); clear() }
            .onChange(of:columns) { _,_ in clear() }
            .onChange(of:stack) { _,_ in clear() }
        }
        .toolbar(busy ? .hidden : .visible,for:.tabBar)
    }
    @MainActor func process() {
        clear(); busy = true
        Task {
            var urls:[URL] = []
            defer { busy = false; for url in urls { try? FileManager.default.removeItem(at:url) } }
            do {
                for item in picks {
                    status = "Loading \(urls.count+1) of \(picks.count)."
                    guard let data = try await item.loadTransferable(type:Data.self) else { throw Problem("Cannot load frame.") }
                    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                    urls.append(url)
                    try await Task.detached { try data.write(to:url) }.value
                }
                status = "Aligning and blending."
                let files = urls, count = stack ? 0 : columns
                let url = try await Task.detached(priority:.userInitiated) { try Merge().run(files,columns:count) }.value
                let cg = try await Task.detached(priority:.userInitiated) {
                    guard let src = CGImageSourceCreateWithURL(url as CFURL,nil),
                          let image = CGImageSourceCreateThumbnailAtIndex(src,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:1400] as CFDictionary) else { throw Problem("Cannot read output.") }
                    return image
                }.value
                preview = UIImage(cgImage:cg); result = url; status = "Export before closing this sheet."
            } catch { status = error.localizedDescription }
        }
    }
}
