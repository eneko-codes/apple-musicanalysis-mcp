import Testing

@testable import MusicAnalysisMCPCore

@Suite("Catalogue")
struct CatalogueTests {

    @Test func onlyExportAndTheChoiceOfFoldersAreNotReadOnly() {
        let changing = [ToolCatalog.exportName, "musicanalysis" + ChosenFolders.toolSuffix]
        for tool in ToolCatalog.all() {
            #expect((tool.annotations.readOnlyHint == true) == !changing.contains(tool.name))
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
}
