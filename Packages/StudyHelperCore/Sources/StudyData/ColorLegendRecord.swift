import Foundation
import StudyCore
import SwiftData

// Color legend of a subject (Phase 3c-1). Kept in its own entity keyed by the subject's id instead of a new property
// on `Subject`, so that no V1 model changes and V2 -> V3 stays a lightweight stage that only adds this entity.
// The legend itself is a `ColorLegend` stored as a versioned JSON blob (see JSONBlob).

public enum SchemaV3: VersionedSchema {
    public static var versionIdentifier: Schema.Version { Schema.Version(3, 0, 0) }

    public static var models: [any PersistentModel.Type] {
        SchemaV2.models + [SubjectColorLegend.self]
    }

    @Model
    public final class SubjectColorLegend {
        /// `Subject.id` of the subject this legend belongs to (no relationship: Subject stays unchanged).
        @Attribute(.unique) public var subjectID: UUID
        /// `ColorLegend` as a JSONBlob.
        public var legendData: Data

        public init(subjectID: UUID, legendData: Data) {
            self.subjectID = subjectID
            self.legendData = legendData
        }
    }
}

public typealias SubjectColorLegend = SchemaV3.SubjectColorLegend
