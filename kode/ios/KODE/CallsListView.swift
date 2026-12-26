import SwiftUI

struct CallsListView: View {
    @EnvironmentObject var model: AppModel
    @State private var filter = 0

    var filtered: [CallRecord] {
        filter == 0 ? model.calls : model.calls.filter(\.missed)
    }

    var body: some View {
        NavigationStack {
            VStack {
                Picker("Filtre", selection: $filter) {
                    Text(model.t("calls.all")).tag(0)
                    Text(model.t("calls.missed")).tag(1)
                }
                .pickerStyle(.segmented)
                .padding()

                List {
                    ForEach(filtered) { call in
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(call.contactName).foregroundStyle(model.palette.text)
                                HStack(spacing: 6) {
                                    Image(systemName: "lock.fill")
                                    if call.relayed { Text("TURN") }
                                    Text(call.missed ? "Cevapsız" : (call.outgoing ? "Giden" : "Gelen"))
                                }
                                .font(.caption)
                                .foregroundStyle(model.palette.secondary)
                            }
                            Spacer()
                            Button(model.t("calls.call")) {
                                if let contact = model.contacts.first(where: { $0.id == call.contactID }) {
                                    model.startCall(with: contact)
                                }
                            }
                        }
                        .listRowBackground(model.palette.surface)
                        .swipeActions {
                            Button("Sil", role: .destructive) { model.deleteCall(call) }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .background(model.palette.background)
            .navigationTitle(model.t("tab.calls"))
            .kodeHeaderChrome()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(model.t("calls.clear")) { model.clearCalls() }
                }
            }
        }
    }
}

struct VoiceCallView: View {
    @EnvironmentObject var model: AppModel
    let call: CallRecord

    var body: some View {
        let contact = model.contacts.first(where: { $0.id == call.contactID })
        let sas = SASEmoji.pair(from: contact.map { model.safetyNumber(for: $0) } ?? "A1B2")
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 36))
                .foregroundStyle(model.palette.accent)
            Text(call.contactName).font(.largeTitle.weight(.semibold))
            Text(model.callPhase == "ringing" ? model.t("call.ringing") : model.t("call.encrypted"))
                .foregroundStyle(model.palette.secondary)
            HStack {
                ForEach(sas, id: \.self) { item in
                    Text(item)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(model.palette.elevated)
                        .clipShape(Capsule())
                }
            }
            if call.relayed {
                Text("TURN rölesi açık")
                    .font(.caption)
                    .padding(8)
                    .background(model.palette.accent.opacity(0.2))
                    .clipShape(Capsule())
            }
            Spacer()
            HStack(spacing: 22) {
                toggle("Sessiz", model.callMuted, "mic.slash") { model.setCallMuted(!model.callMuted) }
                toggle("Hoparlör", model.callSpeaker, "speaker.wave.2") { model.setCallSpeaker(!model.callSpeaker) }
                toggle("Bluetooth", model.callBluetooth, "wave.3.right") { model.setCallBluetooth(!model.callBluetooth) }
            }
            Button(model.t("call.hangup")) { model.endCall() }
                .buttonStyle(KODEPrimaryButton())
                .padding(.horizontal, 40)
                .padding(.bottom, 32)
        }
        .foregroundStyle(model.palette.text)
        .background(model.palette.background.ignoresSafeArea())
    }

    private func toggle(_ title: String, _ on: Bool, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack {
                Image(systemName: icon)
                    .padding(16)
                    .background(on ? model.palette.accent.opacity(0.3) : model.palette.elevated)
                    .clipShape(Circle())
                Text(title).font(.caption2)
            }
        }
    }
}
