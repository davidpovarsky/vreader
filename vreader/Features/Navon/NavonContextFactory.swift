import AI_Hanlin

enum NavonContextFactory {
    @MainActor
    static func make(
        appID: String,
        accountID: String,
        libraryID: String
    ) throws -> HanlinApplicationContext {
        let tools = try NavonReaderTools.preparation(appID: appID)
        let configuration = HanlinApplicationConfiguration(
            appIdentifier: appID,
            accountIdentifier: accountID,
            workspaceIdentifier: libraryID,
            externalAIRole: .client,
            hostServices: { session, services in
                try await NavonOwner.shared.install(
                    session: session, original: services, declarations: tools.declarations
                )
            },
            toolPreparation: tools
        )
        return try HanlinApplicationContext(configuration: configuration)
    }
}
