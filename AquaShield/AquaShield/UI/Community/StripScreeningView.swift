//
//  StripScreeningView.swift
//  AquaShield
//
//  Feature 3: test-strip screening. Photo the strip beside its bottle's chart, tap a pad, tap the chart squares
//  for that row. Read on the phone; the photo is never uploaded or saved.
//

import PhotosUI
import SwiftUI
import UIKit

struct StripScreeningView: View {
    @Environment(AppSettings.self) private var settings
    @State private var photoItem: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var showCamera = false
    @State private var parameter: StripParameter = .nitrate
    @State private var step: Step = .pad
    @State private var pad: RGBColor?
    @State private var chart: [ChartSwatch] = []
    @State private var pendingColor: RGBColor?
    @State private var pendingValue = ""
    @State private var reading: StripReading?
    @State private var knownValue = ""

    enum Step { case pad, chart }

    private var validation: [StripValidationSample] {
        settings.scopedValue([StripValidationSample].self, StripValidation.storageKey) ?? []
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.l) {
                Label(StripValidation.screeningLabel, systemImage: "exclamationmark.triangle.fill")
                    .font(DS.Typography.subheadline.weight(.semibold))
                    .foregroundStyle(DS.Colors.textPrimary)
                    .padding(DS.Space.m)
                    .background(Color.statusWatch.opacity(0.15), in: RoundedRectangle(cornerRadius: DS.Corner.medium))
                    .accessibilityIdentifier("strip.screeningLabel")
                Text(StripValidation.statement(validation))
                    .font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                    .accessibilityIdentifier("strip.accuracy")

                photoPickers
                if let image {
                    Picker("What are you reading?", selection: $parameter) {
                        ForEach(StripParameter.allCases) { Text($0.name).tag($0) }
                    }
                    .onChange(of: parameter) { resetReading() }
                    Text(instruction).font(DS.Typography.subheadline.weight(.semibold))
                    TappableImage(image: image) { color in handleTap(color) }
                    swatchList
                    if let reading { result(reading) }
                }
                buyingGuide
            }
            .dsScreen()
            .frame(maxWidth: DS.Size.readableWidth)
            .frame(maxWidth: .infinity)
        }
        .background(DS.Colors.background)
        .navigationTitle("Test-strip screening")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: photoItem) { _, item in
            Task {
                if let data = try? await item?.loadTransferable(type: Data.self), let ui = UIImage(data: data) {
                    image = ui.normalizedForSampling()
                    resetReading()
                }
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { picked in image = picked?.normalizedForSampling(); resetReading() }
                .ignoresSafeArea()
        }
        .alert("Value printed under this square", isPresented: Binding(get: { pendingColor != nil }, set: { if !$0 { pendingColor = nil } })) {
            TextField(parameter.unit.isEmpty ? "e.g. 7.2" : "e.g. 10 \(parameter.unit)", text: $pendingValue)
                .keyboardType(.decimalPad)
            Button("Add") { addSwatch() }
            Button("Cancel", role: .cancel) { pendingColor = nil }
        }
    }

    private var photoPickers: some View {
        HStack {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button { showCamera = true } label: { Label("Take photo", systemImage: "camera.fill") }
                    .buttonStyle(DS.PrimaryButtonStyle())
            }
            PhotosPicker(selection: $photoItem, matching: .images) {
                Label("Choose photo", systemImage: "photo")
            }
            .buttonStyle(DS.SecondaryButtonStyle())
        }
    }

    private var instruction: String {
        switch step {
        case .pad: String(localized: "1. Tap the \(parameter.name.inSentence) pad on the strip.")
        case .chart: String(localized: "2. Tap each chart square in the \(parameter.name.inSentence) row, then enter its value. Two or more.")
        }
    }

    private var swatchList: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            if let pad {
                HStack { Swatch(color: pad); Text("Pad") }
            }
            ForEach(Array(chart.enumerated()), id: \.offset) { _, s in
                HStack { Swatch(color: s.color); Text(formatNumber(s.value)) }
            }
            HStack {
                if step == .chart && chart.count >= 2 {
                    Button("Read it") { if let pad { reading = StripReader.read(pad: pad, chart: chart, parameter: parameter) } }
                        .buttonStyle(DS.PrimaryButtonStyle())
                        .accessibilityIdentifier("strip.read")
                }
                if pad != nil { Button("Start over") { resetReading() } }
            }
        }
        .font(DS.Typography.footnote)
    }

    private func result(_ r: StripReading) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text("About \(formatNumber(r.estimate)) \(parameter.unit)")
                .font(DS.Typography.title.monospacedDigit())
                .accessibilityIdentifier("strip.result")
            Text("Closest chart square: \(formatNumber(r.nearestValue))").font(DS.Typography.footnote)
            if r.isUnclear {
                Text("The pad didn't closely match any square. Retake the photo in daylight, without shadows, right after dipping.")
                    .font(DS.Typography.footnote.weight(.semibold))
            }
            Text(StripValidation.screeningLabel).font(DS.Typography.footnote.weight(.semibold))
            if r.isHigh {
                NavigationLink { TestingNearMeView() } label: {
                    Label("This reads high. Get a lab test", systemImage: "flask.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(DS.PrimaryButtonStyle())
            }
            DisclosureGroup("I know the real value (for checking accuracy)") {
                HStack {
                    TextField("Known value", text: $knownValue).keyboardType(.decimalPad)
                    Button("Log") { logValidation(r) }.disabled(Double(knownValue) == nil)
                }
                Text("Use a sample with a known value, such as a lab-tested bottle or a standard solution.")
                    .font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
            }
            .font(DS.Typography.footnote)
        }
        .dsCard()
    }

    private var buyingGuide: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text("Buying strips").font(DS.Typography.headline)
            Text("Multi-parameter drinking water strips cost roughly $0.20–$0.50 each in bulk. Pick ones that list the things you want to screen (pH, hardness, chlorine, nitrate/nitrite, and lead if offered) and check the expiration date.")
            Text(StripValidation.cannotDetect).font(DS.Typography.subheadline.weight(.semibold))
            Text("Dip, wait the time on the bottle, then photograph within a minute in daylight, with the strip next to the chart.")
        }
        .font(DS.Typography.subheadline)
        .foregroundStyle(DS.Colors.textPrimary)
        .fixedSize(horizontal: false, vertical: true)
        .dsCard()
    }

    // MARK: Actions

    private func handleTap(_ color: RGBColor) {
        switch step {
        case .pad:
            pad = color
            step = .chart
        case .chart:
            pendingValue = ""
            pendingColor = color
        }
    }

    private func addSwatch() {
        guard let color = pendingColor,
              let value = Double(pendingValue.replacingOccurrences(of: ",", with: ".")) else { pendingColor = nil; return }
        chart.append(ChartSwatch(value: value, color: color))
        pendingColor = nil
        reading = nil
    }

    private func resetReading() {
        pad = nil
        chart = []
        reading = nil
        step = .pad
    }

    private func logValidation(_ r: StripReading) {
        guard let known = Double(knownValue) else { return }
        let sample = StripValidationSample(parameter: parameter, knownValue: known, readValue: r.estimate,
                                           withinOneStep: StripValidation.withinOneStep(known: known, read: r.estimate,
                                                                                        chartValues: chart.map(\.value)))
        settings.setScopedValue(validation + [sample], StripValidation.storageKey)
        knownValue = ""
    }
}

private struct Swatch: View {
    let color: RGBColor
    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(Color(red: color.r, green: color.g, blue: color.b))
            .frame(width: 28, height: 28)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(DS.Colors.textSecondary.opacity(0.4)))
            .accessibilityHidden(true)
    }
}

/// The photo; a tap samples the average color of a small patch under the finger.
private struct TappableImage: View {
    let image: UIImage
    let onColor: (RGBColor) -> Void

    var body: some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .overlay {
                GeometryReader { geo in
                    Color.clear.contentShape(Rectangle())
                        .onTapGesture { point in
                            let normalized = CGPoint(x: point.x / geo.size.width, y: point.y / geo.size.height)
                            if let color = image.averageColor(atNormalized: normalized) { onColor(color) }
                        }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: DS.Corner.medium))
            .accessibilityLabel("Photo of the test strip. Tap a pad or chart square.")
            .accessibilityAddTraits(.allowsDirectInteraction)
    }
}

extension UIImage {
    /// Upright, at most 1600 px on the long side, so taps map to pixels directly.
    func normalizedForSampling(maxSide: CGFloat = 1600) -> UIImage {
        let scale = min(1, maxSide / max(size.width, size.height))
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in draw(in: CGRect(origin: .zero, size: target)) }
    }

    /// Average sRGB color of a (2r+1)² patch around a normalized point.
    func averageColor(atNormalized p: CGPoint, radius: Int = 6) -> RGBColor? {
        guard let cg = cgImage else { return nil }
        let width = cg.width, height = cg.height
        let cx = Int(p.x * CGFloat(width)), cy = Int(p.y * CGFloat(height))
        let side = radius * 2 + 1
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let ctx = CGContext(data: &pixels, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // Draw the image shifted so the patch lands in the small context (CG's origin is bottom-left).
        ctx.draw(cg, in: CGRect(x: -(cx - radius), y: -(height - cy - radius - 1), width: width, height: height))
        var r = 0.0, g = 0.0, b = 0.0
        let count = Double(side * side)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            r += Double(pixels[i]); g += Double(pixels[i + 1]); b += Double(pixels[i + 2])
        }
        return RGBColor(r: r / count / 255, g: g / count / 255, b: b / count / 255)
    }
}

/// The system camera, for one photo.
struct CameraPicker: UIViewControllerRepresentable {
    let onPick: (UIImage?) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            parent.onPick(info[.originalImage] as? UIImage)
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onPick(nil)
            parent.dismiss()
        }
    }
}
