import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// What a card holds. Videos and 3D models are shown by a still picture of them.
public enum Media: String, Sendable {
    case picture, video, model

    public static let pictureTypes: Set<String> = ["png", "jpg", "jpeg", "webp"]
    public static let videoTypes: Set<String> = ["mp4", "mov", "m4v"]
    /// In the order one is preferred when a round holds the same model in several formats.
    public static let modelTypes = ["glb", "gltf", "blend", "fbx", "obj"]

    public init?(fileExtension: String) {
        let ext = fileExtension.lowercased()
        if Self.videoTypes.contains(ext) { self = .video }
        else if Self.modelTypes.contains(ext) { self = .model }
        else if Self.pictureTypes.contains(ext) { self = .picture }
        else { return nil }
    }

    public static func of(_ record: Record) -> Media {
        record["files"]?.arrayValue?.first?.objectValue?["media"]?.stringValue.flatMap(Media.init(rawValue:)) ?? .picture
    }

    public static func seconds(of record: Record) -> Int? {
        record["files"]?.arrayValue?.first?.objectValue?["seconds"]?.intValue
    }
}

/// The installed Blender, used to draw stills of 3D models. Models are only read.
public struct Blender: Sendable {
    public var tool: URL
    public init(tool: URL) { self.tool = tool }

    public static func installed() -> Blender? {
        let paths = [ProcessInfo.processInfo.environment["CANVAS_BLENDER"],
                     "/Applications/Blender.app/Contents/MacOS/Blender",
                     NSHomeDirectory() + "/Applications/Blender.app/Contents/MacOS/Blender"]
        return paths.compactMap { $0 }.first { FileManager.default.isExecutableFile(atPath: $0) }
            .map { Blender(tool: URL(fileURLWithPath: $0)) }
    }

    /// Blender is heavy: one at a time.
    private static let turn = NSLock()

    /// Writes a still of a model (`.png`, see-through background) or a 3D view of it (`.usdz`).
    public func export(_ model: URL, to out: URL, timeout: TimeInterval = 180) throws {
        Self.turn.lock(); defer { Self.turn.unlock() }
        let fm = FileManager.default
        let script = fm.temporaryDirectory.appendingPathComponent("canvas-model-\(UUID().uuidString).py")
        try Data(Self.script.utf8).write(to: script)
        defer { try? fm.removeItem(at: script) }
        try? fm.removeItem(at: out)
        let p = Process()
        p.executableURL = tool
        // Factory settings and no scripts from the file: opening a model must never run what's inside it.
        p.arguments = ["--background", "--factory-startup", "--disable-autoexec", "--python-exit-code", "1",
                       "--python", script.path, "--", model.path, out.path]
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        p.qualityOfService = .utility
        let done = DispatchSemaphore(value: 0)
        p.terminationHandler = { _ in done.signal() }
        try p.run()
        if done.wait(timeout: .now() + timeout) == .timedOut {
            p.terminate(); done.wait()
            throw CoreError.invalid("\(model.lastPathComponent): Blender took too long")
        }
        guard p.terminationStatus == 0, fm.fileExists(atPath: out.path) else {
            throw CoreError.invalid("\(model.lastPathComponent) couldn't be drawn by Blender")
        }
    }

    static let script = #"""
    import bpy, sys, os, math, mathutils

    source, out = sys.argv[sys.argv.index("--") + 1:][:2]
    ext = source.rsplit(".", 1)[-1].lower()

    if ext == "blend":
        bpy.ops.wm.open_mainfile(filepath=source, load_ui=False, use_scripts=False)
    else:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        if ext in ("glb", "gltf"):
            bpy.ops.import_scene.gltf(filepath=source)
        elif ext == "fbx":
            bpy.ops.import_scene.fbx(filepath=source)
        elif ext == "obj":
            bpy.ops.wm.obj_import(filepath=source)

    scene = bpy.context.scene
    if out.endswith(".usdz"):
        bpy.ops.wm.usd_export(filepath=out)
        sys.exit(0)

    # A texture that didn't travel with the file would draw bright pink; show the plain material instead.
    for material in bpy.data.materials:
        if not material.node_tree:
            continue
        for node in [n for n in material.node_tree.nodes if n.type == "TEX_IMAGE"]:
            image = node.image
            if image is None or (image.source == "FILE" and not image.packed_file
                                 and not os.path.isfile(bpy.path.abspath(image.filepath))):
                material.node_tree.nodes.remove(node)

    meshes = [o for o in scene.objects if o.type == "MESH" and not o.hide_render and o.visible_get()]
    if not meshes:
        sys.exit("no visible mesh")
    depsgraph = bpy.context.evaluated_depsgraph_get()
    points = []
    for o in meshes:
        e = o.evaluated_get(depsgraph)
        points += [e.matrix_world @ mathutils.Vector(c) for c in e.bound_box]
    low = mathutils.Vector([min(p[i] for p in points) for i in range(3)])
    high = mathutils.Vector([max(p[i] for p in points) for i in range(3)])
    centre = (low + high) / 2

    for o in [o for o in scene.objects if o.type in ("CAMERA", "LIGHT")]:
        bpy.data.objects.remove(o)

    # A three-quarter view from the front, a little from above.
    around, up = math.radians(32), math.radians(16)
    toward = mathutils.Vector((math.sin(around) * math.cos(up), -math.cos(around) * math.cos(up), math.sin(up)))
    camera = bpy.data.objects.new("canvas-camera", bpy.data.cameras.new("canvas-camera"))
    camera.data.type = "ORTHO"
    scene.collection.objects.link(camera)
    scene.camera = camera
    turn = toward.to_track_quat("Z", "Y")
    camera.rotation_euler = turn.to_euler()
    radius = max((p - centre).length for p in points) or 1
    camera.location = centre + toward * radius * 4
    camera.data.clip_start, camera.data.clip_end = radius * 0.01, radius * 20

    width, height = 960, 600
    flat = [turn.inverted() @ (p - centre) for p in points]
    wide = 2 * max(abs(p.x) for p in flat)
    tall = 2 * max(abs(p.y) for p in flat)
    camera.data.ortho_scale = 1.12 * max(wide, tall * width / height) or 1

    def sun(name, strength, x, z):
        light = bpy.data.objects.new(name, bpy.data.lights.new(name, "SUN"))
        light.data.energy = strength
        light.rotation_euler = (math.radians(x), 0, math.radians(z))
        scene.collection.objects.link(light)

    sun("key", 2.6, 50, 20)
    sun("fill", 1.0, 65, -70)
    sun("back", 1.4, 55, 160)
    world = bpy.data.worlds.new("canvas-world")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.23, 0.23, 0.24, 1)
    scene.world = world

    scene.render.engine = "BLENDER_EEVEE"
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x, scene.render.resolution_y = width, height
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = out
    bpy.ops.render.render(write_still=True)
    """#
}

/// The saved preview of a card: a small JPEG, plus the size of what it shows.
struct Still {
    var data: Data
    var width: Int, height: Int
    var seconds: Int?

    static func of(_ file: URL, blender: Blender?, maxSide: Int = 640) throws -> Still {
        switch Media(fileExtension: file.pathExtension) ?? .picture {
        case .picture:
            guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
                  let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int,
                  let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: maxSide,
                    kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary)
            else { throw CoreError.invalid("\(file.lastPathComponent) isn't a picture this Mac can read") }
            return Still(data: try jpeg(image), width: w, height: h)
        case .video:
            return try frame(of: file, maxSide: maxSide)
        case .model:
            guard let blender else { throw CoreError.invalid("\(file.lastPathComponent): Blender isn't installed, so there's no still of it") }
            let out = FileManager.default.temporaryDirectory.appendingPathComponent("canvas-still-\(UUID().uuidString).png")
            defer { try? FileManager.default.removeItem(at: out) }
            try blender.export(file, to: out)
            guard let source = CGImageSourceCreateWithURL(out as CFURL, nil), let drawn = CGImageSourceCreateImageAtIndex(source, 0, nil)
            else { throw CoreError.invalid("\(file.lastPathComponent) couldn't be drawn by Blender") }
            // The same dark backdrop for every model.
            let w = maxSide, h = maxSide * drawn.height / max(drawn.width, 1)
            guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            else { throw CoreError.corrupt("preview") }
            context.setFillColor(CGColor(srgbRed: 0.19, green: 0.19, blue: 0.2, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: w, height: h))
            context.interpolationQuality = .high
            context.draw(drawn, in: CGRect(x: 0, y: 0, width: w, height: h))
            guard let flat = context.makeImage() else { throw CoreError.corrupt("preview") }
            return Still(data: try jpeg(flat), width: drawn.width, height: drawn.height)
        }
    }

    private static func jpeg(_ image: CGImage) throws -> Data {
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { throw CoreError.corrupt("preview") }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw CoreError.corrupt("preview") }
        return out as Data
    }

    /// A frame from the middle of a video, and its length.
    private static func frame(of file: URL, maxSide: Int) throws -> Still {
        final class Box: @unchecked Sendable { var result: Result<(CGImage, Double), any Error>? }
        let box = Box(), done = DispatchSemaphore(value: 0)
        Task.detached {
            do {
                let asset = AVURLAsset(url: file)
                let length = try await asset.load(.duration).seconds
                let generator = AVAssetImageGenerator(asset: asset)
                generator.appliesPreferredTrackTransform = true
                let (image, _) = try await generator.image(at: CMTime(seconds: length / 2, preferredTimescale: 600))
                box.result = .success((image, length))
            } catch { box.result = .failure(error) }
            done.signal()
        }
        guard done.wait(timeout: .now() + 60) == .success, case .success(let (image, length)) = box.result else {
            throw CoreError.invalid("\(file.lastPathComponent) isn't a video this Mac can read")
        }
        let scale = min(1, Double(maxSide) / Double(max(image.width, image.height)))
        let w = Int(Double(image.width) * scale), h = Int(Double(image.height) * scale)
        guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw CoreError.corrupt("preview") }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let small = context.makeImage() else { throw CoreError.corrupt("preview") }
        return Still(data: try jpeg(small), width: image.width, height: image.height, seconds: Int(length.rounded()))
    }
}
