import SwiftUI

struct ServiceEditorView: View {
    @Bindable var model: ServiceEditorViewModel

    var body: some View {
        HStack(spacing: 24) {
            Form {
                TextField("Label", text: $model.label)
                    .disabled(!model.isLabelEditable)
                TextField("Executable Path", text: $model.program)
                TextField("Arguments", text: $model.arguments)
                Toggle("Run At Load", isOn: $model.runAtLoad)
                guided("KeepAlive", name: "Keep Alive") {
                    Toggle("Keep Alive", isOn: $model.keepAlive)
                }
                TextField("Standard Out", text: $model.standardOutPath)
                TextField("Standard Error", text: $model.standardErrorPath)
                guided("WorkingDirectory", name: "Working Directory") {
                    TextField("Working Directory", text: $model.workingDirectory)
                }

                Section("Environment Variables") {
                    guided("EnvironmentVariables", name: "Environment Variables") {
                        ForEach($model.environmentEntries) { $entry in
                            HStack {
                                TextField("Name", text: $entry.key)
                                TextField("Value", text: $entry.value)
                                Button {
                                    model.removeEnvironmentVariable(id: entry.id)
                                } label: {
                                    Image(systemName: "minus.circle")
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Remove \(entry.key.isEmpty ? "variable" : entry.key)")
                            }
                        }
                        Button("Add Variable") { model.addEnvironmentVariable() }
                    }
                }

                Section("Schedule") {
                    guided("StartInterval", name: "Start Interval") {
                        TextField("Start Interval (seconds)", text: $model.startInterval)
                    }
                    guided("StartCalendarInterval", name: "Calendar Schedule") {
                        Toggle("Calendar Schedule", isOn: $model.calendarEnabled)
                        if model.calendarEnabled {
                            TextField("Minute", text: $model.calendarMinute, prompt: Text("blank = any"))
                            TextField("Hour", text: $model.calendarHour, prompt: Text("blank = any"))
                            TextField("Weekday", text: $model.calendarWeekday, prompt: Text("blank = any"))
                            TextField("Day", text: $model.calendarDay, prompt: Text("blank = any"))
                            TextField("Month", text: $model.calendarMonth, prompt: Text("blank = any"))
                        }
                    }
                    if let scheduleWarning = model.scheduleWarning {
                        Text(scheduleWarning).foregroundStyle(.orange)
                    }
                }
            }

            VStack(alignment: .leading) {
                if model.plistURL != nil {
                    HStack {
                        Button("Reveal in Finder") { model.revealInFinder() }
                        Button("Open in Editor") { model.openInEditor() }
                        if let fileActionError = model.fileActionError {
                            Text(fileActionError).foregroundStyle(.red)
                        }
                    }
                }
                TextEditor(text: .constant(model.rawPreview))
                    .font(.system(.body, design: .monospaced))
            }
        }
        .overlay(alignment: .topLeading) {
            if let scopeWarning = model.scopeWarning {
                Text(scopeWarning).foregroundStyle(.orange)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if let validationMessage = model.validationMessage {
                Text(validationMessage).foregroundStyle(.red)
            }
        }
    }

    /// Shows the control, or a read-only note when the key holds a form the editor can't represent.
    @ViewBuilder
    private func guided(_ key: String, name: String, @ViewBuilder control: () -> some View) -> some View {
        if model.isAdvanced(key) {
            Text("\(name): advanced — edit the raw file").foregroundStyle(.secondary)
        } else {
            control()
        }
    }
}
