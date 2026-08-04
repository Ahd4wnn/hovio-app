import Foundation

/// The one place HTTP happens. Every endpoint beyond Supabase Auth itself goes
/// through here rather than each view hand-rolling a `URLRequest`.
enum APIClient {
    enum APIError: Error, Equatable {
        case notSignedIn
        case badResponse
        /// The user is sending faster than the backend allows. Carries the
        /// server's own plain-English line, which is already user-safe.
        case rateLimited(String)
        case server(status: Int)
        case offline
    }

    // MARK: - Coding

    /// PostgREST emits timestamps with 6-digit fractional seconds and a
    /// `+00:00` offset (`2026-08-04T10:11:12.345678+00:00`). `.iso8601` rejects
    /// both, so the strategy is spelled out once here.
    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]

        decoder.dateDecodingStrategy = .custom { decoder in
            let raw = try decoder.singleValueContainer().decode(String.self)
            if let date = withFraction.date(from: raw) ?? plain.date(from: raw) {
                return date
            }
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "Unparseable date: \(raw)")
            )
        }
        return decoder
    }()

    static let encoder = JSONEncoder()

    // MARK: - Verbs

    static func get<T: Decodable>(
        _ path: String,
        query: [URLQueryItem] = [],
        authenticated: Bool = true,
        as type: T.Type
    ) async throws -> T {
        try await send(path, method: "GET", query: query,
                       authenticated: authenticated, as: T.self)
    }

    static func post<B: Encodable, T: Decodable>(
        _ path: String, body: B, as type: T.Type
    ) async throws -> T {
        try await send(path, method: "POST", bodyData: try encoder.encode(body), as: T.self)
    }

    /// `POST /chat/conversations/{id}/end` takes no body at all.
    static func post<T: Decodable>(_ path: String, as type: T.Type) async throws -> T {
        try await send(path, method: "POST", as: T.self)
    }

    static func patch<B: Encodable, T: Decodable>(
        _ path: String, body: B, as type: T.Type
    ) async throws -> T {
        try await send(path, method: "PATCH", bodyData: try encoder.encode(body), as: T.self)
    }

    /// `DELETE /account` takes a body — unusual, but that's the contract.
    static func delete<B: Encodable, T: Decodable>(
        _ path: String, body: B, as type: T.Type
    ) async throws -> T {
        try await send(path, method: "DELETE", bodyData: try encoder.encode(body), as: T.self)
    }

    // MARK: - Core

    /// Builds a signed request. `SSEClient` uses this too, so bearer-token
    /// handling lives in exactly one place.
    static func makeRequest(
        _ path: String,
        method: String,
        query: [URLQueryItem] = [],
        bodyData: Data? = nil,
        authenticated: Bool = true
    ) async throws -> URLRequest {
        var components = URLComponents(
            url: AppConfig.apiBaseURL.appendingPathComponent(path),
            resolvingAgainstBaseURL: false
        )!
        if !query.isEmpty { components.queryItems = query }

        var request = URLRequest(url: components.url!)
        request.httpMethod = method
        if authenticated {
            guard let token = await AuthManager.shared.accessToken else {
                throw APIError.notSignedIn
            }
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let bodyData {
            request.httpBody = bodyData
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    private static func send<T: Decodable>(
        _ path: String,
        method: String,
        query: [URLQueryItem] = [],
        bodyData: Data? = nil,
        authenticated: Bool = true,
        as type: T.Type,
        allowProvisionRetry: Bool = true
    ) async throws -> T {
        let request = try await makeRequest(path, method: method, query: query,
                                            bodyData: bodyData, authenticated: authenticated)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError {
            throw error.code == .notConnectedToInternet || error.code == .networkConnectionLost
                ? APIError.offline : APIError.badResponse
        }

        guard let http = response as? HTTPURLResponse else { throw APIError.badResponse }

        // Every DEK-backed endpoint 409s until `/auth/provision` has run. That
        // can happen on a device restored from backup, or if provisioning lost
        // a race with the first request — so heal it rather than surfacing it.
        if http.statusCode == 409, allowProvisionRetry, authenticated {
            await AuthManager.shared.provisionBackend()
            return try await send(path, method: method, query: query, bodyData: bodyData,
                                  authenticated: authenticated, as: T.self,
                                  allowProvisionRetry: false)
        }

        if http.statusCode == 429 {
            throw APIError.rateLimited(serverDetail(data)
                ?? "You're sending messages faster than I can keep up with — try again in a bit.")
        }

        guard (200..<300).contains(http.statusCode) else {
            throw APIError.server(status: http.statusCode)
        }

        return try decoder.decode(T.self, from: data)
    }

    /// FastAPI puts its message in `detail`. Only read where the server's own
    /// wording is already written for a user to read.
    private static func serverDetail(_ data: Data) -> String? {
        struct Detail: Decodable { let detail: String }
        return try? JSONDecoder().decode(Detail.self, from: data).detail
    }
}
