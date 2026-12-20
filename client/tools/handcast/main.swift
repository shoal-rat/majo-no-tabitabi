// Local child of the Mac game. The pipe carries gestures, guide coordinates
// and an optional small preview. Closing stdin ends capture.
import AVFoundation
import Foundation
import Vision
import CoreImage

enum Pose: UInt8 {
    case absent, palm, fist, split, uncertain, preparing, denied, unavailable
    case upright = 9, pointing
}

// Header: pose, signed roll biased by 90, normalized face box, little-endian JPEG length.
// Index packets include a tip. Bit 7 on a point adds three bytes for the
// eye midpoint and separation in the same mirrored units as the guide.
struct EyePair {
    let x, y, span: CGFloat

    init?(_ a: CGPoint, _ b: CGPoint, width: CGFloat, height: CGFloat) {
        let side = min(width * 0.48, height * 0.90)
        let dx = abs(a.x - b.x)
        guard side > 0, dx > 0, abs(a.y - b.y) < dx * 0.32 else { return nil }
        x = 0.5 + (width - a.x - b.x) * 0.5 / side
        y = 0.5 + (height - a.y - b.y) * 0.5 / side
        span = dx / side
        guard (0.08...0.44).contains(span), (0...1).contains(x), (0...1).contains(y) else { return nil }
    }
}

func send(_ pose: Pose, roll: Int = 0, face: CGRect = .zero, pixels: Data = Data(),
          tip: CGPoint = .zero, eyes: EyePair? = nil) {
    func unit(_ value: CGFloat) -> UInt8 { UInt8(clamping: Int((value * 255).rounded())) }
    let count = pixels.count < 65536 ? pixels.count : 0
    var packet = Data([pose.rawValue, UInt8(clamping: roll + 90), unit(face.midX), unit(1 - face.midY),
                       unit(face.width), unit(face.height), UInt8(count & 255), UInt8(count >> 8)])
    if pose == .upright || pose == .pointing { packet.append(contentsOf: [unit(tip.x), unit(tip.y)]) }
    if pose == .pointing, let pair = eyes {
        packet[0] |= 0x80
        packet.append(contentsOf: [unit(pair.x), unit(pair.y), unit(pair.span)])
    }
    if count > 0 { packet.append(pixels) }
    FileHandle.standardOutput.write(packet)
}

func guidePoint(_ p: CGPoint, _ width: CGFloat, _ height: CGFloat) -> CGPoint {
    let side = min(width * 0.48, height * 0.90)
    return CGPoint(x: 1 - (p.x - width * 0.02) / side, y: 0.5 + (height * 0.53 - p.y) / side)
}

func roll(_ wrist: CGPoint, _ a: CGPoint, _ b: CGPoint) -> Int {
    let x = wrist.x - (a.x + b.x) * 0.5
    let y = (a.y + b.y) * 0.5 - wrist.y
    return Int((atan2(x, max(1, y)) * 180 / .pi).rounded())
}

func distance(_ p: CGPoint, _ q: CGPoint) -> CGFloat { hypot(p.x - q.x, p.y - q.y) }

// Aspect-correct pixel distances. The wrist to middle knuckle is the unit of length.
// Ignore the thumb. Opposing the fingers changes its orientation considerably.
func classify(_ wrist: CGPoint, _ knuckles: [CGPoint], _ joints: [CGPoint], _ tips: [CGPoint]) -> Pose {
    let scale = distance(wrist, knuckles[1])
    guard scale > 22, knuckles[1].y - wrist.y > 0.4 * scale else { return .uncertain }
    var straight = 0, bent = 0
    for i in 0..<4 {
        let reach = (distance(wrist, tips[i]) - distance(wrist, joints[i])) / scale
        if reach > 0.18 && distance(knuckles[i], tips[i]) > 0.48 * scale {
            straight |= 1 << i
        } else if reach < 0.04 && distance(knuckles[i], tips[i]) < 0.6 * scale {
            bent |= 1 << i
        }
    }
    if straight == 15 { return .palm }
    // Require a visible index beyond the closed knuckles. An end-on finger hidden
    // inside the fist silhouette cannot safely supply a pointing direction.
    if bent & 14 == 14 {
        let root = knuckles[0], tip = tips[0]
        let rise = tip.y - root.y, run = abs(tip.x - root.x)
        if rise > scale * 0.65 && run < rise * 0.55 && straight & 1 == 1 { return .upright }
        let visible = distance(tip, root) > scale * 0.34 && rise > -scale * 0.12
        if visible && (straight & 1 == 1 || (rise > scale * 0.22 && tip.y >= joints[0].y - scale * 0.12)) {
            return .pointing
        }
    }
    if bent == 15 { return .fist }
    if straight == 3 && bent == 12 && distance(tips[0], tips[1]) > 0.46 * scale { return .split }
    return .uncertain
}

// The matte stays in sensor coordinates. Keep the original bounds so hand
// joints and eye centres still map into the same mirrored aiming guide.
func isolate(_ image: CIImage, with mask: CIImage) -> CIImage {
    let area = image.extent
    let scale = CGAffineTransform(scaleX: area.width / mask.extent.width, y: area.height / mask.extent.height)
    // Keep a narrow margin around the low-resolution contour for thin fingers.
    let coverage = mask.transformed(by: scale).clampedToExtent()
        .applyingFilter("CIMorphologyMaximum", parameters: [kCIInputRadiusKey: min(area.width, area.height) * 0.015])
        .cropped(to: area)
    // A flat field at the frame's mean colour removes all room detail
    // without introducing a hard-coded grey that can hide a hand.
    let neutral = image.applyingFilter("CIAreaAverage",
        parameters: [kCIInputExtentKey: CIVector(cgRect: area)]).clampedToExtent().cropped(to: area)
    return image.applyingFilter("CIBlendWithMask", parameters: [
        kCIInputBackgroundImageKey: neutral, kCIInputMaskImageKey: coverage
    ]).cropped(to: area)
}

final class Foreground {
    // Older supported systems have hand tracking but no person request.
    private let segmentation: VNImageBasedRequest? = {
        guard #available(macOS 12.0, *) else { return nil }
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .fast
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        return request
    }()

    func extract(_ image: CIImage) throws -> CIImage? {
        guard let segmentation else { return image }
        try VNImageRequestHandler(ciImage: image, orientation: .up).perform([segmentation])
        guard let matte = segmentation.results?.first as? VNPixelBufferObservation else { return nil }
        return isolate(image, with: CIImage(cvPixelBuffer: matte.pixelBuffer))
    }
}

final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    let queue = DispatchQueue(label: "journey.hands")
    let request = VNDetectHumanHandPoseRequest()
    private let person = Foreground()
    private let faces = VNDetectFaceRectanglesRequest()
    private let landmarks = VNDetectFaceLandmarksRequest()
    private lazy var renderer = CIContext(options: [.cacheIntermediates: false])
    private var face = CGRect.zero
    private var lastFace: Double = -1
    private var lastMirror: Double = -1
    var mirror = false
    var retouch = false
    var last: Double = 0

    // Use this same frame only when pointing. No pupil tracking or face
    // template is needed and the small preview may be switched off.
    func eyePair(_ src: CIImage) -> EyePair? {
        let scale = min(320 / src.extent.width, 240 / src.extent.height)
        let small = src.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        do {
            try VNImageRequestHandler(ciImage: small, orientation: .up).perform([landmarks])
        } catch { return nil }
        guard let list = landmarks.results, list.count == 1, let f = list.first, f.confidence > 0.65 else { return nil }
        func center(_ region: VNFaceLandmarkRegion2D?) -> CGPoint? {
            guard let r = region, r.pointCount > 0 else { return nil }
            let points = r.normalizedPoints
            let x = points.reduce(CGFloat.zero) { $0 + $1.x } / CGFloat(points.count)
            let y = points.reduce(CGFloat.zero) { $0 + $1.y } / CGFloat(points.count)
            return CGPoint(x: (f.boundingBox.minX + x * f.boundingBox.width) * small.extent.width,
                           y: (f.boundingBox.minY + y * f.boundingBox.height) * small.extent.height)
        }
        guard let left = center(f.landmarks?.leftEye), let right = center(f.landmarks?.rightEye) else { return nil }
        return EyePair(left, right, width: small.extent.width, height: small.extent.height)
    }

    func preview(_ image: CVPixelBuffer, _ now: Double) -> Data {
        guard mirror, now - lastMirror > 0.075 else { return Data() }
        lastMirror = now
        let src = CIImage(cvPixelBuffer: image)
        let scale = min(240 / src.extent.width, 180 / src.extent.height)
        let small = src.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        if retouch && now - lastFace > 0.32 {
            lastFace = now
            try? VNImageRequestHandler(ciImage: small, orientation: .up).perform([faces])
            face = faces.results?.max(by: { $0.boundingBox.width < $1.boundingBox.width })?.boundingBox ?? .zero
        }
        let quality = CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String)
        return renderer.jpegRepresentation(of: small, colorSpace: CGColorSpaceCreateDeviceRGB(),
                                            options: [quality: 0.73]) ?? Data()
    }

    func start() {
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else { send(.unavailable); return }
        if session.canSetSessionPreset(.vga640x480) { session.sessionPreset = .vga640x480 }
        session.addInput(input)
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(output) else { send(.unavailable); return }
        session.addOutput(output)
        if let connection = output.connection(with: .video), connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = false
        }
        request.maximumHandCount = 1
        // Front-facing sensor coordinates: the user's right is the left of the raw image.
        request.regionOfInterest = CGRect(x: 0, y: 0.06, width: 0.59, height: 0.94)
        session.startRunning()
        if !session.isRunning { send(.unavailable) }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - last >= 0.055, let image = CMSampleBufferGetImageBuffer(buffer) else { return }
        last = now
        let frame = preview(image, now)
        func report(_ pose: Pose, _ degrees: Int = 0) { send(pose, roll: degrees, face: face, pixels: frame) }
        do {
            guard let foreground = try person.extract(CIImage(cvPixelBuffer: image)) else {
                report(.uncertain)
                return
            }
            try VNImageRequestHandler(ciImage: foreground, orientation: .up).perform([request])
            guard let hand = request.results?.first else { report(.absent); return }
            let points = try hand.recognizedPoints(.all)
            let width = CGFloat(CVPixelBufferGetWidth(image)), height = CGFloat(CVPixelBufferGetHeight(image))
            func point(_ name: VNHumanHandPoseObservation.JointName) -> CGPoint? {
                guard let p = points[name], p.confidence >= 0.38 else { return nil }
                return CGPoint(x: p.x * width, y: p.y * height)
            }
            guard let wrist = point(.wrist), wrist.x < width * 0.57 else { report(.absent); return }
            let knuckles = [.indexMCP, .middleMCP, .ringMCP, .littleMCP].compactMap(point)
            let joints = [.indexPIP, .middlePIP, .ringPIP, .littlePIP].compactMap(point)
            let tips = [.indexTip, .middleTip, .ringTip, .littleTip].compactMap(point)
            guard knuckles.count == 4, joints.count == 4, tips.count == 4 else { report(.uncertain); return }
            let pose = classify(wrist, knuckles, joints, tips)
            send(pose, roll: roll(wrist, knuckles[1], knuckles[2]), face: face, pixels: frame,
                 tip: guidePoint(tips[0], width, height), eyes: pose == .pointing ? eyePair(foreground) : nil)
        } catch { report(.uncertain) }
    }
}

// Exercise the same classifier and pipe protocol without opening a capture device.
if CommandLine.arguments.dropFirst() == ["--self-test"] {
    let wrist = CGPoint(x: 70, y: 10)
    func row(_ y: CGFloat) -> [CGPoint] { [40, 60, 80, 100].map { CGPoint(x: CGFloat($0), y: y) } }
    let base = row(90), joints = row(120), tips = row(159), closed = row(82)
    precondition(roll(wrist, CGPoint(x: 38, y: 80), CGPoint(x: 46, y: 80)) > 15)
    precondition(roll(wrist, CGPoint(x: 94, y: 80), CGPoint(x: 106, y: 80)) < -15)
    send(classify(wrist, base, joints, tips))
    send(classify(wrist, base, joints, closed))
    send(classify(wrist, base, joints, [CGPoint(x: 20, y: 155), tips[1], closed[2], closed[3]]))
    send(classify(wrist, base, joints, [tips[0], closed[1], tips[2], closed[3]]))
    let centre = guidePoint(CGPoint(x: 166.4, y: 254.4), 640, 480)
    precondition(abs(centre.x - 0.5) < 0.001 && abs(centre.y - 0.5) < 0.001)
    let up = [tips[0], closed[1], closed[2], closed[3]]
    let forward = [CGPoint(x: 58, y: 121), closed[1], closed[2], closed[3]]
    send(classify(wrist, base, joints, up), tip: centre)
    send(classify(wrist, base, joints, forward), tip: CGPoint(x: 0.75, y: 0.25))
    let pair = EyePair(CGPoint(x: 86, y: 102), CGPoint(x: 120, y: 102), width: 240, height: 180)
    precondition(pair != nil && pair!.x > 0.5 && pair!.y < 0.5)
    precondition(EyePair(.zero, CGPoint(x: 1, y: 22), width: 240, height: 180) == nil)
    // The matte is prepared before the hand and face requests. A blank
    // side should hide the foreground while a solid side keeps the source.
    let bounds = CGRect(x: 0, y: 0, width: 64, height: 32)
    let blue = CIImage(color: CIColor(red: 0, green: 0, blue: 1)).cropped(to: bounds)
    let baseImage = CIImage(color: CIColor(red: 1, green: 0, blue: 0))
        .cropped(to: CGRect(x: 0, y: 0, width: 32, height: 32)).composited(over: blue)
    let matte = CIImage(color: .white).cropped(to: CGRect(x: 0, y: 0, width: 8, height: 8))
        .composited(over: CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: 16, height: 8)))
    let cut = isolate(baseImage, with: matte)
    precondition(cut.extent == bounds)
    var rgba = [UInt8](repeating: 0, count: 64 * 32 * 4)
    CIContext().render(cut, toBitmap: &rgba, rowBytes: 64 * 4, bounds: bounds,
                       format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
    precondition(rgba[16] > 240 && rgba[17] < 5 && rgba[240] > 70 && rgba[242] > 70 && rgba[241] < 5)
    send(.pointing, tip: centre, eyes: pair)
    exit(0)
}

guard CommandLine.arguments.dropFirst() == ["--camera"], isatty(STDIN_FILENO) == 0 else { exit(0) }
let mode = getchar()
guard (1...3).contains(mode) else { exit(0) }
DispatchQueue.global().async {
    _ = getchar()  // A stop byte or a closed parent pipe revokes the whole capture process.
    exit(0)
}
let camera = Camera()
camera.mirror = mode >= 2
camera.retouch = mode == 3
AVCaptureDevice.requestAccess(for: .video) { granted in
    if granted { camera.start() }
    else { send(.denied) }
}
dispatchMain()
