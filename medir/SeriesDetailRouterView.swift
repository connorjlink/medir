//
//  SeriesDetailRouterView.swift
//  medir
//
//  Created by Connor Link on 12/17/26.
//

import MessageUI
import SwiftUI
import SwiftData

struct SeriesDetailRouterView: View {
    let projectName: String
    @Bindable var series: MeasurementSeries

    var body: some View {
        switch series.kind {
        case .distance:
            DistanceSeriesDetailView(series: series)
        case .area:
            AreaSeriesDetailView(projectName: projectName, series: series)
        }
    }
}

struct DistanceSeriesDetailView: View {
    @Bindable var series: MeasurementSeries
    @Environment(\.modelContext) private var modelContext
    @Environment(PersistenceStatus.self) private var persistenceStatus
    @State private var distanceText: String = ""
    @AppStorage("measurementUnit") private var measurementUnit = MeasurementUnit.feet.rawValue

    private var selectedUnit: MeasurementUnit {
        MeasurementUnit.storedValue(measurementUnit)
    }

    var body: some View {
        MeasurementEntryWorkspaceView(
            series: series,
            onCancelInputs: {
                distanceText = ""
            },
            onContinueInput: {
                let trimmed = distanceText.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let value = Double(trimmed), value.isFinite, value > 0 else {
                    return false
                }
                let measurement = MeasurementEntry.distance(distance: EditableNumber(value: value))
                modelContext.insert(measurement)
                series.addMeasurement(measurement)
                persistenceStatus.save(modelContext)
                distanceText = ""
                return true
            },
            onOpenStatistics: {
                
            }
        ) {
            VStack(spacing: 8) {
                Text("Length")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                UnitAwareMeasurementField(
                    text: $distanceText,
                    unit: selectedUnit,
                    font: .title2.weight(.semibold)
                )
                .keyboardType(.decimalPad)
                .padding(.vertical, 24)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Color(.separator).opacity(0.45), lineWidth: 0.5)
                )
            }
        }
    }
}

struct AreaSeriesDetailView: View {
    let projectName: String
    @Bindable var series: MeasurementSeries
    @Environment(\.modelContext) private var modelContext
    @Environment(PersistenceStatus.self) private var persistenceStatus
    @State private var firstText: String = ""
    @State private var secondText: String = ""
    @State private var isStatisticsPresented: Bool = false
    @AppStorage("measurementUnit") private var measurementUnit = MeasurementUnit.feet.rawValue
    @AppStorage("squareUnitsPerRoll") private var squareUnitsPerRoll = 100.0

    private var selectedUnit: MeasurementUnit {
        MeasurementUnit.storedValue(measurementUnit)
    }

    private var a: Double {
        Double(firstText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? Double.infinity
    }
    
    private var b: Double {
        Double(secondText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? Double.infinity
    }
    
    private var areaString: String {
        if a.isFinite, b.isFinite, a > 0, b > 0 {
            return (a * b).formatted(.number.precision(.fractionLength(0...2)))
        }
        return "N/A"
    }
    
    private var previewAreaText: String {
        "Area this measurement: \(areaString) \(selectedUnit.areaLabel)"
    }

    var body: some View {
        MeasurementEntryWorkspaceView(
            series: series,
            onCancelInputs: {
                firstText = ""
                secondText = ""
            },
            onContinueInput: {
                let t1 = firstText.trimmingCharacters(in: .whitespacesAndNewlines)
                let t2 = secondText.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let v1 = Double(t1), let v2 = Double(t2),
                      v1.isFinite, v2.isFinite, v1 > 0, v2 > 0 else {
                    return false
                }
                let measurement = MeasurementEntry.area(
                    first: EditableNumber(value: v1),
                    second: EditableNumber(value: v2)
                )
                modelContext.insert(measurement)
                series.addMeasurement(measurement)
                persistenceStatus.save(modelContext)
                firstText = ""
                secondText = ""
                return true
            },
            onOpenStatistics: {
                isStatisticsPresented = true
            }
        ) {
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    areaInputBox(title: "Length", text: $firstText)
                    areaInputBox(title: "Width", text: $secondText)
                }

                Text(previewAreaText)
                    .font(.headline)
                    .foregroundStyle(.primary)
            }
        }
        .background(
            ModalDialogPresenter(isPresented: $isStatisticsPresented) {
                AreaStatisticsPopupView(
                    projectName: projectName,
                    series: series,
                    totalArea: series.totalValue,
                    areaPerRoll: squareUnitsPerRoll,
                    unit: selectedUnit,
                    onDismiss: {
                        isStatisticsPresented = false
                    }
                )
            }
            .frame(width: 0, height: 0)
        )
    }

    private func areaInputBox(title: String, text: Binding<String>) -> some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            UnitAwareMeasurementField(
                text: text,
                unit: selectedUnit,
                font: .title3.weight(.semibold)
            )
                .keyboardType(.decimalPad)
                .padding(.vertical, 26)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Color(.separator).opacity(0.45), lineWidth: 0.5)
                )
        }
    }
}

struct AreaStatisticsPopupView: View {
    @Environment(\.openURL) private var openURL

    let projectName: String
    let series: MeasurementSeries
    let totalArea: Double
    let areaPerRoll: Double
    let unit: MeasurementUnit
    let onDismiss: () -> Void

    @State private var isMessageComposerPresented: Bool = false
    @State private var isMessageUnavailableAlertPresented: Bool = false

    private var rolls: Int {
        guard totalArea.isFinite, totalArea > 0, areaPerRoll.isFinite, areaPerRoll > 0 else { return 0 }
        return Int(ceil(totalArea / areaPerRoll))
    }

    private var squares: Int {
        guard rolls > 0 else { return 0 }
        return Int(ceil(Double(rolls) / 3.0))
    }

    private var formattedTotalArea: String {
        totalArea.formatted(.number.precision(.fractionLength(0...2)))
    }

    private var shareMessageBody: String {
        """
        \(projectName): \(series.name)
        \(formattedTotalArea) \(unit.areaLabel)
        \(rolls) rolls
        \(squares) squares
        """
    }

    var body: some View {
        VStack(spacing: 20) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Area Statistics")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.primary)

                    Text("\(formattedTotalArea) \(unit.areaLabel)")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    shareViaMessages()
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.body.weight(.semibold))
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel("Share Area Statistics")

                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.body.weight(.semibold))
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel("Close Area Statistics")
            }

            HStack(spacing: 14) {
                statCard(title: "\(rolls) \(rolls == 1 ? "Roll" : "Rolls")")
                statCard(title: "\(squares) \(squares == 1 ? "Square" : "Squares")")
            }
        }
        .padding(20)
        .frame(maxWidth: 360)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color(.systemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color(.separator).opacity(0.45), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.22), radius: 24, y: 10)
        .sheet(isPresented: $isMessageComposerPresented) {
            MessageComposeView(body: shareMessageBody)
                .ignoresSafeArea()
        }
        .alert("Messages Unavailable", isPresented: $isMessageUnavailableAlertPresented) {
            Button("Copy Message") {
                UIPasteboard.general.string = shareMessageBody
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text("Messages is not configured on this device. You can copy the formatted summary instead:\n\n\(shareMessageBody)")
        }
    }

    private func shareViaMessages() {
        if MFMessageComposeViewController.canSendText() {
            isMessageComposerPresented = true
            return
        }

        if let smsURL = makeSMSURL(body: shareMessageBody), UIApplication.shared.canOpenURL(smsURL) {
            openURL(smsURL)
            return
        }

        isMessageUnavailableAlertPresented = true
    }

    private func makeSMSURL(body: String) -> URL? {
        var components = URLComponents()
        components.scheme = "sms"
        components.queryItems = [URLQueryItem(name: "body", value: body)]
        return components.url
    }

    private func statCard(title: String) -> some View {
        Text(title)
            .font(.headline)
            .foregroundStyle(.primary)
            .multilineTextAlignment(.center)
            .padding(.vertical, 26)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color(.separator).opacity(0.45), lineWidth: 0.5)
            )
    }
}

private struct UnitAwareMeasurementField: View {
    @Binding var text: String
    let unit: MeasurementUnit
    let font: Font

    var body: some View {
        TextField(unit.label, text: $text)
            .font(font)
            .foregroundStyle(.primary)
            .multilineTextAlignment(.center)
            .padding(.trailing, text.isEmpty ? 0 : 38)
            .overlay(alignment: .trailing) {
                if !text.isEmpty {
                    Text(unit.label)
                        .font(font)
                        .foregroundStyle(.secondary)
                        .padding(.trailing, 18)
                }
            }
    }
}

private struct ModalDialogPresenter<DialogContent: View>: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    @ViewBuilder let dialogContent: () -> DialogContent

    func makeCoordinator() -> Coordinator {
        Coordinator(isPresented: $isPresented)
    }

    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        controller.view.backgroundColor = .clear
        controller.view.isUserInteractionEnabled = false
        return controller
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        context.coordinator.isPresented = $isPresented

        if isPresented {
            if let existing = context.coordinator.hostedController {
                existing.rootView = makeRootView()
            } else if uiViewController.view.window != nil, uiViewController.presentedViewController == nil {
                let host = UIHostingController(rootView: makeRootView())
                host.view.backgroundColor = .clear
                host.modalPresentationStyle = .overFullScreen
                host.modalTransitionStyle = .crossDissolve
                context.coordinator.hostedController = host
                uiViewController.present(host, animated: true)
            }
        } else if let existing = context.coordinator.hostedController {
            context.coordinator.hostedController = nil
            existing.dismiss(animated: true)
        }
    }

    private func makeRootView() -> AnyView {
        AnyView(
            ZStack {
                Color.black.opacity(0.35)
                    .ignoresSafeArea()
                    .onTapGesture {
                        isPresented = false
                    }

                dialogContent()
                    .padding(.horizontal, 24)
            }
        )
    }

    final class Coordinator {
        var isPresented: Binding<Bool>
        weak var hostedController: UIHostingController<AnyView>?

        init(isPresented: Binding<Bool>) {
            self.isPresented = isPresented
        }
    }
}

private struct MessageComposeView: UIViewControllerRepresentable {
    let body: String
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator {
        Coordinator(dismiss: dismiss)
    }

    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let controller = MFMessageComposeViewController()
        controller.body = body
        controller.messageComposeDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: MFMessageComposeViewController, context: Context) {}

    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        let dismiss: DismissAction

        init(dismiss: DismissAction) {
            self.dismiss = dismiss
        }

        func messageComposeViewController(
            _ controller: MFMessageComposeViewController,
            didFinishWith result: MessageComposeResult
        ) {
            dismiss()
        }
    }
}
