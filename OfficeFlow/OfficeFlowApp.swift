//
//  OfficeFlowApp.swift
//  OfficeFlow
//
//  Created by Neel Makhecha on 9/5/25.
//

import SwiftUI
import SwiftData

@main
struct OfficeFlowApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(
            for: [OfficeDocument.self, DocumentAttachment.self, DocumentCategory.self],
            cloudKitDatabase: .automatic
        )
    }
}

