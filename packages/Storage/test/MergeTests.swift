import Foundation
@testable import Storage
import Testing

private let t0 = Date(timeIntervalSinceReferenceDate: 1000)

private func makeStore() throws -> (RecipeStore, URL) {
    let folder = FileManager.default.temporaryDirectory.appending(path: "StorageTests-\(UUID().uuidString)")
    return (try RecipeStore(folder: folder), folder)
}

private func remote(_ id: RecipeID, _ text: String, at date: Date, deleted: Bool = false, revision: String = UUID().uuidString) -> RemoteRecipe {
    RemoteRecipe(id: id, text: text, changedAt: date, deleted: deleted, revision: revision, systemFields: Data("server".utf8))
}

@Test func keepsRecipesAcrossOpenings() throws {
    let (store, folder) = try makeStore()
    try store.save(id: "a", text: "{\"title\":\"A\"}", at: t0)
    try store.save(id: "b", text: "{\"title\":\"B\"}", at: t0 + 10)
    try store.delete("a", at: t0 + 20)
    let reopened = try RecipeStore(folder: folder)
    #expect(reopened.recipes().map(\.id) == ["b"])
    #expect(reopened.recipe("b")?.text == "{\"title\":\"B\"}")
    #expect(reopened.unsent().sorted() == ["a", "b"])
}

@Test func newestChangeFirst() throws {
    let (store, _) = try makeStore()
    try store.save(id: "a", text: "a", at: t0)
    try store.save(id: "b", text: "b", at: t0 + 10)
    try store.save(id: "a", text: "a2", at: t0 + 20)
    #expect(store.recipes().map(\.id) == ["a", "b"])
}

@Test func takesARecipeSeenOnTheServerFirst() throws {
    let (store, _) = try makeStore()
    let sendAgain = try store.merge(remote("a", "server", at: t0))
    #expect(!sendAgain)
    #expect(store.recipe("a")?.text == "server")
    #expect(store.unsent() == [])
}

@Test func theLaterImportWins() throws {
    let (store, _) = try makeStore()
    try store.save(id: "a", text: "here", at: t0 + 10)
    let keepHere = try store.merge(remote("a", "server", at: t0))
    #expect(keepHere)
    #expect(store.recipe("a")?.text == "here")
    #expect(store.unsent() == ["a"])

    try store.save(id: "b", text: "here", at: t0)
    let takeServer = try store.merge(remote("b", "server", at: t0 + 10))
    #expect(!takeServer)
    #expect(store.recipe("b")?.text == "server")
    #expect(store.unsent() == ["a"])
}

@Test func aTieGoesToTheServer() throws {
    let (store, _) = try makeStore()
    try store.save(id: "a", text: "here", at: t0)
    let sendAgain = try store.merge(remote("a", "server", at: t0))
    #expect(!sendAgain)
    #expect(store.recipe("a")?.text == "server")
}

@Test func aDeletionIsAChangeLikeAnImport() throws {
    let (store, _) = try makeStore()
    try store.save(id: "a", text: "here", at: t0)
    try store.delete("a", at: t0 + 10)
    let keepDeleted = try store.merge(remote("a", "server", at: t0 + 5))
    #expect(keepDeleted)
    #expect(store.recipe("a") == nil)

    try store.save(id: "b", text: "here", at: t0)
    try store.delete("b", at: t0 + 10)
    let revived = try store.merge(remote("b", "newer", at: t0 + 20))
    #expect(!revived)
    #expect(store.recipe("b")?.text == "newer")

    try store.save(id: "c", text: "here", at: t0 + 20)
    let keepImport = try store.merge(remote("c", "", at: t0 + 10, deleted: true))
    #expect(keepImport)
    #expect(store.recipe("c")?.text == "here")
}

@Test func anAcknowledgedSaveIsDone() throws {
    let (store, _) = try makeStore()
    try store.save(id: "a", text: "here", at: t0)
    let sent = try #require(store.stored("a"))
    let sendAgain = try store.markSaved(remote("a", sent.text, at: sent.changedAt.addingTimeInterval(0.0004), revision: sent.revision))
    #expect(!sendAgain)
    #expect(store.unsent() == [])
    #expect(store.stored("a")?.systemFields == Data("server".utf8))
}

@Test func aChangeMadeWhileSendingIsSentToo() throws {
    let (store, _) = try makeStore()
    try store.save(id: "a", text: "first", at: t0)
    let sent = try #require(store.stored("a"))
    try store.save(id: "a", text: "second", at: t0 + 1)
    let sendAgain = try store.markSaved(remote("a", sent.text, at: sent.changedAt, revision: sent.revision))
    #expect(sendAgain)
    #expect(store.recipe("a")?.text == "second")
    #expect(store.stored("a")?.systemFields == Data("server".utf8))
}

@Test func aRecipeGoneFromTheServer() throws {
    let (store, _) = try makeStore()
    _ = try store.merge(remote("a", "synced", at: t0))
    let resendSynced = try store.applyServerDeletion(of: "a")
    #expect(!resendSynced)
    #expect(store.stored("a") == nil)

    try store.save(id: "b", text: "here", at: t0)
    let resendUnsent = try store.applyServerDeletion(of: "b")
    #expect(resendUnsent)
    #expect(store.recipe("b")?.text == "here")
    #expect(store.stored("b")?.systemFields == nil)
}

@Test func signingInSendsEverything() throws {
    let (store, _) = try makeStore()
    _ = try store.merge(remote("a", "synced", at: t0))
    try store.save(id: "b", text: "here", at: t0)
    try store.delete("b", at: t0 + 1)
    #expect(try store.prepareForFullUpload().sorted() == ["a", "b"])
    #expect(store.unsent().sorted() == ["a", "b"])
    #expect(store.stored("a")?.systemFields == nil)
}

@Test func tellsWatchersAboutChanges() async throws {
    let (store, _) = try makeStore()
    var updates = store.updates().makeAsyncIterator()
    try store.save(id: "a", text: "here", at: t0)
    #expect(await updates.next()?.map(\.id) == ["a"])
}
