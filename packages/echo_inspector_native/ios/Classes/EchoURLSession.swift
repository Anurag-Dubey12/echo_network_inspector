import Flutter
import Foundation

/// Captures an app-owned URLSession data task without replacing its configuration,
/// delegates, authentication, redirects, or network implementation.
public enum EchoURLSession {
  public static func startDataTask(
    in session: URLSession,
    with request: URLRequest,
    completion: @escaping @Sendable (Data?, URLResponse?, Error?) -> Void
  ) -> URLSessionDataTask {
    guard let listener = EchoInspectorNativePlugin.listener(),
          let url = request.url,
          var parts = URLComponents(url: url, resolvingAgainstBaseURL: true) else {
      let task = session.dataTask(with: request, completionHandler: completion)
      task.resume()
      return task
    }
    parts.user = nil
    parts.password = nil
    parts.percentEncodedQuery = nil
    parts.fragment = nil
    guard let safeURL = parts.url?.absoluteString, safeURL.utf16.count <= 2048 else {
      let task = session.dataTask(with: request, completionHandler: completion)
      task.resume()
      return task
    }
    let id = UUID().uuidString
    let method = request.httpMethod ?? "GET"
    let start = DispatchTime.now().uptimeNanoseconds
    let common: [String: Any] = ["id": id, "method": method, "client": "URLSession"]
    var outgoing = common
    outgoing["phase"] = "request"
    outgoing["url"] = safeURL
    if request.httpBodyStream == nil { outgoing["bodyBytes"] = request.httpBody?.count ?? 0 }
    let bodyLimit = EchoInspectorNativePlugin.bodyLimit()
    if bodyLimit > 0 {
      let headers = request.allHTTPHeaderFields ?? [:]
      outgoing["headers"] = headers
      outgoing["body"] = textBody(request.httpBody, type: contentType(headers), limit: bodyLimit)
    }
    EchoInspectorNativePlugin.emit(outgoing, listener: listener)
    let task = session.dataTask(with: request) { data, response, error in
      var incoming: [String: Any] = ["id": id, "method": method, "client": "URLSession"]
      incoming["phase"] = (error as? URLError)?.code == .cancelled
        ? "cancelled" : (error == nil ? "response" : "error")
      incoming["status"] = (response as? HTTPURLResponse)?.statusCode
      incoming["bodyBytes"] = data?.count
      incoming["elapsedMs"] = Int((DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
      if bodyLimit > 0, let answer = response as? HTTPURLResponse {
        var headers: [String: String] = [:]
        for (name, value) in answer.allHeaderFields { headers["\(name)"] = "\(value)" }
        incoming["headers"] = headers
        incoming["body"] = textBody(data, type: contentType(headers), limit: bodyLimit)
      }
      EchoInspectorNativePlugin.emit(incoming, listener: listener)
      completion(data, response, error)
    }
    task.resume()
    return task
  }

  private static func contentType(_ headers: [String: String]) -> String {
    headers.first { $0.key.lowercased() == "content-type" }?.value.lowercased() ?? ""
  }

  /// Returns nil for binary and oversized bodies, which are not readable text.
  private static func textBody(_ data: Data?, type: String, limit: Int)
      -> FlutterStandardTypedData? {
    guard let data = data, !data.isEmpty, data.count <= limit else { return nil }
    let media = type.split(separator: ";").first
      .map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
    let isText = media.hasPrefix("text/") || media.hasSuffix("json") || media.hasSuffix("xml")
      || media == "application/x-www-form-urlencoded"
    return isText ? FlutterStandardTypedData(bytes: data) : nil
  }
}
