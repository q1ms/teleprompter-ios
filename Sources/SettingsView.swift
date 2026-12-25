import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @AppStorage(SettingsKeys.fontSize) private var fontSize = 34.0
    @AppStorage(SettingsKeys.scrollSpeed) private var speed = 70.0
    @AppStorage(SettingsKeys.mirrorScript) private var mirror = false
    @AppStorage(SettingsKeys.countdown) private var countdown = 3
    @AppStorage(SettingsKeys.autoStop) private var autoStop = true
    @AppStorage(SettingsKeys.showGrid) private var showGrid = false
    @AppStorage(SettingsKeys.frontCamera) private var frontCamera = true

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        Image(systemName: "crown.fill")
                            .foregroundColor(.orange)
                            .font(.system(size: 22))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Premium unlocked")
                                .font(.headline)
                            Text("Every premium feature is enabled in this build.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Text("ACTIVE")
                            .font(.caption2.bold())
                            .foregroundColor(.green)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.green.opacity(0.15))
                            .clipShape(Capsule())
                    }
                    .padding(.vertical, 4)
                }

                Section("Prompter text") {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Font size")
                            Spacer()
                            Text("\(Int(fontSize)) pt")
                                .foregroundColor(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: $fontSize, in: 18...72, step: 1)
                    }
                    Toggle("Mirror script", isOn: $mirror)
                }

                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Default scroll speed")
                            Spacer()
                            Text(String(format: "%.1fx", speed / 70.0))
                                .foregroundColor(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: $speed, in: 15...300, step: 5)
                    }
                    Picker("Countdown", selection: $countdown) {
                        Text("Off").tag(0)
                        Text("3s").tag(3)
                        Text("5s").tag(5)
                        Text("10s").tag(10)
                    }
                    .pickerStyle(.segmented)
                    Toggle("Auto-stop at end of script", isOn: $autoStop)
                } header: {
                    Text("Scrolling")
                } footer: {
                    Text("The + and − buttons on the prompter adjust speed while you record.")
                }

                Section("Camera") {
                    Toggle("Use front camera", isOn: $frontCamera)
                    Toggle("Show 3×3 grid", isOn: $showGrid)
                }

                Section("Premium features — all unlocked") {
                    ForEach(Premium.features) { feature in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: feature.icon)
                                .foregroundColor(.orange)
                                .frame(width: 26)
                                .font(.system(size: 16, weight: .semibold))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(feature.title)
                                    .font(.subheadline.weight(.semibold))
                                Text(feature.detail)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer(minLength: 4)
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                        }
                        .padding(.vertical, 2)
                    }
                }

                Section {
                    Button {
                        fontSize = 34
                        speed = 70
                        mirror = false
                        countdown = 3
                        autoStop = true
                        showGrid = false
                        frontCamera = true
                    } label: {
                        Text("Restore Defaults")
                    }
                } footer: {
                    Text("Teleprompter clone · build 1.0 · Everything premium unlocked")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }
}
