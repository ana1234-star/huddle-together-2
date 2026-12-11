import Foundation
import os
import UIKit

private let extrasLog = Logger(subsystem: "Anayeli.huddle-together", category: "profile-extras")

/// The profile saved for the signed-in student.
struct StudentProfile: Equatable {
    var firstName = ""
    var username = ""
    var bio = ""
    var avatar: Int?
    var interests: Set<String> = []
    var goals: Set<String> = []
    var completedOnboarding = false

    var isUsernameValid: Bool {
        (3...24).contains(username.count)
            && username.unicodeScalars.allSatisfy {
                CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_").contains($0)
            }
    }
}

/// Interest choices carried over from the previous onboarding.
enum HuddleInterest {
    static let all = ["Sports", "Music", "Arts", "Dance", "Just Exploring"]
}

/// Connection-goal questions carried over from the previous onboarding.
enum ConnectionGoal {
    static let all = ["Make new friends", "Find hobby partners", "Meet similar people"]
}

/// Checks that a sign-up email belongs to a supported university domain.
enum UniversityEmail {
    /// Education domains that do not end in .edu.
    private static let otherSuffixes = [
        ".ac.uk", ".edu.au", ".edu.sg", ".edu.mx", ".edu.cn",
        ".ac.nz", ".edu.br", ".ac.za", ".edu.hk", ".edu.tw"
    ]

    /// Whether the address uses a supported university domain.
    /// - Parameter email: The address entered on the account form.
    /// - Returns: True when the domain is .edu or another supported university suffix.
    static func isSupported(_ email: String) -> Bool {
        let parts = email.split(separator: "@")
        guard parts.count == 2 else { return false }
        let domain = parts[1].lowercased()
        guard domain.contains("."), domain.first != ".", domain.last != "." else { return false }
        if domain.hasSuffix(".edu") { return true }
        return otherSuffixes.contains { domain.hasSuffix($0) }
    }
}

/// Stores the profile photo and first name on this device, beside the Supabase profile.
enum ProfileExtrasStore {
    /// Saves a profile photo for the signed-in user.
    /// - Parameters:
    ///   - data: The JPEG data chosen from the photo library.
    ///   - userID: The Supabase user id.
    /// - Throws: An error when the photo cannot be written.
    static func savePhoto(_ data: Data, userID: UUID) throws {
        let url = photoURL(for: userID)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    /// The saved profile photo, when this device has one.
    /// - Parameter userID: The Supabase user id.
    /// - Returns: The photo, or nil when none has been saved.
    static func photo(for userID: UUID) -> UIImage? {
        let url = photoURL(for: userID)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            return UIImage(data: try Data(contentsOf: url))
        } catch {
            extrasLog.error("The saved profile photo could not be read: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// Saves the first name next to the Supabase profile.
    /// - Parameters:
    ///   - firstName: The name entered during onboarding.
    ///   - userID: The Supabase user id.
    static func saveFirstName(_ firstName: String, userID: UUID) {
        UserDefaults.standard.set(firstName, forKey: nameKey(userID))
    }

    /// The first name saved on this device.
    /// - Parameter userID: The Supabase user id.
    /// - Returns: The saved name, or an empty string.
    static func firstName(for userID: UUID) -> String {
        UserDefaults.standard.string(forKey: nameKey(userID)) ?? ""
    }

    /// Removes the local photo and first name after account deletion.
    /// - Parameter userID: The Supabase user id.
    static func remove(userID: UUID) {
        UserDefaults.standard.removeObject(forKey: nameKey(userID))
        let url = photoURL(for: userID)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            extrasLog.error("The saved profile photo could not be removed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func nameKey(_ userID: UUID) -> String {
        "huddle.firstName.\(userID.uuidString)"
    }

    private static func photoURL(for userID: UUID) -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("huddle-profile/\(userID.uuidString).jpg")
    }
}
