import Foundation
import os

/// Structured logging. Unlike `print`, these respect log levels, are filterable in Console,
/// and are not written to stdout in release builds.
enum Log {
    static let health = Logger(subsystem: Bundle.main.bundleIdentifier ?? "GrindSheet", category: "health")
    static let data = Logger(subsystem: Bundle.main.bundleIdentifier ?? "GrindSheet", category: "data")
}
