//
//  huddle_togetherApp.swift
//  huddle:together
//
//  Created by 36 BGCC Loan Library on 11/3/26.
//

import Combine
import SwiftUI

@main
struct huddle_togetherApp: App {
    #if os(iOS)
    @UIApplicationDelegateAdaptor(HuddleAppDelegate.self) private var appDelegate
    #endif
    @StateObject private var session = HuddleSession()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(session)
                .onOpenURL { url in
                    session.open(url: url)
                }
        }
    }
}
