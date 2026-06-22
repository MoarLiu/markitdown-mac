import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var store = ConversionStore()
    @StateObject private var llmVisionSettings = LLMVisionSettingsStore()
    @State private var isDropTargeted = false
    @State private var isShowingLLMSettings = false
    @State private var pendingOCRRetryID: DocumentItem.ID?

    var body: some View {
        VStack(spacing: 0) {
            toolbar
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

            Divider()

            VStack(spacing: 12) {
                dropZone

                Table(store.items, selection: $store.selectedItemID) {
                    TableColumn("文件") { item in
                        HStack(spacing: 8) {
                            Image(systemName: "doc.text")
                                .foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.displayName)
                                    .lineLimit(1)
                                Text(item.folderPath)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }

                    TableColumn("大小") { item in
                        Text(ByteCountFormat.string(from: item.byteCount))
                            .foregroundStyle(.secondary)
                    }
                    .width(min: 80, ideal: 90)

                    TableColumn("状态") { item in
                        statusCell(for: item)
                    }
                    .width(min: 210, ideal: 230)

                    TableColumn("输出") { item in
                        outputFolderButton(for: item)
                    }
                }
                .overlay {
                    if store.items.isEmpty {
                        emptyTablePlaceholder
                    }
                }

                selectedItemFooter
            }
            .padding(16)
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted, perform: handleDrop)
        .sheet(isPresented: $isShowingLLMSettings) {
            LLMVisionSettingsView(store: llmVisionSettings) {
                if let pendingOCRRetryID {
                    retryWithLLMVisionOCR(itemID: pendingOCRRetryID)
                    self.pendingOCRRetryID = nil
                }
            }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            Button {
                chooseFiles()
            } label: {
                Label("添加文件", systemImage: "plus")
            }
            .keyboardShortcut("o", modifiers: [.command])

            Button {
                chooseDirectory()
            } label: {
                Label("添加目录", systemImage: "folder.badge.plus")
            }
            .keyboardShortcut("o", modifiers: [.command, .shift])

            Divider()
                .frame(height: 22)

            Picker("输出", selection: $store.outputMode) {
                ForEach(OutputMode.allCases) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 180)

            Button {
                chooseOutputDirectory()
            } label: {
                Label(
                    store.outputDirectory?.lastPathComponent ?? "选择输出目录",
                    systemImage: "folder"
                )
            }
            .disabled(store.outputMode != .selectedFolder)

            Toggle("覆盖已有", isOn: $store.overwriteExisting)
                .toggleStyle(.checkbox)

            Spacer()

            Text("\(store.completedCount)/\(store.items.count)")
                .foregroundStyle(.secondary)
                .monospacedDigit()

            Button {
                store.clear()
            } label: {
                Label("清空", systemImage: "trash")
            }
            .disabled(store.items.isEmpty || store.isConverting)

            Button {
                store.convertAll()
            } label: {
                Label(store.isConverting ? "转换中" : "转换全部", systemImage: "arrow.right.doc.on.clipboard")
            }
            .buttonStyle(.borderedProminent)
            .disabled(!canConvert)
            .keyboardShortcut(.return, modifiers: [.command])
        }
    }

    private var dropZone: some View {
        RoundedRectangle(cornerRadius: 8)
            .strokeBorder(
                isDropTargeted ? Color.accentColor : Color.secondary.opacity(0.35),
                style: StrokeStyle(lineWidth: 1, dash: [6, 4])
            )
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isDropTargeted ? Color.accentColor.opacity(0.08) : Color.clear)
            )
            .frame(height: 74)
            .overlay {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.down.doc")
                        .font(.title3)
                        .foregroundStyle(isDropTargeted ? Color.accentColor : Color.secondary)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("拖入文件或文件夹")
                            .font(.headline)
                        Text("目录会递归加入全部普通文件，转换结果默认写到源文件旁")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 18)
            }
    }

    @ViewBuilder
    private var selectedItemFooter: some View {
        if let item = store.selectedItem {
            HStack(spacing: 8) {
                Image(systemName: item.status.systemImage)
                    .foregroundStyle(color(for: item.status))
                Text(item.displayName)
                    .lineLimit(1)
                if let warning = item.warningMessage {
                    Button {
                        isShowingLLMSettings = true
                    } label: {
                        Text(warning)
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(.orange)
                    .help("配置 LLM Vision OCR")
                }
                Spacer()
                footerAction(for: item)
            }
            .font(.footnote)
            .padding(.horizontal, 4)
        }
    }

    private func statusCell(for item: DocumentItem) -> some View {
        HStack(spacing: 8) {
            Label(item.status.label, systemImage: item.status.systemImage)
                .foregroundStyle(color(for: item.status))

            if item.status == .needsOCR {
                Button {
                    retryWithLLMVisionOCR(itemID: item.id)
                } label: {
                    Label("使用 LLM Vision 重试", systemImage: "eye")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(store.isConverting)
                .help("使用 LLM Vision OCR 重新转换该文件")
            }
        }
    }

    private var emptyTablePlaceholder: some View {
        VStack(spacing: 10) {
            Image(systemName: "tray.and.arrow.down")
                .font(.system(size: 30))
                .foregroundStyle(.secondary)
            Text("还没有文件")
                .font(.headline)
            Text("拖入文件或选择目录后会显示在这里")
                .foregroundStyle(.secondary)
        }
    }

    private var canConvert: Bool {
        !store.items.isEmpty
            && !store.isConverting
            && (store.outputMode == .nextToSource || store.outputDirectory != nil)
    }

    private func color(for status: ConversionStatus) -> Color {
        switch status {
        case .pending:
            return .secondary
        case .converting:
            return .accentColor
        case .done:
            return .green
        case .needsOCR:
            return .orange
        case .failed:
            return .red
        }
    }

    @ViewBuilder
    private func outputFolderButton(for item: DocumentItem) -> some View {
        if let outputURL = item.outputURL {
            Button {
                revealInFinder(outputURL)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "folder")
                        .foregroundStyle(.secondary)
                    Text(outputURL.path)
                        .lineLimit(1)
                }
            }
            .buttonStyle(.plain)
            .help("在 Finder 中显示转换后的文件")
        } else {
            Text("-")
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func footerAction(for item: DocumentItem) -> some View {
        if let outputURL = item.outputURL, item.status.isConverted {
            Button {
                NSWorkspace.shared.open(outputURL)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "doc.text")
                    Text(outputURL.path)
                        .lineLimit(1)
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("打开转换后的 Markdown 文档")
        } else if let errorMessage = item.errorMessage {
            Text(errorMessage)
                .foregroundColor(.red)
                .lineLimit(1)
        } else {
            Text(item.url.path)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    private func retryWithLLMVisionOCR(itemID: DocumentItem.ID) {
        guard llmVisionSettings.settings.isConfigured else {
            pendingOCRRetryID = itemID
            isShowingLLMSettings = true
            return
        }

        store.retryWithLLMVisionOCR(itemID: itemID, settings: llmVisionSettings.settings)
    }

    private func chooseFiles() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.prompt = "添加"

        if panel.runModal() == .OK {
            store.addURLs(panel.urls)
        }
    }

    private func chooseDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "添加目录"

        if panel.runModal() == .OK, let directory = panel.urls.first {
            store.addDirectory(directory)
        }
    }

    private func chooseOutputDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "选择"

        if panel.runModal() == .OK, let directory = panel.urls.first {
            store.outputDirectory = directory
            store.outputMode = .selectedFolder
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
                guard let data, let url = URL(dataRepresentation: data, relativeTo: nil) else {
                    return
                }

                Task { @MainActor in
                    store.addURLs([url])
                }
            }
        }
        return true
    }
}
