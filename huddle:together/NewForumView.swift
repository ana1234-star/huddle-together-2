import PhotosUI
import SwiftUI

/// Publishes a forum immediately. No moderator has to approve it.
struct NewForumView: View {
    @Environment(CampusStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var summary = ""
    @State private var category = CampusInterests.all[0]
    @State private var imageData: Data?
    @State private var photoItem: PhotosPickerItem?
    @State private var formError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("New forum")
                    .font(CampusTheme.screenTitle)
                    .foregroundStyle(CampusTheme.ink)
                Text("It goes live on Discover as soon as you create it.")
                    .foregroundStyle(CampusTheme.secondary)
                TextField("", text: $name, prompt: Text("Forum name").foregroundStyle(CampusTheme.secondary)).beigeField()
                TextField("", text: $summary, prompt: Text("Description").foregroundStyle(CampusTheme.secondary), axis: .vertical)
                    .lineLimit(2...4)
                    .beigeField()
                Text("Category")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(CampusTheme.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 110))], spacing: 8) {
                    ForEach(CampusInterests.all, id: \.self) { item in
                        Button { category = item } label: {
                            Text(item)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(category == item ? Color.white : CampusTheme.ink)
                                .padding(.vertical, 8)
                                .frame(maxWidth: .infinity)
                                .background(category == item ? CampusTheme.orange : CampusTheme.input)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Text(imageData == nil ? "+ cover image (optional)" : "+ cover added")
                        .foregroundStyle(CampusTheme.secondary)
                        .beigeField()
                }
                .buttonStyle(.plain)
                if let imageData {
                    ForumArtwork(assetName: nil, imageData: imageData, height: 140)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                if let formError { Text(formError).foregroundStyle(CampusTheme.danger) }
                Button(action: create) {
                    Text("Create")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(CampusTheme.orange)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(20)
        }
        .background(CampusTheme.background)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                do {
                    if let picked = try await item.loadTransferable(type: PickedPhoto.self) {
                        imageData = picked.data
                    }
                } catch {
                    formError = error.localizedDescription
                }
            }
        }
    }

    private func create() {
        do {
            _ = try store.createForum(name: name, summary: summary, category: category, imageData: imageData)
            dismiss()
        } catch {
            formError = error.localizedDescription
        }
    }
}
