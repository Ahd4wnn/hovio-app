import Foundation

/// Server-sent events for the chat stream, HOVIO.md §2.
///
/// About sixty lines of `URLSession.bytes`, deliberately not a package. Note the
/// wire format carries **no `event:` line** — every frame is a `data:` line and
/// the discriminator is the `type` key inside the JSON. The terminator is the
/// literal `data: [DONE]`, which is not JSON and has to be caught before any
/// decode is attempted.
enum SSEClient {
    private struct SendMessageBody: Encodable {
        let message: String
    }

    private struct Frame: Decodable {
        let type: String
        let delta: String?
    }

    /// Opens the stream. Pre-stream failures (404, 429, 409) arrive as ordinary
    /// JSON responses and are thrown before any event is yielded, so callers can
    /// tell "never started" from "died halfway".
    static func sendMessage(
        conversationId: String,
        message: String
    ) async throws -> AsyncThrowingStream<StreamEvent, Error> {
        let bodyData = try APIClient.encoder.encode(SendMessageBody(message: message))
        let request = try await APIClient.makeRequest(
            "chat/conversations/\(conversationId)/messages",
            method: "POST",
            bodyData: bodyData
        )

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw APIClient.APIError.badResponse
        }

        guard (200..<300).contains(http.statusCode) else {
            // Drain the body so the server's own message survives — the 429 text
            // is already written for a person to read.
            var data = Data()
            for try await byte in bytes { data.append(byte) }
            if http.statusCode == 429 {
                struct Detail: Decodable { let detail: String }
                let detail = try? JSONDecoder().decode(Detail.self, from: data)
                throw APIClient.APIError.rateLimited(
                    detail?.detail
                        ?? "You're sending messages faster than I can keep up with — try again in a bit."
                )
            }
            throw APIClient.APIError.server(status: http.statusCode)
        }

        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await line in bytes.lines {
                        guard line.hasPrefix("data: ") else { continue }
                        let payload = String(line.dropFirst(6))

                        if payload == "[DONE]" { break }
                        guard let raw = payload.data(using: .utf8) else { continue }

                        let frame = try? APIClient.decoder.decode(Frame.self, from: raw)
                        switch frame?.type {
                        case "message":
                            if let delta = frame?.delta { continuation.yield(.delta(delta)) }
                        case "done":
                            if let done = try? APIClient.decoder.decode(
                                StreamEvent.Done.self, from: raw
                            ) {
                                continuation.yield(.done(done))
                            }
                        default:
                            continue
                        }
                    }
                    continuation.finish()
                } catch {
                    // Mid-stream disconnection. The caller keeps the partial
                    // message and shows a quiet retry — never drop what the
                    // person already read (HOVIO.md §2).
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
