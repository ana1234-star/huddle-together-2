//
//  huddle_togetherApp.swift
//  huddle:together
//
//  Created by 36 BGCC Loan Library on 11/3/26.
//

import SwiftUI

@main
struct huddle_togetherApp: App {
    @StateObject private var session = HuddleSession()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(session)
                .environmentObject(session.communities)
        }
    }
}
