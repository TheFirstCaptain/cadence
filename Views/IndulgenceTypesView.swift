import SwiftUI
import UIKit

struct IndulgenceTypesView: View {
  @Environment(\.dismiss) private var dismiss
  @State private var types: [IndulgenceCategorySnapshot]?
  @State private var selectedType: IndulgenceCategorySnapshot?
  @State private var name = ""
  @State private var message: String?
  @State private var isSaving = false
  @State private var confirmsArchive = false
  @FocusState private var nameIsFocused: Bool
  @AccessibilityFocusState(for: .voiceOver) private var nameHasVoiceOverFocus: Bool

  private let nameFieldID = "indulgence-type-name"

  let repository: any IndulgenceCategoryRepository
  let onChange: @MainActor () async -> Void

  var body: some View {
    NavigationStack {
      Group {
        if let types {
          ScrollViewReader { scroll in
            Form {
              Section(selectedType == nil ? "New Type" : "Rename Type") {
                TextField("Type name", text: $name)
                  .id(nameFieldID)
                  .accessibilityIdentifier(nameFieldID)
                  .focused($nameIsFocused)
                  .accessibilityFocused($nameHasVoiceOverFocus)
                  .onAppear {
                    if selectedType != nil { focusName() }
                  }
                Button(selectedType == nil ? "Add Type" : "Save Name") {
                  Task { await saveName() }
                }
                .disabled(!IndulgenceCategorySnapshot.hasVisibleName(name))
                if selectedType != nil {
                  Button("Cancel Editing") { resetEditor() }
                  Button("Archive Type", role: .destructive) { confirmsArchive = true }
                }
                if let message {
                  Text(message)
                    .foregroundStyle(.secondary)
                    .accessibilityAddTraits(.updatesFrequently)
                }
              }
              if !types.isEmpty {
                Section("Your Types") {
                  ForEach(types) { type in
                    Button {
                      selectedType = type
                      name = type.name
                      message = nil
                      scroll.scrollTo(nameFieldID, anchor: .top)
                      focusName()
                    } label: {
                      Label(type.name, systemImage: type.symbolName)
                    }
                    .accessibilityHint("Edit this type")
                  }
                }
              }
            }
            .disabled(isSaving)
          }
        } else if let message {
          ContentUnavailableView {
            Label("Types couldn’t be loaded", systemImage: "arrow.clockwise.circle")
          } description: {
            Text(message)
          } actions: {
            Button("Try Again") { Task { await load() } }
          }
        } else {
          ProgressView("Loading Types")
        }
      }
      .navigationTitle("iIndulged Types")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }
            .disabled(isSaving)
        }
      }
      .task { await load() }
      .onChange(of: message) { _, message in
        guard let message else { return }
        UIAccessibility.post(notification: .announcement, argument: message)
      }
      .confirmationDialog(
        "Archive \(selectedType?.name ?? "this type")?",
        isPresented: $confirmsArchive,
        titleVisibility: .visible
      ) {
        Button("Archive", role: .destructive) {
          Task { await archiveSelectedType() }
        }
      } message: {
        Text("Its entries stay in History. You can still correct today’s count in My Day.")
      }
    }
    .interactiveDismissDisabled(isSaving)
  }

  private func load() async {
    message = nil
    do {
      types = try await repository.customIndulgenceTypes()
    } catch {
      message = "Please try again when you’re ready."
    }
  }

  private func saveName() async {
    guard !isSaving, var updated = types else { return }
    isSaving = true
    message = nil
    defer { isSaving = false }
    do {
      if let selectedType {
        let renamed = try await repository.renameIndulgenceType(id: selectedType.id, name: name)
        updated = updated.map { $0.id == renamed.id ? renamed : $0 }
      } else {
        updated.append(try await repository.createIndulgenceType(name: name))
      }
      types = updated
      resetEditor()
      await onChange()
    } catch RepositoryError.duplicateCategoryName {
      message = "That name is already used by a built-in, custom, or archived type."
    } catch RepositoryError.categoryNameTooLong {
      message = "Use \(IndulgenceCategorySnapshot.maximumNameLength) characters or fewer."
    } catch {
      message = "Couldn’t save this type. Please try again."
    }
  }

  private func archiveSelectedType() async {
    guard !isSaving, let selectedType else { return }
    isSaving = true
    message = nil
    defer { isSaving = false }
    do {
      try await repository.archiveIndulgenceType(id: selectedType.id)
      types?.removeAll { $0.id == selectedType.id }
      resetEditor()
      await onChange()
    } catch {
      message = "Couldn’t archive this type. Please try again."
    }
  }

  private func focusName() {
    nameIsFocused = true
    nameHasVoiceOverFocus = true
  }

  private func resetEditor() {
    nameIsFocused = false
    selectedType = nil
    name = ""
    message = nil
  }
}
