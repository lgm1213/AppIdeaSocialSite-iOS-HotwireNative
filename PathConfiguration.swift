import Foundation
import Turbo

// Ensure this name matches what is called in TurboNavigator.swift
struct PathConfigurationLoader {
    static let shared = PathConfiguration(sources: [
        .server(URL(string: "http://localhost:3000/turbo_native/path_configuration")!)
    ])
}
