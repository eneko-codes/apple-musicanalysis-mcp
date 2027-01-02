import Testing

@testable import MusicAnalysisMCPCore

@Suite("Catalogue")
struct CatalogueTests {

    @Test func namesAreThePrefixedVerbs() {
        #expect(
            ToolCatalog.all().map(\.name)
                == ["musicanalysis_choose_folder", "musicanalysis_status", "musicanalysis_analyze", "musicanalysis_export"])
    }

    @Test func onlyExportAndTheChoiceOfFoldersAreNotReadOnly() {
        let changing = [ToolCatalog.exportName, "musicanalysis" + ChosenFolders.toolSuffix]
        for tool in ToolCatalog.all() {
            #expect((tool.annotations.readOnlyHint == true) == !changing.contains(tool.name))
        }
    }

    @Test func everySchemaForbidsUnlistedArguments() {
        for tool in ToolCatalog.all() {
            guard case .object(let schema) = tool.inputSchema else {
                Issue.record("\(tool.name) has no object schema")
                continue
            }
            #expect(schema["additionalProperties"] == .bool(false))
        }
    }

    @Test func analysisTypesAreRequiredAndNamedLikeApple() {
        for name in [ToolCatalog.analyzeName, ToolCatalog.exportName] {
            let tool = ToolCatalog.all().first { $0.name == name }
            guard case .object(let schema)? = tool?.inputSchema,
                case .array(let required)? = schema["required"]
            else {
                Issue.record("\(name) has no required list")
                continue
            }
            #expect(required.contains(.string("analysisTypes")))
        }
        #expect(
            ToolCatalog.analysisTypeNames
                == "rhythm, key, loudness, pace, structure, instrumentActivity")
    }

    @Test func schemaRangesComeFromTheConstants() throws {
        let properties = try #require(
            ToolCatalog.analyze.inputSchema.objectValue?["properties"]?.objectValue)
        let limit = try #require(properties["limit"]?.objectValue)
        #expect(limit["minimum"] == .int(ToolCatalog.limitRange.lowerBound))
        #expect(limit["maximum"] == .int(ToolCatalog.limitRange.upperBound))
        #expect(limit["default"] == .int(ToolCatalog.defaultLimit))
        let offset = try #require(properties["offset"]?.objectValue)
        #expect(offset["maximum"] == .int(ToolCatalog.offsetRange.upperBound))
    }
}
