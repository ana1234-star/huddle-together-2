import Foundation
import Supabase

private struct BlockedIDRow: Decodable {
    let blockedID: UUID

    enum CodingKeys: String, CodingKey {
        case blockedID = "blocked_id"
    }
}

private struct BlockInsert: Encodable {
    let blockerID: UUID
    let blockedID: UUID

    enum CodingKeys: String, CodingKey {
        case blockerID = "blocker_id"
        case blockedID = "blocked_id"
    }
}

private struct BlockSubject: Encodable {
    let subject: String
}

extension SupabaseHuddleRepository {
    func blockedAuthorIDs() async throws -> Set<UUID> {
        guard let userID = try await currentUserID() else { return [] }
        let rows: [BlockedIDRow] = try await connectedClient()
            .from("blocks")
            .select("blocked_id")
            .eq("blocker_id", value: userID.uuidString)
            .execute()
            .value
        return Set(rows.map(\.blockedID))
    }

    func block(userID: UUID) async throws {
        guard let blockerID = try await currentUserID() else {
            throw HuddleRepositoryError.notSignedIn
        }
        guard blockerID != userID else { return }
        let row = BlockInsert(blockerID: blockerID, blockedID: userID)
        try await connectedClient()
            .from("blocks")
            .upsert(row, onConflict: "blocker_id,blocked_id")
            .execute()
    }

    func blockAuthor(subject: String) async throws {
        try await connectedClient()
            .rpc("block_author", params: BlockSubject(subject: subject))
            .execute()
    }
}
