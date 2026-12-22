// SPDX-License-Identifier: MIT

import Foundation
import TareCore

do {
    let command = try Command(arguments: CommandLine.arguments.dropFirst())
    try await command.run()
} catch let error as UsageError {
    FileHandle.standardError.write(Data("tare: \(error.message)\n".utf8))
    exit(EX_USAGE)
}
