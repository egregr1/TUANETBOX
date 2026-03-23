import Foundation

struct ProfileEditorDraft: Equatable {
    enum Mode: Equatable {
        case create
        case edit(UUID)

        var title: String {
            switch self {
            case .create:
                return "Новый профиль"
            case .edit:
                return "Редактирование профиля"
            }
        }

        var actionTitle: String {
            switch self {
            case .create:
                return "Создать"
            case .edit:
                return "Сохранить"
            }
        }
    }

    var mode: Mode
    var name: String
    var url: String
    var validationMessage: String?

    static let empty = ProfileEditorDraft(mode: .create, name: "", url: "", validationMessage: nil)

    static func create(url: String = "") -> ProfileEditorDraft {
        ProfileEditorDraft(mode: .create, name: "", url: url, validationMessage: nil)
    }

    static func edit(profile: VLESSProfile) -> ProfileEditorDraft {
        ProfileEditorDraft(mode: .edit(profile.id), name: profile.name, url: profile.rawURL, validationMessage: nil)
    }
}
