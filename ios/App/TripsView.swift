import SwiftUI
import TransitCore

/// First runnable screen: proves TransitCore works end to end inside a real
/// app before Places, saved trips, or widgets exist. Enter a Bus Time key
/// and a stop code (the same 6-digit code from the bus stop sign) and see
/// real arrivals with catchability labels.
///
/// Known placeholders to replace as the app grows (see docs/PLAN.md):
/// - API key in `@AppStorage` → move to Secrets.xcconfig / Keychain.
/// - `assumedWalkETA` → real MapKit walking ETA from CoreLocation.
struct TripsView: View {
    @AppStorage("busTimeAPIKey") private var apiKey: String = ""
    @State private var stopCode: String = ""
    @State private var routeFilter: String = ""
    @State private var arrivals: [LabeledArrival] = []
    @State private var errorMessage: String?
    @State private var isLoading = false

    private let catchability = CatchabilityEngine()
    private let assumedWalkETA: TimeInterval = 5 * 60

    var body: some View {
        NavigationStack {
            Form {
                Section("Bus Time") {
                    SecureField("API key", text: $apiKey)
                    TextField("Stop code (e.g. 308214)", text: $stopCode)
                        .keyboardType(.numberPad)
                    TextField("Route filter (optional, e.g. B63)", text: $routeFilter)
                        .autocorrectionDisabled()
                }

                Section {
                    Button(isLoading ? "Checking…" : "Check arrivals") {
                        Task { await checkArrivals() }
                    }
                    .disabled(apiKey.isEmpty || stopCode.isEmpty || isLoading)
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage).foregroundStyle(.red)
                    }
                }

                if !arrivals.isEmpty {
                    Section("Next arrivals") {
                        ForEach(Array(arrivals.enumerated()), id: \.offset) { _, labeled in
                            arrivalRow(labeled)
                        }
                    }
                }
            }
            .navigationTitle("MTA Transit")
        }
    }

    private func arrivalRow(_ labeled: LabeledArrival) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(labeled.arrival.route).font(.headline)
                if let destination = labeled.arrival.destination {
                    Text(destination).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing) {
                Text(labeled.arrival.expected, style: .time)
                Text(catchabilityText(labeled.label))
                    .font(.caption)
                    .foregroundStyle(catchabilityColor(labeled.label))
            }
        }
    }

    private func checkArrivals() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        let client = BusTimeClient(apiKey: apiKey, transport: URLSessionTransport())
        do {
            let results = try await client.arrivals(
                stopCode: stopCode,
                route: routeFilter.isEmpty ? nil : routeFilter)
            arrivals = catchability.label(results, walkETA: assumedWalkETA, now: Date())
        } catch {
            arrivals = []
            errorMessage = "Couldn't fetch arrivals: \(error.localizedDescription)"
        }
    }

    private func catchabilityText(_ label: Catchability) -> String {
        switch label {
        case .makeable: "You can make this one"
        case .tight: "Tight — leave now"
        case .missed: "You'll miss this one"
        }
    }

    private func catchabilityColor(_ label: Catchability) -> Color {
        switch label {
        case .makeable: .green
        case .tight: .orange
        case .missed: .red
        }
    }
}

#Preview {
    TripsView()
}
