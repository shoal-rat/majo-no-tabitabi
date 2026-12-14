// Camera-only child of the Mac game. Frames and joints never cross the process boundary.
// stdout carries one byte per fresh observation, stdin EOF ends the session even during consent.
import AVFoundation
import Foundation
import Vision

enum Pose: UInt8 {
    case absent, palm, fist, split, uncertain, preparing, denied, unavailable
}

func send(_ pose: Pose) {
    var byte = pose.rawValue
    _ = Darwin.write(STDOUT_FILENO, &byte, 1)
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
    if bent == 15 { return .fist }
    if straight == 3 && bent == 12 && distance(tips[0], tips[1]) > 0.46 * scale { return .split }
    return .uncertain
}

final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    let queue = DispatchQueue(label: "journey.hands")
    let request = VNDetectHumanHandPoseRequest()
    var last: Double = 0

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
        do {
            try VNImageRequestHandler(cvPixelBuffer: image, orientation: .up).perform([request])
            guard let hand = request.results?.first else { send(.absent); return }
            let points = try hand.recognizedPoints(.all)
            let width = CGFloat(CVPixelBufferGetWidth(image)), height = CGFloat(CVPixelBufferGetHeight(image))
            func point(_ name: VNHumanHandPoseObservation.JointName) -> CGPoint? {
                guard let p = points[name], p.confidence >= 0.38 else { return nil }
                return CGPoint(x: p.x * width, y: p.y * height)
            }
            guard let wrist = point(.wrist), wrist.x < width * 0.57 else { send(.absent); return }
            let knuckles = [.indexMCP, .middleMCP, .ringMCP, .littleMCP].compactMap(point)
            let joints = [.indexPIP, .middlePIP, .ringPIP, .littlePIP].compactMap(point)
            let tips = [.indexTip, .middleTip, .ringTip, .littleTip].compactMap(point)
            guard knuckles.count == 4, joints.count == 4, tips.count == 4 else { send(.uncertain); return }
            send(classify(wrist, knuckles, joints, tips))
        } catch { send(.uncertain) }
    }
}

// Exercise the same classifier and pipe protocol without opening a capture device.
if CommandLine.arguments.dropFirst() == ["--self-test"] {
    let wrist = CGPoint(x: 70, y: 10)
    func row(_ y: CGFloat) -> [CGPoint] { [40, 60, 80, 100].map { CGPoint(x: CGFloat($0), y: y) } }
    let base = row(90), joints = row(120), tips = row(159), closed = row(82)
    send(classify(wrist, base, joints, tips))
    send(classify(wrist, base, joints, closed))
    send(classify(wrist, base, joints, [CGPoint(x: 20, y: 155), tips[1], closed[2], closed[3]]))
    send(classify(wrist, base, joints, [tips[0], closed[1], closed[2], closed[3]]))
    exit(0)
}

guard CommandLine.arguments.dropFirst() == ["--camera"], isatty(STDIN_FILENO) == 0,
      getchar() == 1 else { exit(0) }
DispatchQueue.global().async {
    _ = getchar()  // A stop byte or a closed parent pipe revokes the whole capture process.
    exit(0)
}
let camera = Camera()
AVCaptureDevice.requestAccess(for: .video) { granted in
    if granted { camera.start() }
    else { send(.denied) }
}
dispatchMain()
