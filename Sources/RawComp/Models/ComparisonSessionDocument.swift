import Foundation

struct PaneSessionState: Codable, Sendable {
    var slot: Int
    var filePath: String
    var viewport: ViewportState?
}

struct ComparisonSessionDocument: Codable, Sendable {
    static let currentVersion = 1

    var version: Int = currentVersion
    var layout: ComparisonLayout = .two
    var linkMode: LinkMode = .synced
    var adjustments: ComparisonAdjustmentValues = ComparisonAdjustmentValues()
    var inspector: InspectorPresentationState?
    var opticsByFilePath: [String: OpticsAdjustments] = [:]
    var panes: [PaneSessionState] = []

    /// Applies forward migrations for older session documents.
    /// Extend this switch when the version number increases.
    static func migrate(_ document: ComparisonSessionDocument) -> ComparisonSessionDocument {
        var migrated = document

        switch document.version {
        case currentVersion:
            break
        default:
            // Unknown future version: return as-is and let missing fields use defaults.
            break
        }

        migrated.layout = ComparisonLayout.restoredLayout(migrated.layout, paneStates: migrated.panes)
        return migrated
    }
}

extension ComparisonSessionDocument {
    /// Fields missing from older or hand-edited files fall back to their defaults.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            version: try container.decodeIfPresent(Int.self, forKey: .version) ?? Self.currentVersion,
            layout: try container.decodeIfPresent(ComparisonLayout.self, forKey: .layout) ?? .two,
            linkMode: try container.decodeIfPresent(LinkMode.self, forKey: .linkMode) ?? .synced,
            adjustments: try container.decodeIfPresent(ComparisonAdjustmentValues.self, forKey: .adjustments)
                ?? ComparisonAdjustmentValues(),
            inspector: try container.decodeIfPresent(InspectorPresentationState.self, forKey: .inspector),
            opticsByFilePath: try container.decodeIfPresent([String: OpticsAdjustments].self, forKey: .opticsByFilePath)
                ?? [:],
            panes: try container.decode([PaneSessionState].self, forKey: .panes)
        )
    }
}
