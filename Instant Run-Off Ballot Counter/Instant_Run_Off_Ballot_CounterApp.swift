//
//  Instant_Run_Off_Ballot_CounterApp.swift
//  Instant Run-Off Ballot Counter
//
//  Created by macminim4 on 2025-09-27.
//

import SwiftUI

@main
struct Instant_Run_Off_Ballot_CounterApp: App {
    @State private var store = ElectionStore()

    var body: some Scene {
        WindowGroup {
            ContentView(store: store)
        }
    }
}
