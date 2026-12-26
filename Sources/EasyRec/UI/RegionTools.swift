import SwiftUI

/// Embedded in the overlay so editing keeps the same window and picker grant.
struct RegionTools: View {
    enum Page { case size, saved }
    let page: Page
    let sizing: RegionSizing
    let selection: CGRect
    @ViewState var saved: SavedRegions?
    let apply: (CGRect?) -> Void
    @ViewState private var width = ""
    @ViewState private var height = ""
    @ViewState private var name = ""
    private enum Field { case width, height, name }
    @FocusState private var focus: Field?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                if page == .size {
                    Label(localized("输出尺寸", "Output Size"), systemImage: "viewfinder")
                } else {
                    Label(localized("常用选区", "Saved Regions"), systemImage: "bookmark")
                }
                Spacer()
                Button {
                    apply(nil)
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain).keyboardShortcut(.cancelAction)
                .accessibilityLabel(localized("关闭", "Close"))
            }.font(.headline)
            Divider()
            if page == .size { dimensions } else { favorites }
        }
        .font(.system(size: 12)).controlSize(.small)
        .padding(16).frame(width: 350, height: 238, alignment: .topLeading)
        .background(.white, in: RoundedRectangle(cornerRadius: 14))
        .environment(\.colorScheme, .light)
        .onAppear {
            let pixels = sizing.output(for: selection) ?? sizing.presets.first ?? sizing.maximum
            width = String(pixels.width)
            height = String(pixels.height)
            focus = page == .size ? .width : .name
        }
    }

    private var requested: CGRect? {
        guard let w = Int(width), let h = Int(height) else { return nil }
        return sizing.editedRegion(CaptureGeometry(width: w, height: h), around: selection)
    }

    private var dimensions: some View {
        Group {
            HStack {
                TextField(localized("宽度", "Width"), text: $width).focused($focus, equals: .width)
                    .onSubmit { focus = .height }
                Text("×")
                TextField(localized("高度", "Height"), text: $height).focused($focus, equals: .height)
                    .onSubmit(applySize)
                Text("px").foregroundStyle(.secondary)
                Button(localized("应用", "Apply"), action: applySize)
                    .buttonStyle(.borderedProminent).disabled(requested == nil)
            }
            .monospacedDigit().textFieldStyle(.roundedBorder)
            Text(
                localized(
                    "请输入偶数，最小边长 \(sizing.minimum) px，最大 \(sizing.maximum.dimensions) px",
                    "Even pixels · min \(sizing.minimum) per side · max \(sizing.maximum.dimensions)"
                )
            )
            .font(.caption).foregroundStyle(requested == nil ? Color.orange : .secondary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 8) {
                ForEach(sizing.presets, id: \.dimensions) { preset in
                    Button {
                        if let rect = sizing.region(preset, around: selection) { apply(rect) }
                    } label: {
                        Text(preset.dimensions).monospacedDigit().frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private func applySize() {
        if let requested { apply(requested == selection ? nil : requested) }
    }

    private var title: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var favorites: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField(localized("选区名称", "Region name"), text: $name)
                    .focused($focus, equals: .name)
                    .textFieldStyle(.roundedBorder).onSubmit(save)
                Button(localized("保存当前选区", "Save Region"), action: save)
                    .buttonStyle(.borderedProminent)
                    .disabled(title.isEmpty || saved?.contains(title) == true)
            }.disabled(selection.isEmpty)
            if saved?.contains(title) == true {
                Text(localized("此名称已使用", "This name is already in use."))
                    .font(.caption).foregroundStyle(.orange)
            } else if selection.isEmpty {
                Text(localized("拖动框选后即可保存", "Draw a region to save it."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            if saved?.items.isEmpty == true {
                Spacer()
                Text(localized("此显示器还没有常用选区", "No saved regions on this display."))
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(saved?.items ?? []) { item in
                            let fits = sizing.bounds.contains(item.rect)
                            HStack {
                                Button {
                                    apply(item.rect)
                                } label: {
                                    HStack {
                                        Text(item.name).lineLimit(1).truncationMode(.middle)
                                        Spacer()
                                        if fits, let pixels = sizing.output(for: item.rect) {
                                            Text(pixels.dimensions).monospacedDigit()
                                        } else {
                                            Text(localized("超出屏幕", "Out of bounds"))
                                        }
                                    }.contentShape(Rectangle())
                                }.buttonStyle(.plain).disabled(!fits)
                                Button {
                                    self.saved?.remove(item)
                                } label: {
                                    Image(systemName: "trash")
                                }.buttonStyle(.borderless)
                                    .help(localized("移除选区", "Remove region"))
                            }
                        }
                    }.padding(2)
                }
            }
        }
    }

    private func save() {
        guard !selection.isEmpty, !title.isEmpty, saved?.contains(title) == false else { return }
        saved?.save(selection, as: title)
        name = ""
    }
}
