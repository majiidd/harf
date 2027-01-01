import Foundation

public enum HarfError: Error, Equatable {
    case microphoneDenied
    case noMicrophone
    case unreadableFile
    case modelMissing(String)
    case downloadFailed
    case engine(String)
}
